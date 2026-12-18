#!/usr/bin/env bash
# Undo launch.sh: stop only our pid, delete only our scratch data folder, restore the Dev defaults domain
# exactly as snapshotted. Safe to run after a failed or partial launch, and more than once.
# Never touches evidence/, the Release app or its data.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

pid="$(app_pid)"
if [[ -n "$pid" ]] && ps -p "$pid" -o command= 2>/dev/null | grep -qF "$PROCESS"; then
    kill -TERM "$pid"
    for _ in $(seq 1 10); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
    done
    kill -0 "$pid" 2>/dev/null && kill -KILL "$pid"
    echo "stopped pid $pid"
fi

scratch="$(cat "$RUN_DIR/scratch" 2>/dev/null)"
if [[ -n "$scratch" && "$scratch" == "$SCRATCH_PREFIX"* && "$scratch" != */* ]]; then
    rm -rf "$SUPPORT/$scratch"
    echo "removed $SUPPORT/$scratch"
fi

# The app writes to the shared defaults domain while it runs, so restore only after it is gone:
# import merges, so delete the domain first.
if [[ -f "$RUN_DIR/defaults-snapshot.plist" ]]; then
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
        fail "pid $pid is still alive; defaults not restored, rerun cleanup.sh"
    fi
    defaults delete "$DOMAIN" 2>/dev/null
    defaults import "$DOMAIN" "$RUN_DIR/defaults-snapshot.plist" || fail "could not restore $DOMAIN from $RUN_DIR/defaults-snapshot.plist"
    echo "restored defaults domain $DOMAIN"
fi

rm -f "$RUN_DIR/app.pid" "$RUN_DIR/scratch" "$RUN_DIR/defaults-snapshot.plist"
echo "clean; evidence kept in $EVIDENCE_ROOT"
