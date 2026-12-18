#!/usr/bin/env bash
# Read-only: is the instance launch.sh started worth driving? Exit 0 = yes.
#
#   RUN_ID=... doctor.sh
#
# Writes evidence/<RUN_ID>/doctor.txt.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
EVIDENCE="$(evidence_dir)"
problems=0
check() { # check <label> <ok 0|1> <detail>
    printf '%-14s %s  %s\n' "$1" "$([[ "$2" == 0 ]] && echo ok || echo FAIL)" "$3"
    [[ "$2" == 0 ]] || problems=$((problems + 1))
}

{
    echo "repo HEAD: $(git -C "$ROOT" rev-parse --short HEAD)  dirty files: $(git -C "$ROOT" status --porcelain -- VoiceInk | wc -l | tr -d ' ')"
    binary="$APP/Contents/MacOS/Sulsul Dev"
    stale="$(find "$ROOT/VoiceInk" -type f -newer "$binary" 2>/dev/null | head -3 | sed "s|$ROOT/||" | tr '\n' ' ')"
    check build "$([[ -f "$binary" && -z "$stale" ]]; echo $?)" \
        "binary $(date -r "$(stat -f %m "$binary" 2>/dev/null || echo 0)" '+%F %T')${stale:+; newer sources: $stale(launch.sh --build)}"
    check bundle "$([[ "$(defaults read "$APP/Contents/Info" CFBundleIdentifier 2>/dev/null)" == "$DOMAIN" ]]; echo $?)" \
        "$(defaults read "$APP/Contents/Info" CFBundleIdentifier 2>/dev/null) $(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null)"

    pid="$(app_pid)"
    others="$(dev_pids | grep -vx "${pid:-none}" | tr '\n' ' ')"
    check pid "$([[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; echo $?)" "ours=${pid:-none}"
    check "other pids" "$([[ -z "$others" ]]; echo $?)" "${others:-none}"
    env_dir="$(ps -E -p "${pid:-0}" -o command= 2>/dev/null | tr ' ' '\n' | sed -n 's/^SULSUL_SUPPORT_DIR_NAME=//p')"
    check "data dir" "$([[ -n "$env_dir" && "$env_dir" == "$(cat "$RUN_DIR/scratch" 2>/dev/null)" ]]; echo $?)" \
        "${env_dir:-env not readable} (expected $(cat "$RUN_DIR/scratch" 2>/dev/null))"

    model="$(scratch_dir)/TranscribeCpp/$MODEL_NAME/$MODEL_FILE"
    check model "$([[ "$(stat -f %z "$model" 2>/dev/null)" == "$MODEL_SIZE" ]]; echo $?)" "$model"
    check mode "$(defaults read "$DOMAIN" modeConfigurationsV2 >/dev/null 2>&1; echo $?)" "modeConfigurationsV2 seeded"
    check store "$(store_query 'select count(*) from ZTRANSCRIPTION;' >/dev/null 2>&1; echo $?)" \
        "history rows: $(store_query 'select count(*) from ZTRANSCRIPTION;' 2>/dev/null || echo unreadable)"
    echo "accessibility: $(helper trusted)  screen recording: $(helper screen)  (false = click Start and capture with computer-use, see SKILL.md)"
    window="$(helper window "${pid:-0}" 2>/dev/null)"
    echo "window: ${window:-none on screen yet (opening a file shows it)}"
    echo "problems: $problems"
} | tee "$EVIDENCE/doctor.txt"

exit "$(sed -n 's/^problems: //p' "$EVIDENCE/doctor.txt")"
