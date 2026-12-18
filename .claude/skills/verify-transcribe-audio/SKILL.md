---
name: verify-transcribe-audio
description: Drive Sulsul's Transcribe Audio screen (받아쓰기 sidebar item) through the real "Open With" file path on an isolated Sulsul Dev build, and prove the transcript lands in history. Use when a change touches audio-file import, the file transcription queue, mode selection for files, local model loading (driven on cohere-transcribe-2.0-nano) or history writes, and "it builds" is not proof. No microphone, hotkey or API key needed.
---

# verify-transcribe-audio

Surface: the main window of `Sulsul Dev.app` (Debug build), Transcribe Audio view. A user opens an audio file with the app (Finder "Open With", or dropping it on the Dock icon), the file appears in the queue as 대기 중, they press 시작, and the transcript shows in the row and is saved as a history row.
Other surfaces: the dictation path (hotkey, mic, paste) is `.cursor/skills/verify-sulsul`; Settings panels and the in-app updater are `.claude/skills/verify`. Do not duplicate them here.
Feature map: `features/README.md`.

Every command runs from the repo root, under bash (the scripts refuse to be sourced from zsh). Each run shares one id: `export RUN_ID=$(date +%Y%m%d-%H%M%S)`.

## Isolation
- Only the Debug build at `.build.noindex/Build/Products/Debug/Sulsul Dev.app` (bundle id `com.qaws81877.sulsul.dev`). The user's `/Applications/Sulsul.app` (`com.qaws81877.sulsul`) keeps running; never stop or drive it.
- Data: `launch.sh` starts the app with `SULSUL_SUPPORT_DIR_NAME=com.qaws81877.sulsul.dev-verify-import-$RUN_ID`, an empty scratch folder in Application Support. The model `cohere-transcribe-2.0-nano` is cloned with `cp -c` (APFS clone: no extra space, its own inode, so the Release file is never written) from the Release data folder into it, so the Release model must be installed once in the Release app.
- Defaults: the scratch folder does not isolate UserDefaults. `launch.sh` exports the whole `com.qaws81877.sulsul.dev` domain to `.run/defaults-snapshot.plist`, then seeds it: `hasCompletedOnboardingV2`, one enabled default mode `Verify Import` (`modeConfigurationsV2`: cohere nano, `ko`, no AI enhancement), and the current change-log card id in `VoiceInkDismissedChangeLogItemIDs` (otherwise the 새로운 소식 card covers the window). `cleanup.sh` deletes the domain and imports the snapshot after the app is gone (`defaults import` alone merges and would leave the seeded keys).
- `launch.sh` refuses when any Sulsul Dev is running or a previous run was not cleaned up.

## Launch
```
RUN_ID=$RUN_ID .claude/skills/verify-transcribe-audio/scripts/launch.sh --build   # omit --build to reuse the last make
```
`--build` runs `make` (log in `evidence/$RUN_ID/build.log`). Ready = our pid alive and the scratch `default.store` created; the script prints `ready pid=... data=... evidence=...`. The app starts with no window; opening a file shows it.

## Doctor
```
RUN_ID=$RUN_ID .claude/skills/verify-transcribe-audio/scripts/doctor.sh
```
Read-only, exit 0 = drive it. Checks that no file under `VoiceInk/` is newer than the binary (else rerun `launch.sh --build`), bundle id, our pid and no other Sulsul Dev, the pid's `SULSUL_SUPPORT_DIR_NAME`, the cloned model size, the seeded mode, and that the scratch history store is readable. It also prints whether this shell has Accessibility and Screen Recording; both were `false` in a Claude desktop shell (2026-12-19), which decides how you click and capture below. Run it again after anything surprising.

## Drive
```
RUN_ID=$RUN_ID .claude/skills/verify-transcribe-audio/scripts/drive-import.sh open    # PHRASE='...' VOICE=Yuna optional
# press 시작 (see below)
RUN_ID=$RUN_ID .claude/skills/verify-transcribe-audio/scripts/drive-import.sh wait    # TIMEOUT=180 optional
```
- `open` speaks `PHRASE` with `say` into `evidence/$RUN_ID/fixture.wav` (16 kHz mono) and runs `open -a "<Sulsul Dev.app>" fixture.wav`, the same Apple Event Finder's "Open With" sends. It fails if that started a second Sulsul Dev.
- Pressing 시작: the SwiftUI window exposes no accessibility tree, so the button has no stable handle; it sits 137 pt left of the window's right edge and 55 pt below its top (950x782 window, Korean UI). Do not start `wait` in the same step as the click: it begins waiting before the click lands.
  - Shell with Accessibility: `drive-import.sh click` (overrides `START_DX`, `START_DY`). It clicks only while Sulsul Dev is frontmost. Not yet proven on this Mac.
  - Without Accessibility (the Claude desktop shell): computer-use. `request_access` for `com.qaws81877.sulsul.dev`; `app_click` is refused for this window, so ask for full-screen control, `app_bring_to_current_space` the window, take a screenshot and click 시작. The button turns into a red 취소 while it runs. Release full-screen control afterwards.
- `wait` polls the scratch store until a new `ZTRANSCRIPTION` row exists, copies all rows to `history-rows.txt` and judges.

## Evidence
`.claude/skills/verify-transcribe-audio/evidence/$RUN_ID/` (git-ignored): `launch.txt`, `doctor.txt`, `expected.txt`, `fixture.wav`, `rows-before.txt`, `history-rows.txt` (pk, time, model, status, mode, audio URL, text), `transcribed.txt`, `drive.txt` (similarity and PASS/FAIL). Window captures `01-queued.png`, `02-started.png`, `03-result.png` need Screen Recording for the shell; without it the scripts print `could not create image from window` and you save the result view yourself (computer-use `zoom` with `save_to_disk`, copied to `03-result.jpg`).
PASS = at least one new history row AND its text matches `expected.txt` with normalized similarity >= 0.8. The history row is written by the app's own save, read back read-only from its store, which is the proof; a queue row that says done is not.

## Cleanup
```
.claude/skills/verify-transcribe-audio/scripts/cleanup.sh
```
Stops only the pid in `.run/app.pid` (after checking its command path), deletes only a folder whose name starts with the scratch prefix, restores the defaults domain from the snapshot, and clears `.run/` state. Never touches `evidence/`, the Release app or its data. Safe after a failed or partial launch and safe to repeat; run it after every failed iteration.

## Helpers
- `scripts/common.sh`: settings, sourced by the others.
- `scripts/launch.sh`, `doctor.sh`, `drive-import.sh open|click|wait` and `cleanup.sh`, invoked as shown above.
- `scripts/window.swift`: compiled on first use into `.run/window`. It provides `window <pid>`, `click <pid> <x> <y>` (not yet proven: no shell here had Accessibility), `trusted` and `screen`. Call it from bash as `source scripts/common.sh; helper trusted`.

## Not exercised by this skill
Microphone capture, the global hotkey and paste (see verify-sulsul), TCC prompts for the app itself, AI enhancement and any live provider response (the seeded mode has enhancement off and the Dev Keychain is empty), Choose Files (NSOpenPanel), drag-and-drop onto the window, and two of the three open routes in `AppDelegate.application(_:open:)`: `drive-import.sh open` hits a running app with no main window (the `pendingOpenFileURL` branch), not a file opened while the main window is already showing, nor one that launches the app.
