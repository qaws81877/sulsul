# Shared settings for the verify-transcribe-audio scripts. Sourced, not run, and only from bash:
# under zsh BASH_SOURCE is empty and every path below would resolve against the wrong folder.
[[ -n "${BASH_SOURCE[0]:-}" ]] || { echo "common.sh: source it from bash (bash -c '...')" >&2; return 1; }
SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
ROOT="$(cd "$SKILL_DIR/../../.." && pwd -P)"
APP="$ROOT/.build.noindex/Build/Products/Debug/Sulsul Dev.app"
PROCESS="Sulsul Dev.app/Contents/MacOS/Sulsul Dev"
DOMAIN="com.qaws81877.sulsul.dev"
SUPPORT="$HOME/Library/Application Support"
SCRATCH_PREFIX="com.qaws81877.sulsul.dev-verify-import-"
RELEASE_DATA="$SUPPORT/com.qaws81877.sulsul"
MODEL_NAME="cohere-transcribe-2.0-nano"
MODEL_FILE="cohere-transcribe-2.0-nano-Q8_0.gguf"
MODEL_SIZE=527797280
RUN_DIR="$SKILL_DIR/.run"
HELPER="$RUN_DIR/window"
EVIDENCE_ROOT="$SKILL_DIR/evidence"

fail() {
    echo "verify-transcribe-audio: $1" >&2
    exit "${2:-1}"
}

# Compiles scripts/window.swift once into .run/window.
helper() {
    if [[ ! -x "$HELPER" || "$SKILL_DIR/scripts/window.swift" -nt "$HELPER" ]]; then
        mkdir -p "$RUN_DIR"
        xcrun swiftc -O -o "$HELPER" "$SKILL_DIR/scripts/window.swift" || fail "could not compile window.swift"
    fi
    "$HELPER" "$@"
}

# Every running Sulsul Dev pid, one per line.
dev_pids() {
    pgrep -f "$PROCESS" || true
}

app_pid() {
    [[ -f "$RUN_DIR/app.pid" ]] && cat "$RUN_DIR/app.pid"
}

scratch_dir() {
    [[ -f "$RUN_DIR/scratch" ]] && echo "$SUPPORT/$(cat "$RUN_DIR/scratch")"
}

evidence_dir() {
    [[ -n "${RUN_ID:-}" ]] || fail "export RUN_ID first: export RUN_ID=\$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$EVIDENCE_ROOT/$RUN_ID"
    echo "$EVIDENCE_ROOT/$RUN_ID"
}

# sqlite3 on the scratch history store, read-only.
store_query() {
    sqlite3 -readonly "file:$(scratch_dir)/default.store?mode=ro" "$1"
}
