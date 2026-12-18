#!/usr/bin/env bash
# Drive Transcribe Audio through the Finder "Open With" path, in three steps:
#
#   RUN_ID=... drive-import.sh open     speaks PHRASE into fixture.wav and opens it with the running Sulsul Dev
#   RUN_ID=... drive-import.sh click    clicks Start with window.swift (needs Accessibility for this shell)
#   RUN_ID=... drive-import.sh wait     waits for the new history row, captures it, judges PASS/FAIL
#
# Without Accessibility, skip `click` and press Start with computer-use instead (see SKILL.md), then `wait`.
# Env: PHRASE (Korean sentence), VOICE (default Yuna), TIMEOUT seconds for `wait` (default 180),
# START_DX / START_DY: Start button centre measured from the window's top-right corner (points).
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
EVIDENCE="$(evidence_dir)"
PID="$(app_pid)"
[[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null || fail "no instance from launch.sh is running"
PHRASE="${PHRASE:-오늘 회의는 세 시에 시작합니다}"

capture() { # capture <name>: the app's window only, never the whole screen
    local id
    id="$(helper window "$PID" | cut -d' ' -f1)" && screencapture -x -o -l "$id" "$EVIDENCE/$1" && echo "captured $1"
}

case "${1:-}" in
open)
    printf '%s\n' "$PHRASE" >"$EVIDENCE/expected.txt"
    say -v "${VOICE:-Yuna}" -o "$EVIDENCE/fixture.wav" --data-format=LEI16@16000 "$PHRASE" || fail "say failed"
    store_query 'select count(*) from ZTRANSCRIPTION;' >"$EVIDENCE/rows-before.txt"
    open -a "$APP" "$EVIDENCE/fixture.wav"
    for _ in $(seq 1 15); do helper window "$PID" >/dev/null 2>&1 && break; sleep 1; done
    sleep 2
    others="$(dev_pids | grep -vx "$PID" | tr '\n' ' ')"
    [[ -z "$others" ]] || fail "opening the file started another Sulsul Dev ($others); run cleanup.sh and stop that pid by hand"
    capture 01-queued.png
    echo "queued $EVIDENCE/fixture.wav in pid $PID; history rows before: $(cat "$EVIDENCE/rows-before.txt")"
    ;;
click)
    read -r _ x y w _ < <(helper window "$PID") || fail "no window for pid $PID"
    helper click "$PID" "$((x + w - ${START_DX:-137}))" "$((y + ${START_DY:-55}))" || exit $?
    sleep 1
    capture 02-started.png
    ;;
wait)
    before="$(cat "$EVIDENCE/rows-before.txt" 2>/dev/null)" || fail "run \`open\` first"
    for _ in $(seq 1 "${TIMEOUT:-180}"); do
        [[ "$(store_query 'select count(*) from ZTRANSCRIPTION;')" -gt "$before" ]] && break
        sleep 1
    done
    store_query "select Z_PK, datetime(ZTIMESTAMP + 978307200, 'unixepoch', 'localtime'), ZTRANSCRIPTIONMODELNAME,
        ZTRANSCRIPTIONSTATUS, ZMODENAME, ZAUDIOFILEURL, ZTEXT, ZENHANCEDTEXT from ZTRANSCRIPTION order by Z_PK;" \
        >"$EVIDENCE/history-rows.txt"
    capture 03-result.png
    got="$(store_query 'select ZTEXT from ZTRANSCRIPTION order by Z_PK desc limit 1;')"
    printf '%s\n' "$got" >"$EVIDENCE/transcribed.txt"
    python3 -I - "$EVIDENCE" "$before" <<'PY' | tee "$EVIDENCE/drive.txt"
import difflib, pathlib, re, sys
ev, before = pathlib.Path(sys.argv[1]), int(sys.argv[2])
norm = lambda s: re.sub(r"[\s\W_]+", "", s)
expected = (ev / "expected.txt").read_text().strip()
got = (ev / "transcribed.txt").read_text().strip()
rows = [l for l in (ev / "history-rows.txt").read_text().splitlines() if l]
ratio = difflib.SequenceMatcher(None, norm(expected), norm(got)).ratio() if got else 0.0
new_rows = len(rows) - before
ok = new_rows >= 1 and ratio >= 0.8
print(f"expected: {expected}\ntranscribed: {got}\nnew history rows: {new_rows}\nsimilarity: {ratio:.2f}")
print("PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
PY
    ;;
*)
    fail "usage: drive-import.sh open|click|wait" 2
    ;;
esac
