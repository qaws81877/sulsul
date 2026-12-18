# Sulsul main-window verification map

This map is the maintained source for verifying the main-window features that the dictation skill (`.cursor/skills/verify-sulsul`) and the settings/update skill (`.claude/skills/verify`) do not drive. Read this index, then use the matching feature file as the recipe.

## Baseline preconditions

- `launch.sh` started `Sulsul Dev.app` with a scratch data folder, the seeded `Verify Import` mode and `cohere-transcribe-2.0-nano` cloned in, and `doctor.sh` exits 0.
- No other Sulsul Dev is running. The Release `/Applications/Sulsul.app` may run and is never touched.
- The UI language is Korean. Button names below are the Korean labels the window shows.

## Driving conventions

- The SwiftUI main window has no accessibility tree. Clicks go by window-relative position, measured from a screenshot, and every click needs either Accessibility for the shell or computer-use full-screen control.
- Prefer a non-click route when the app offers one (`open -a` for files).
- Judge from the scratch store (`sqlite3 -readonly`, table `ZTRANSCRIPTION`) and from the window, not from internal state.

## Proof and skip reporting

- Capture the action and the resulting state: the queued row, then the result row and the stored history row.
- Report an unreachable feature with the route tried and the missing precondition.
- Do not report an entry point as verified because a different entry point passed.

## Features

- [Transcribe Audio](./transcribe-audio.md): open a file, start the queue, transcript saved to history. Driven by `drive-import.sh`.
- [History](./history.md): the saved row seen from the 기록 view. Read side proven through the store; view not driven yet.
- [Assistant (Respond mode)](./assistant.md): unreachable without a provider key and microphone in the Dev build.
