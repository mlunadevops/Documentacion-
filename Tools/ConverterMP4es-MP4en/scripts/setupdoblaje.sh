#!/usr/bin/env bash
set -euo pipefail

SUDO_KEEPALIVE_PID=""

cleanup() {
    if [ -n "${SUDO_KEEPALIVE_PID}" ]; then
        kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

# 1. Validate sudo / root authentication upfront
if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Root/sudo privileges are required to install system packages."
    sudo -v
    while true; do
        sudo -n true
        sleep 50
        kill -0 "$$" 2>/dev/null || exit
    done 2>/dev/null &
    SUDO_KEEPALIVE_PID=$!
    APT_PREFIX="sudo"
else
    APT_PREFIX=""
fi

echo "=== Step 1: Updating APT and installing system dependencies ==="
${APT_PREFIX} apt-get update
DEBIAN_FRONTEND=noninteractive ${APT_PREFIX} apt-get install -y python3 python3-venv python3-pip ffmpeg

# 2. Ask for project directory and venv name
read -r -p "Project folder name [doblaje]: " folder_name
folder_name="${folder_name:-doblaje}"
project_dir="$HOME/$folder_name"

read -r -p "Virtual environment folder name [ste]: " venv_name
venv_name="${venv_name:-ste}"
venv_path="$project_dir/$venv_name"

mkdir -p "$project_dir/cache" "$project_dir/input" "$project_dir/output"
cd "$project_dir"

echo "=== Step 2: Creating virtual environment and installing Python packages ==="
python3 -m venv "$venv_path"
# shellcheck disable=SC1091
source "$venv_path/bin/activate"
pip install --upgrade pip
pip install faster-whisper piper-tts

# 3. Interactive initial Piper voice menu
echo ""
echo "=== Step 3: Select default English Piper voice ==="
echo "  1) en_US-john-medium    - Male, deeper & calm tone"
echo "  2) en_US-ryan-medium    - Male, natural & clear (great for tutorials)"
echo "  3) en_US-lessac-medium  - Female, neutral & crisp (general narration)"
echo "  4) en_US-bryce-medium   - Male, energetic / younger tone"

voice_model=""
while [ -z "$voice_model" ]; do
    read -r -p "Enter voice number [1-4]: " choice
    case "$choice" in
        1) voice_model="en_US-john-medium" ;;
        2) voice_model="en_US-ryan-medium" ;;
        3) voice_model="en_US-lessac-medium" ;;
        4) voice_model="en_US-bryce-medium" ;;
        *) echo "Invalid option. Please choose 1, 2, 3, or 4." ;;
    esac
done

echo "Downloading voice model: $voice_model ..."
python -m piper.download_voices "$voice_model"

echo ""
echo "=========================================="
echo "Base setup complete!"
echo "Project dir : $project_dir"
echo "Input dir   : $project_dir/input"
echo "Output dir  : $project_dir/output"
echo "Venv path   : $venv_path"
echo "Next step   : Place doblaje.py and converter.sh in $project_dir/"
echo "=========================================="
