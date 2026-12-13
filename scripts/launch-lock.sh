#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Ry2X
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

runtime="${XDG_RUNTIME_DIR:-/tmp}/kamimusubi"
state="$runtime/lock.state"
ready="$runtime/lock.ready"
guard="$runtime/lock.flock"

# Only the runner owns the lock and its markers. Every caller (including a
# concurrent request) must wait for the same compositor acknowledgement.
if [[ ${1:-} == --run ]]; then
    exec 9>"$guard"
    flock -n 9 || exit 2
    trap 'rm -f "$state" "$ready"' EXIT
    rm -f "$ready"
    export KAMIMUSUBI_LOCK_PID="$$"
    printf '%s\n' "$$" > "$state.tmp.$$"
    mv -f "$state.tmp.$$" "$state"
    export QSG_RHI_BACKEND="${QSG_RHI_BACKEND:-vulkan}"
    export MALLOC_CONF="${MALLOC_CONF:-narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500}"
    /usr/bin/qs -p "$2/modal-lock.qml"
    exit 0
fi

script="$(readlink -f -- "${BASH_SOURCE[0]}")"
dir="${1:-$(dirname -- "$(dirname -- "$script")")}"
[[ -f "$dir/modal-lock.qml" ]] || exit 1
mkdir -p "$runtime"

if [[ ! -s "$state" ]] || flock -n "$guard" true; then
    # Use an independent scope so a resident shell restart leaves the lock intact.
    if command -v systemd-run >/dev/null && systemctl --user is-system-running >/dev/null 2>&1; then
        runner=(systemd-run --user --scope --quiet --collect --unit="kamimusubi-lock-$$")
    else
        runner=(setsid --wait)
    fi
    "${runner[@]}" /usr/bin/bash "$script" --run "$dir" </dev/null >/dev/null 2>&1 &
    child=$!
fi

for (( i = 0; i < 40; i++ )); do
    if [[ -s "$state" ]] && read -r pid < "$state" && [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
        if [[ -s "$ready" ]] && read -r ack < "$ready" && [[ $ack == "$pid" ]] && ! flock -n "$guard" true; then
            exit 0
        fi
    elif [[ -z ${child:-} ]] || ! kill -0 "$child" 2>/dev/null; then
        flock -n "$guard" true && exit 1
    fi
    sleep 0.05
done

# A slow but live runner must never race a second locker.
if ! flock -n "$guard" true; then
    echo 'kamimusubi: lock confirmation timed out' >&2
    exit 2
fi
exit 1
