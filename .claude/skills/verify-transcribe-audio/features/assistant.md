# Assistant (Respond mode)

A mode whose output is 응답 (Respond) sends the dictated text to the mode's AI provider, then shows the reply in an assistant panel where the user can ask follow-ups, instead of pasting.

## Sub-features

- `assistant-respond` turns a recording in a Respond mode into a chat reply.
- `assistant-followup` sends a follow-up question in the same session.

## How to get to it (user POV)

- In 모드, set a mode's output to 응답 and pick an AI provider and model, then dictate with that mode's shortcut.

## Driving it with drive-import.sh

Preconditions:

- A provider API key in the Dev build's Keychain service `com.qaws81877.sulsul.dev`, which is empty. Keys are never copied in from Release: each user enters their own, and only through `APIKeyManager`.
- A working microphone path. Use `verify-sulsul` for the dictation side.

- **Status.** This feature is unreachable on the scripted path. The route tried was reading the source: `VoiceInkEngine+Assistant.swift` and `AssistantChatService.swift` start only from a recording in a Respond mode and need a configured provider. `drive-import.sh` has no step for it.

## Gotchas

- A file import in a Respond mode does not produce an assistant reply as far as the source shows. Do not count an import run as Assistant proof.
- Any run that reaches a provider sends text off the machine. Do it only with the owner's key, and say so in the report.
