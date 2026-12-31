#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${DOBLAJE_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/doblaje/config.env}"

echo "=========================================="
echo "   Checking Dubbing App Environment...    "
echo "=========================================="

# 1. Load persistent config
if [ ! -f "$CONFIG_FILE" ]; then
    echo "[ERROR] Config file not found: $CONFIG_FILE"
    echo "Please run setupdoblaje.sh (or install.sh) first."
    exit 1
fi

# shellcheck disable=SC1090
source "$CONFIG_FILE"

PROJECT_DIR="${PROJECT_DIR:-$HOME/doblaje}"
VENV_NAME="${VENV_NAME:-ste}"
VENV_PATH="${VENV_PATH:-$PROJECT_DIR/$VENV_NAME}"
VENV_PY="$VENV_PATH/bin/python"
SCRIPT_PY="$PROJECT_DIR/doblaje.py"
CONVERTER_SH="$PROJECT_DIR/converter.sh"

# 2. Verify required files & virtual environment
if [ ! -x "$VENV_PY" ]; then
    echo "[ERROR] Virtual environment Python not found at: $VENV_PY"
    echo "Re-run setupdoblaje.sh to rebuild the environment."
    exit 1
fi

if [ ! -f "$SCRIPT_PY" ]; then
    echo "[ERROR] Engine script not found at: $SCRIPT_PY"
    exit 1
fi

if [ ! -f "$CONVERTER_SH" ]; then
    echo "[ERROR] Launcher script not found at: $CONVERTER_SH"
    exit 1
fi
chmod +x "$CONVERTER_SH"

# 3. Verify ffmpeg and ffprobe (auto-install if missing)
if ! command -v ffmpeg >/dev/null 2>&1 || ! command -v ffprobe >/dev/null 2>&1; then
    echo "[WARN] ffmpeg/ffprobe not found. Attempting automatic installation..."
    if ! command -v apt-get >/dev/null 2>&1; then
        echo "[ERROR] apt-get is unavailable. Install ffmpeg manually and retry."
        exit 1
    fi
    prefix=()
    if [ "${EUID:-$(id -u)}" -ne 0 ]; then
        if ! command -v sudo >/dev/null 2>&1; then
            echo "[ERROR] root or sudo is required to install ffmpeg."
            exit 1
        fi
        prefix=(sudo)
    fi
    DEBIAN_FRONTEND=noninteractive "${prefix[@]}" apt-get update
    DEBIAN_FRONTEND=noninteractive "${prefix[@]}" apt-get install -y ffmpeg
fi

# 4. Resolve real script path (even when invoked via ~/.local/bin/dub) and keep symlink intact
if command -v readlink >/dev/null 2>&1; then
    SELF_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
else
    SELF_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    SELF_PATH="$SELF_DIR/$(basename -- "${BASH_SOURCE[0]}")"
fi
chmod +x "$SELF_PATH"

mkdir -p "$HOME/.local/bin"
ln -sfn "$SELF_PATH" "$HOME/.local/bin/dub"

PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'
touch "$HOME/.bashrc"
if ! grep -Fqx "$PATH_LINE" "$HOME/.bashrc"; then
    printf '\n%s\n' "$PATH_LINE" >> "$HOME/.bashrc"
fi

echo "[OK] Environment verified. Launching app..."
echo ""

# 5. Execute the dubbing launcher
exec "$CONVERTER_SH"
