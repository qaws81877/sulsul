# Transcribe Audio

A user hands Sulsul an audio or video file, picks a mode, presses 시작, and gets the transcript in the queue row and as a new history entry, transcribed by the mode's local model.

## Sub-features

- `import-open-with` queues a file opened with the app (Finder "Open With", Dock drop).
- `import-choose` queues files picked with 파일 선택 / 추가 (NSOpenPanel).
- `import-drop` queues files dropped on the window.
- `import-mode` picks the mode the queue uses (모드 picker); 시작 is disabled with no enabled mode.
- `import-run` transcribes queued files one by one: 대기 중, then a spinner with 받아쓰는 중..., then a green check with the text and model name.
- `import-history` saves each result as a history row with the copied audio under `Recordings/`.
- `import-cancel` 취소 stops the queue and puts the running item back to pending.

## How to get to it (user POV)

- Open an audio file with Sulsul from Finder, or drop it on the Dock icon. The app shows the main window on 받아쓰기.
- Click 받아쓰기 in the sidebar, then 파일 선택 (empty queue) or 추가 (non-empty queue).
- Drag files onto the 받아쓰기 view.

## Driving it with drive-import.sh

Preconditions:

- Baseline from the README. History row count is 0 in a fresh scratch store.

- **Open with (`import-open-with`).** Run `RUN_ID=$RUN_ID .claude/skills/verify-transcribe-audio/scripts/drive-import.sh open`. The window shows 받아쓰기, `1개 파일`, a row `fixture.wav` marked 대기 중, and 모드 shows `Verify Import`.
- **Start (`import-run`).** Click 시작, 137 pt left of the window's right edge and 55 pt below its top. Use `drive-import.sh click` or computer-use, as SKILL.md describes. 시작 turns into a red 취소, and the row shows a spinner with 받아쓰는 중....
- **Result and history (`import-history`).** Run `RUN_ID=$RUN_ID .claude/skills/verify-transcribe-audio/scripts/drive-import.sh wait`. `drive.txt` ends in `PASS`, and `history-rows.txt` has a row with model `Cohere Transcribe 2 Nano`, mode `Verify Import`, an audio URL inside the scratch `Recordings/`, and the text. The window row shows a green check, the text, `0:02` and the model name.
- Proven 2026-12-19, end to end with the final scripts (run `20261219-004656-final`). The app had no windows before `open`, so the `pendingOpenFileURL` branch ran. Phrase `오늘 회의는 세 시에 시작합니다` came back as `오늘 회의는 세시에 시작합니다.`, similarity 1.00, in a few seconds on cohere nano.
- `import-choose`, `import-drop`, `import-mode` switching and `import-cancel` have not been driven yet.

## Gotchas

- Without an enabled mode, 시작 is disabled and the 모드 picker shows None. A skipped onboarding never creates one, so `launch.sh` seeds it.
- The 새로운 소식 change-log card covers the window on the first launch after onboarding. `launch.sh` pre-dismisses the current card id, read from `ChangeLogManager.swift`.
- A file opened while the app has no main window takes the `pendingOpenFileURL` branch. A file opened with the window showing takes the navigate branch. They are different code paths, so name which one ran.
- Since PR #39 (merge `249b42d9`) a file-import row is stored as `ZTRANSCRIPTIONSTATUS = completed`; builds before it store `pending`. Check that column in `history-rows.txt` when a change touches it. The pass signal stays the new row and its text.
- Starting `wait` in the same step as the click makes it start counting before the click lands. A failed click then shows up as a FAIL after `TIMEOUT`.
