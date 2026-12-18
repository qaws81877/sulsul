# History

The 기록 view lists past transcriptions with their text, audio and model. From there a user can open a transcription, play its audio, retranscribe it or export the list.

## Sub-features

- `history-list` shows saved transcriptions, newest first.
- `history-detail` shows one transcription with its text, enhanced text and audio player.
- `history-retranscribe` runs a saved recording through a model again.
- `history-export` exports the history as CSV.
- `history-quick` is the quick-history panel outside the main window.

## How to get to it (user POV)

- Click 기록 in the main window sidebar.
- Open the quick-history panel from its shortcut or the menu bar.

## Driving it with drive-import.sh

Preconditions:

- The baseline from the README is in place, and `drive-import.sh open`, 시작 and `wait` have passed once, so the store holds the fixture row.

- **Stored row (read side).** Read `evidence/$RUN_ID/history-rows.txt`. It holds the row the 기록 list should show. This much was proven on 2026-12-19.
- **List view.** Click 기록 in the sidebar. With computer-use, its centre is about 62 pt right of the window's left edge and 183 pt below its top, in the 950x782 window. The list shows `오늘 회의는 세시에 시작합니다.` as the newest item. This has not been driven yet.
- `history-detail`, `history-retranscribe`, `history-export` and `history-quick` have not been driven yet, and none has a recipe.

## Gotchas

- Rows saved by file import or re-transcribe before PR #39 (merge `249b42d9`) keep `ZTRANSCRIPTIONSTATUS = pending`; newer ones are `completed`.
- Cleanup deletes the scratch store. Copy rows out with `drive-import.sh wait` before running `cleanup.sh`.
