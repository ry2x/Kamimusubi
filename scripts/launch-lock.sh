#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Ry2X
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

runtime="${XDG_RUNTIME_DIR:-/tmp}/kamimusubi"
state="$runtime/lock.state"
ready="$runtime/lock.ready"
guard="$runtime/lock.flock"

# The resident shell uses the same acknowledgement as the CLI. Neither the
# runner PID nor a live hyprlock process proves that all outputs are covered.
lock_status() {
    local pid backend ack
    if [[ ! -s "$state" ]] || ! read -r pid backend < "$state" ||
       [[ ! $pid =~ ^[0-9]+$ ]] || ! kill -0 "$pid" 2>/dev/null || flock -n "$guard" true; then
        echo unlocked
    elif [[ $backend == fallback ]]; then
        echo fallback
    elif [[ -s "$ready" ]] && read -r ack < "$ready" && [[ $ack == "$pid" ]]; then
        echo locked
    else
        echo starting
    fi
}

publish_state() {
    printf '%s\n' "$1" > "$state.tmp.$$"
    mv -f "$state.tmp.$$" "$state"
}

if [[ ${1:-} == --status ]]; then
    lock_status
    exit 0
fi

# Keep the same exclusive lock through startup and fallback. Never relock
# after a confirmed session exits, even if Quickshell exits with an error.
if [[ ${1:-} == --run ]]; then
    exec 9>"$guard"
    flock -n 9 || exit 2
    trap 'rm -f "$state" "$ready"' EXIT
    rm -f "$ready"
    export KAMIMUSUBI_LOCK_PID="$$"
    publish_state "$$"
    if [[ -f "$2/modal-lock.qml" ]]; then
        export QSG_RHI_BACKEND="${QSG_RHI_BACKEND:-vulkan}"
        export MALLOC_CONF="${MALLOC_CONF:-narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500}"
        /usr/bin/qs -p "$2/modal-lock.qml" || true
        if [[ -s "$ready" ]] && read -r ack < "$ready" && [[ $ack == "$$" ]]; then
            exit 0
        fi
    fi
    # Reserve exit 3 for failure inside the scope, so the parent can
    # distinguish it from systemd-run failing to create the scope itself.
    command -v hyprlock >/dev/null || exit 3
    publish_state "$$ fallback"
    hyprlock || exit 3
    exit 0
fi

script="$(readlink -f -- "${BASH_SOURCE[0]}")"
dir="${1:-$(dirname -- "$(dirname -- "$script")")}"
mkdir -p "$runtime"

# Use an independent scope so a resident shell restart leaves the lock intact.
start_runner() {
    if command -v systemd-run >/dev/null && systemctl --user is-system-running >/dev/null 2>&1; then
        local result=0
        systemd-run --user --scope --quiet --collect --unit="kamimusubi-lock-$$" \
            /usr/bin/bash "$script" --run "$dir" || result=$?
        if (( result != 1 )); then return "$result"; fi
    fi
    exec setsid --wait /usr/bin/bash "$script" --run "$dir"
}

if [[ ! -s "$state" ]] || flock -n "$guard" true; then
    start_runner </dev/null >/dev/null 2>&1 &
    child=$!
fi

# A duplicate request observes the owner even if its own runner lost flock.
# hyprlock has no ready signal. Its owner waits for its actual exit status.
for (( i = 0; i < 40; i++ )); do
    if [[ -n ${child:-} ]] && ! kill -0 "$child" 2>/dev/null; then
        result=0
        wait "$child" || result=$?
        unset child
        if (( result == 0 )); then exit 0; fi
        if (( result != 2 )); then break; fi
    fi
    case "$(lock_status)" in
        locked) exit 0 ;;
        fallback)
            if [[ -n ${child:-} ]]; then
                result=0
                wait "$child" || result=$?
                if (( result == 0 )); then exit 0; fi
                if (( result != 2 )); then break; fi
            fi
            echo 'kamimusubi: fallback lock already in progress' >&2
            exit 2
            ;;
        unlocked)
            if [[ -z ${child:-} ]] && flock -n "$guard" true; then break; fi
            ;;
    esac
    sleep 0.05
done

# A slow but live runner must never race a second locker.
if ! flock -n "$guard" true; then
    echo 'kamimusubi: lock confirmation timed out' >&2
    exit 2
fi
echo 'kamimusubi: unable to lock the session' >&2
exit 1
