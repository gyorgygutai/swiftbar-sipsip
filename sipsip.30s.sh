#!/bin/bash

MODE=LOCAL # LOCAL or GLOBAL

SCRIPT_PATH="${SWIFTBAR_PLUGIN_PATH:-$0}"
REAL_PATH=$(readlink -f "$SCRIPT_PATH" 2>/dev/null || echo "$SCRIPT_PATH")
SCRIPT_DIR=$(dirname "$REAL_PATH")
ICON_DIR="$SCRIPT_DIR/assets"
STATE_FILE="$SCRIPT_DIR/.sipsip_state"

img_b64() { base64 < "$1" 2>/dev/null | tr -d '\n'; }

read_state() {
    TIER=0
    DEADLINE=0
    PID=0
    read -r TIER DEADLINE PID < "$STATE_FILE" 2>/dev/null || true
    case "$TIER" in 10|20|30|40) ;; *) TIER=0 ;; esac
    case "$DEADLINE" in ''|*[!0-9]*) DEADLINE=0 ;; esac
    case "$PID" in ''|*[!0-9]*) PID=0 ;; esac
}

owned_process_is_alive() {
    local pid="$1"
    local tier="$2"
    local ps_command="${3:-ps}"
    local command_line

    [ "$pid" -gt 1 ] 2>/dev/null || return 1
    command_line=$("$ps_command" -p "$pid" -o command= 2>/dev/null) || return 1
    case "$command_line" in
        *caffeinate*"-d -u -t $((tier * 60))"*) return 0 ;;
        *) return 1 ;;
    esac
}

stop_owned_process() {
    local pid="$1"
    local tier="$2"
    local ps_command="${3:-ps}"
    local kill_command="${4:-/bin/kill}"

    if owned_process_is_alive "$pid" "$tier" "$ps_command"; then
        "$kill_command" "$pid" 2>/dev/null || true
    fi
}

local_status() {
    local tier="$1"
    local deadline="$2"
    local pid_valid="$3"
    local now="$4"

    if [ "$deadline" -gt "$now" ] 2>/dev/null && [ "$pid_valid" = 1 ]; then
        printf '%s\n' "$tier"
    else
        printf '%s\n' OFF
    fi
}

global_status_from_assertions() {
    awk '
        /^[[:space:]]*PreventUserIdleDisplaySleep[[:space:]]+[0-9]+[[:space:]]*$/ {
            if ($2 > 0) active = 1
        }
        END {
            if (active) print "GLOBAL_ACTIVE"
            else print "OFF"
        }
    '
}

global_status() {
    pmset -g assertions 2>/dev/null | global_status_from_assertions
}

stop_owned_timer() {
    read_state
    stop_owned_process "$PID" "$TIER"
}

toggle_owned_timer() {
    local next
    local seconds
    local pid
    local now

    read_state
    now=$(date +%s)

    if [ "$DEADLINE" -gt "$now" ] 2>/dev/null &&
       owned_process_is_alive "$PID" "$TIER"; then
        case "$TIER" in
            10) next=20 ;;
            20) next=30 ;;
            30) next=40 ;;
            40) next=0 ;;
        esac
    else
        next=10
    fi

    stop_owned_timer

    if [ "$next" -eq 0 ]; then
        printf '0 0 0\n' > "$STATE_FILE"
        return
    fi

    seconds=$((next * 60))
    caffeinate -d -u -t "$seconds" >/dev/null 2>&1 &
    pid=$!
    printf '%s %s %s\n' "$next" "$(( $(date +%s) + seconds ))" "$pid" > "$STATE_FILE"
}

toggle_local() {
    toggle_owned_timer
}

toggle_global() {
    # GLOBAL observes every display assertion; it still controls only SipSip's PID.
    toggle_owned_timer
}

status_local() {
    local now
    local pid_valid=0
    read_state
    now=$(date +%s)
    if owned_process_is_alive "$PID" "$TIER"; then
        pid_valid=1
    fi
    local_status "$TIER" "$DEADLINE" "$pid_valid" "$now"
}

run_local() {
    if [ "${1:-}" = toggle ]; then
        toggle_local
    else
        status_local
    fi
}

run_global() {
    if [ "${1:-}" = toggle ]; then
        toggle_global
    else
        global_status
    fi
}

case "$MODE" in
    LOCAL) RUN_STRATEGY=run_local ;;
    GLOBAL) RUN_STRATEGY=run_global ;;
    *)
        printf 'Invalid MODE: %s (use LOCAL or GLOBAL)\n' "$MODE" >&2
        exit 2
        ;;
esac

run_strategy() {
    "$RUN_STRATEGY" "${1:-}"
}

main() {
    local status
    local icon

    if [ "${1:-}" = toggle ]; then
        run_strategy toggle
        exit 0
    fi

    status=$(run_strategy)
    case "$status" in
        10|20|30|40) icon="$ICON_DIR/sipsip_icon-${status}m.png" ;;
        GLOBAL_ACTIVE) icon="$ICON_DIR/sipsip_icon-caffeinete.png" ;;
        *) icon="$ICON_DIR/sipsip_icon-off.png" ;;
    esac

    IMAGE_B64=$(img_b64 "$icon")
    echo "| templateImage=$IMAGE_B64 bash=$0 param1=toggle terminal=false refresh=true"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "${1:-}"
fi
