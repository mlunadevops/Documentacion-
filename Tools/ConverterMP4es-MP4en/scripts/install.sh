#!/usr/bin/env bash
set -euo pipefail

BASE_URL="https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts"
SRC_DIR="$HOME/dub-src"
CONFIG_FILE="${DOBLAJE_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/doblaje/config.env}"

echo "======================================================"
echo "   Spanish -> English Dubbing Suite - Web Installer   "
echo "======================================================"
echo ""
echo "We are about to download and install the dubbing app"
echo "and its required dependencies on your system."
echo ""
read -r -p "Do you want to proceed? [Y/n]: " confirm
case "${confirm,,}" in
    n|no)
        echo "Installation cancelled."
        exit 0
        ;;
esac

# 1. Check for curl
if ! command -v curl >/dev/null 2>&1; then
    echo ""
    echo "[ERROR] 'curl' is required to download the scripts."
    echo "Please install it first with: sudo apt-get update && sudo apt-get install -y curl"
    exit 1
fi

# 2. Download scripts into temporary source directory
echo ""
echo "=== Downloading scripts into $SRC_DIR ==="
mkdir -p "$SRC_DIR"
cd "$SRC_DIR"

for file in setupdoblaje.sh doblaje.py converter.sh run_dub.sh; do
    curl -fsSL -o "$file" "$BASE_URL/$file"
    echo "  [OK] Downloaded $file"
done

chmod +x setupdoblaje.sh converter.sh run_dub.sh

# 3. Run the main installer
echo ""
echo "=== Starting main setup (setupdoblaje.sh) ==="
./setupdoblaje.sh

# 4. Post-installation verification
echo ""
echo "=== Verifying installation ==="
all_ok=true

check_item() {
    local label="$1"
    local condition="$2"
    if eval "$condition"; then
        echo "  [OK] $label"
    else
        echo "  [FAIL] $label"
        all_ok=false
    fi
}

check_item "Config file ($CONFIG_FILE)" '[ -f "$CONFIG_FILE" ]'

if [ -f "$CONFIG_FILE" ]; then
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
    PROJECT_DIR="${PROJECT_DIR:-$HOME/doblaje}"
    VENV_NAME="${VENV_NAME:-ste}"
    VENV_PATH="${VENV_PATH:-$PROJECT_DIR/$VENV_NAME}"

    check_item "Engine script ($PROJECT_DIR/doblaje.py)" '[ -f "$PROJECT_DIR/doblaje.py" ]'
    check_item "Launcher script ($PROJECT_DIR/converter.sh)" '[ -x "$PROJECT_DIR/converter.sh" ]'
    check_item "Wrapper script ($PROJECT_DIR/run_dub.sh)" '[ -x "$PROJECT_DIR/run_dub.sh" ]'
    check_item "Virtual environment Python ($VENV_PATH/bin/python)" '[ -x "$VENV_PATH/bin/python" ]'

    if [ -L "$HOME/.local/bin/dub" ]; then
        dub_target="$(readlink -f -- "$HOME/.local/bin/dub" 2>/dev/null || true)"
        expected_target="$(readlink -f -- "$PROJECT_DIR/run_dub.sh" 2>/dev/null || true)"
        if [ -n "$dub_target" ] && [ "$dub_target" = "$expected_target" ]; then
            echo "  [OK] Global shortcut ($HOME/.local/bin/dub -> $PROJECT_DIR/run_dub.sh)"
        else
            echo "  [FAIL] Global shortcut ($HOME/.local/bin/dub points to: ${dub_target:-unresolved})"
            all_ok=false
        fi
    else
        echo "  [FAIL] Global shortcut ($HOME/.local/bin/dub is not a symlink)"
        all_ok=false
    fi
else
    check_item "Global shortcut ($HOME/.local/bin/dub)" '[ -L "$HOME/.local/bin/dub" ]'
fi

check_item "ffmpeg binary" 'command -v ffmpeg >/dev/null 2>&1'
check_item "ffprobe binary" 'command -v ffprobe >/dev/null 2>&1'

echo ""
if [ "$all_ok" = true ]; then
    echo "======================================================"
    echo "  Installation successful! The app is ready to use.   "
    echo "======================================================"
    echo ""
    echo "Next steps:"
    echo "  1. Reload your shell PATH:  source ~/.bashrc"
    echo "  2. Put your Spanish video/audio inside: ${INPUT_DIR:-~/doblaje/input}"
    echo "  3. Run the app with:        dub"
    echo ""
    echo "(Optional) You can safely remove the temporary folder: rm -rf $SRC_DIR"
else
    echo "======================================================"
    echo "  Installation completed with warnings/errors.        "
    echo "  Please review the [FAIL] items above.               "
    echo "======================================================"
    exit 1
fi
