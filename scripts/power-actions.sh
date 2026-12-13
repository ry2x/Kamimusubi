#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

capability() {
    local reply
    if ! command -v systemctl >/dev/null; then
        echo missing
    elif reply=$(busctl --system --timeout=2s call org.freedesktop.login1 \
        /org/freedesktop/login1 org.freedesktop.login1.Manager "$1" 2>/dev/null) &&
        [[ $reply =~ ^s\ \"([a-z-]+)\"$ ]]; then
        echo "${BASH_REMATCH[1]}"
    else
        echo unknown
    fi
}

case "${1:-}" in
    check)
        dir="$(dirname -- "${BASH_SOURCE[0]}")"
        if [[ -n ${WAYLAND_DISPLAY:-} && -r "$dir/launch-lock.sh" ]] &&
            { [[ -x /usr/bin/qs && -r "$dir/../modal-lock.qml" ]] || command -v hyprlock >/dev/null; }; then
            echo 'lock yes'
        else
            echo 'lock no-locker'
        fi
        if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v hyprctl >/dev/null; then
            echo 'logout yes'
        else
            echo 'logout no-session'
        fi
        echo "suspend $(capability CanSuspend)"
        echo "reboot $(capability CanReboot)"
        echo "shutdown $(capability CanPowerOff)"
        ;;
    logout)
        # hyprctl can report a Lua error with a zero exit code.
        result="$(hyprctl eval 'hl.dispatch(hl.dsp.exit())')"
        [[ "$result" == ok ]]
        ;;
    suspend|reboot) exec systemctl "$1" ;;
    shutdown) exec systemctl poweroff ;;
    *) exit 2 ;;
esac
