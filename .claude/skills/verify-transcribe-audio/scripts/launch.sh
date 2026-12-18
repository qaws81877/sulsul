#!/usr/bin/env bash
# Launch an isolated Sulsul Dev for driving Transcribe Audio.
#
#   RUN_ID=... launch.sh [--build]
#
# --build runs `make` first. Refuses when any Sulsul Dev is running or a previous run was not cleaned up.
# Snapshots the whole Dev defaults domain, then seeds it (onboarding done, one enabled default mode on
# cohere-transcribe-2.0-nano / ko, the current change-log card dismissed), clones the model from the
# Release data folder into a scratch data folder, and starts the built app with SULSUL_SUPPORT_DIR_NAME.
# Ready = our pid alive and the scratch default.store created. Undo everything with cleanup.sh.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
EVIDENCE="$(evidence_dir)"

if [[ "${1:-}" == "--build" ]]; then
    (cd "$ROOT" && make) >"$EVIDENCE/build.log" 2>&1 || fail "make failed; see $EVIDENCE/build.log"
fi
[[ -d "$APP" ]] || fail "not built: $APP (run with --build)"
[[ ! -e "$RUN_DIR/defaults-snapshot.plist" ]] || fail "a previous run was not cleaned up; run cleanup.sh"
running="$(dev_pids | head -1)"
[[ -z "$running" ]] || fail "a Sulsul Dev is already running (pid $running); never drive an instance you did not start"

source_model="$RELEASE_DATA/TranscribeCpp/$MODEL_NAME"
[[ "$(stat -f %z "$source_model/$MODEL_FILE" 2>/dev/null)" == "$MODEL_SIZE" && -f "$source_model/.$MODEL_FILE.sha256" ]] ||
    fail "$MODEL_NAME is not installed in $source_model; download it once in the Release app"

mkdir -p "$RUN_DIR"
defaults export "$DOMAIN" "$RUN_DIR/defaults-snapshot.plist" || fail "could not snapshot defaults domain $DOMAIN"
scratch="$SCRATCH_PREFIX$RUN_ID"
echo "$scratch" >"$RUN_DIR/scratch"

# Model: an APFS clone (cp -c) costs no space and is its own file, so nothing the Dev build writes to it can
# reach the Release copy (a hard link would share the inode).
mkdir -p "$SUPPORT/$scratch/TranscribeCpp/$MODEL_NAME"
cp -c "$source_model/$MODEL_FILE" "$SUPPORT/$scratch/TranscribeCpp/$MODEL_NAME/$MODEL_FILE" || fail "could not clone the model"
cp "$source_model/.$MODEL_FILE.sha256" "$SUPPORT/$scratch/TranscribeCpp/$MODEL_NAME/"

mode_json="[{\"id\":\"$(uuidgen)\",\"name\":\"Verify Import\",\"emoji\":\"🎧\",\"isAIEnhancementEnabled\":false,\
\"selectedTranscriptionModelName\":\"$MODEL_NAME\",\"selectedLanguage\":\"ko\",\"isRealtimeTranscriptionEnabled\":false,\
\"useClipboardContext\":false,\"useSelectedTextContext\":false,\"useScreenCapture\":false,\"outputMode\":\"paste\",\
\"isEnabled\":true,\"isDefault\":true}]"
changelog_id="$(grep -A2 'static let latest = ChangeLogItem(' "$ROOT/VoiceInk/App/ChangeLog/ChangeLogManager.swift" |
    sed -n 's/.*id: "\(.*\)".*/\1/p')"
defaults write "$DOMAIN" hasCompletedOnboardingV2 -bool YES
defaults write "$DOMAIN" modeConfigurationsV2 -data "$(printf '%s' "$mode_json" | xxd -p | tr -d '\n')"
defaults delete "$DOMAIN" activeConfigurationId 2>/dev/null
[[ -n "$changelog_id" ]] && defaults write "$DOMAIN" VoiceInkDismissedChangeLogItemIDs -array "$changelog_id"

open -n -g -a "$APP" --env "SULSUL_SUPPORT_DIR_NAME=$scratch"
pid=""
for _ in $(seq 1 30); do
    pid="$(dev_pids | head -1)"
    [[ -n "$pid" ]] && break
    sleep 1
done
[[ -n "$pid" ]] || fail "the app did not start; run cleanup.sh"
echo "$pid" >"$RUN_DIR/app.pid"
for _ in $(seq 1 60); do
    [[ -f "$SUPPORT/$scratch/default.store" ]] && break
    sleep 1
done
[[ -f "$SUPPORT/$scratch/default.store" ]] || fail "pid $pid never created $scratch/default.store; run cleanup.sh"
echo "ready pid=$pid data=$SUPPORT/$scratch evidence=$EVIDENCE" | tee "$EVIDENCE/launch.txt"
