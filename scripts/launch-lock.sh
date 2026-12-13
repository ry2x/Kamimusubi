#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Ry2X
# SPDX-License-Identifier: GPL-3.0-or-later

# Launch Kamimusubi's isolated lock screen (modal-lock.qml) inside its own systemd user scope
# so restarting or crashing kamimusubi.service never tears down an active session lock.
# Guarantees single-instance execution via flock and waits briefly until the lock surface is ready
# (important for hypridle before_sleep_cmd so suspend never captures an unlocked desktop frame).

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)"
SHELL_DIR="${1:-$(cd -- "$SCRIPT_DIR/.." && pwd)}"
LOCK_QML="$SHELL_DIR/modal-lock.qml"

if [[ ! -f "$LOCK_QML" ]]; then
    printf 'kamimusubi launch-lock: modal-lock.qml not found in %s\n' "$SHELL_DIR" >&2
    exit 1
fi

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/kamimusubi"
LOCK_FLOCK="$RUNTIME_DIR/lock.flock"
LOCK_STATE="$RUNTIME_DIR/lock.state"
LOCK_READY="$RUNTIME_DIR/lock.ready"

mkdir -p "$RUNTIME_DIR"

# Fast single-instance check: if an active lock holder holds the flock, do nothing and succeed.
if ! flock -n "$LOCK_FLOCK" true 2>/dev/null; then
    exit 0
fi

rm -f "$LOCK_READY"

# Runner executed inside an isolated cgroup (kamimusubi-lock.scope) so kamimusubi.service restarts cannot kill it.
RUNNER_CMD='
    set -euo pipefail
    flock_path="$1"
    state_path="$2"
    ready_path="$3"
    lock_qml="$4"
    exec 9>"$flock_path"
    flock -n 9 || exit 0
    cleanup() {
        rm -f "$state_path" "$ready_path"
    }
    trap cleanup EXIT INT TERM
    tmp="$state_path.tmp.$$"
    printf "%s\n" "$$" > "$tmp" && mv -f "$tmp" "$state_path"
    export QSG_RHI_BACKEND="${QSG_RHI_BACKEND:-vulkan}"
    export MALLOC_CONF="${MALLOC_CONF:-narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500}"
    /usr/bin/qs -p "$lock_qml"
'

if command -v systemd-run >/dev/null 2>&1 && systemctl --user is-system-running >/dev/null 2>&1; then
    # Start detached in its own transient user scope (auto-collected on exit)
    (
        systemd-run --user --scope --quiet --collect \
            --unit="kamimusubi-lock-$$" \
            --description="Kamimusubi Session Lock Screen" \
            /usr/bin/bash -c "$RUNNER_CMD" -- "$LOCK_FLOCK" "$LOCK_STATE" "$LOCK_READY" "$LOCK_QML" \
            </dev/null >/dev/null 2>&1 &
    )
else
    (
        setsid /usr/bin/bash -c "$RUNNER_CMD" -- "$LOCK_FLOCK" "$LOCK_STATE" "$LOCK_READY" "$LOCK_QML" \
            </dev/null >/dev/null 2>&1 &
    )
fi

# Wait up to 2.0s for the lock surface to be created (or detect immediate startup failure)
saw_state=0
for (( i = 0; i < 40; i++ )); do
    if [[ -f "$LOCK_READY" ]]; then
        exit 0
    fi
    if [[ -s "$LOCK_STATE" ]]; then
        saw_state=1
    elif (( saw_state == 1 )) && flock -n "$LOCK_FLOCK" true 2>/dev/null; then
        # Runner exited prematurely before surface became ready
        exit 1
    fi
    sleep 0.05
done

# If lock holder is still alive, accept startup even if ready marker was slightly delayed
if ! flock -n "$LOCK_FLOCK" true 2>/dev/null; then
    exit 0
fi
exit 1
