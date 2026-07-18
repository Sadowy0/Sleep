#!/usr/bin/env bash
# =============================================================================
#  build_and_run.sh
#  Builds Sleep.app in Release mode, copies it to /Applications, and launches.
# =============================================================================
set -euo pipefail

# ── Configuration ─────────────────────────────────────────────────────────────
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_FILE="$PROJECT_ROOT/Sleep.xcodeproj"
SCHEME="Sleep"
CONFIGURATION="Release"
BUILD_DIR="$PROJECT_ROOT/build"
APP_NAME="Sleep.app"
DERIVED_DATA="$BUILD_DIR/DerivedData"
PRODUCTS_DIR="$BUILD_DIR/Products/Release"

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RESET='\033[0m'

log()    { echo -e "${CYAN}[Sleep]${RESET} $*"; }
ok()     { echo -e "${GREEN}[Sleep]${RESET} $*"; }
warn()   { echo -e "${YELLOW}[Sleep]${RESET} $*"; }
err()    { echo -e "${RED}[Sleep]${RESET} $*" >&2; exit 1; }

# ── Preflight ─────────────────────────────────────────────────────────────────
command -v xcodebuild &>/dev/null || err "xcodebuild not found. Install Xcode first."

if [ ! -d "$PROJECT_FILE" ]; then
    err "Xcode project not found at: $PROJECT_FILE"
fi

# ── Kill any running instance ─────────────────────────────────────────────────
if pgrep -x "Sleep" &>/dev/null; then
    warn "Zatrzymuję działający proces Sleep…"
    pkill -x "Sleep" || true
    sleep 0.5
fi

# ── Build ─────────────────────────────────────────────────────────────────────
log "Buduję $SCHEME ($CONFIGURATION)…"
mkdir -p "$BUILD_DIR"

xcodebuild \
    -project "$PROJECT_FILE" \
    -scheme   "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -derivedDataPath "$DERIVED_DATA" \
    SYMROOT="$BUILD_DIR/Products" \
    OBJROOT="$BUILD_DIR/Intermediates" \
    clean build \
    | grep -E "^(Build|error:|warning:|CompileSwift|Ld |note:)" \
    || true

APP_SRC="$PRODUCTS_DIR/$APP_NAME"

if [ ! -d "$APP_SRC" ]; then
    err "Nie znaleziono zbudowanej aplikacji: $APP_SRC"
fi

ok "Build zakończony pomyślnie."

# ── Copy to /Applications ─────────────────────────────────────────────────────
DEST="/Applications/$APP_NAME"

log "Kopiuję Sleep.app → /Applications…"
if [ -d "$DEST" ]; then
    rm -rf "$DEST"
fi
cp -R "$APP_SRC" /Applications/

ok "Sleep.app zainstalowany w /Applications."

# ── Launch ────────────────────────────────────────────────────────────────────
log "Uruchamiam Sleep…"
open "$DEST"
ok "Sleep uruchomiony! 🌙"
