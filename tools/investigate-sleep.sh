#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
STATE_FILE="$REPO_DIR/.sipsip_state"
WATCH=false

case "${1:-}" in
    "") ;;
    --watch) WATCH=true ;;
    *)
        printf 'Usage: %s [--watch]\n' "$0" >&2
        exit 2
        ;;
esac

printf '=== SipSip sleep investigation ===\n'
date

printf '\n=== Saved SipSip state ===\n'
if [ -f "$STATE_FILE" ]; then
    cat "$STATE_FILE"
    TIER=0
    DEADLINE=0
    PID=0
    read -r TIER DEADLINE PID < "$STATE_FILE" || true
    case "$PID" in
        ''|*[!0-9]*) PID=0 ;;
    esac
    if [ "$PID" -gt 1 ]; then
        printf '\n=== Tracked caffeinate process (PID %s) ===\n' "$PID"
        ps -p "$PID" -o pid,etime,command || printf 'No process found for PID %s\n' "$PID"
    else
        printf '\nNo valid tracked PID in the state file.\n'
    fi
else
    printf 'No state file at %s\n' "$STATE_FILE"
fi

printf '\n=== Current power assertions ===\n'
pmset -g assertions

printf '\n=== Recent sleep/wake/display power events ===\n'
pmset -g log | grep -Ei 'sleep|wake|display' | tail -80 || true

if [ "$WATCH" = true ]; then
    printf '\n=== Live assertion changes (Ctrl-C to stop) ===\n'
    pmset -g assertionslog
fi
