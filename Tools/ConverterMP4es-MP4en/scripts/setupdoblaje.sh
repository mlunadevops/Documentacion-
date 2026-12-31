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

cache_dir="$project_dir/cache"
input_dir="$project_dir/input"
output_dir="$project_dir/output"

mkdir -p "$cache_dir" "$input_dir" "$output_dir"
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
"$venv_path/bin/python" -m piper.download_voices "$voice_model"

# 4. Persist configuration for converter.sh (universal across users & custom names)
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/doblaje"
config_file="$config_dir/config.env"
mkdir -p "$config_dir"

cat > "$config_file" <<EOF
PROJECT_DIR="$project_dir"
VENV_NAME="$venv_name"
VENV_PATH="$venv_path"
CACHE_DIR="$cache_dir"
INPUT_DIR="$input_dir"
OUTPUT_DIR="$output_dir"
DEFAULT_VOICE="$voice_model"
EOF

echo ""
echo "=========================================="
echo "Base setup complete!"
echo "Config file : $config_file"
echo "Project dir : $project_dir"
echo "Input dir   : $input_dir"
echo "Output dir  : $output_dir"
echo "Venv path   : $venv_path"
echo "Next step   : Place doblaje.py and converter.sh in $project_dir/"
echo "=========================================="
