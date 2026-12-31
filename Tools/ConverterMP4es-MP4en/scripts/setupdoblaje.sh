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

# 2. Ask for project directory and venv name (validated against spaces/special chars)
is_valid_name() {
    [[ "$1" =~ ^[a-zA-Z0-9._-]+$ ]]
}

folder_name=""
while [ -z "$folder_name" ]; do
    read -r -p "Project folder name [doblaje]: " input_folder
    input_folder="${input_folder:-doblaje}"
    if is_valid_name "$input_folder"; then
        folder_name="$input_folder"
    else
        echo "Invalid name. Use only letters, numbers, dots (.), underscores (_), or hyphens (-)."
    fi
done
project_dir="$HOME/$folder_name"

venv_name=""
while [ -z "$venv_name" ]; do
    read -r -p "Virtual environment folder name [ste]: " input_venv
    input_venv="${input_venv:-ste}"
    if is_valid_name "$input_venv"; then
        venv_name="$input_venv"
    else
        echo "Invalid name. Use only letters, numbers, dots (.), underscores (_), or hyphens (-)."
    fi
done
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

# 4. Persist configuration for run_dub.sh & converter.sh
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

# 5. Automatically copy doblaje.py, converter.sh, and run_dub.sh from installer's folder
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

echo ""
echo "=== Step 4: Installing scripts into $project_dir ==="
for file in doblaje.py converter.sh run_dub.sh; do
    if [ -f "$SCRIPT_DIR/$file" ]; then
        if [ "$SCRIPT_DIR/$file" != "$project_dir/$file" ]; then
            cp -f "$SCRIPT_DIR/$file" "$project_dir/$file"
        fi
        echo "  [OK] Installed $file -> $project_dir/$file"
    else
        echo "  [WARN] $file not found in $SCRIPT_DIR. Copy it manually to $project_dir/"
    fi
done

if [ -f "$project_dir/converter.sh" ]; then
    chmod +x "$project_dir/converter.sh"
fi

if [ -f "$project_dir/run_dub.sh" ]; then
    chmod +x "$project_dir/run_dub.sh"
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$project_dir/run_dub.sh" "$HOME/.local/bin/dub"
    echo "  [OK] Shortcut created: $HOME/.local/bin/dub -> $project_dir/run_dub.sh"
elif [ -f "$project_dir/converter.sh" ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$project_dir/converter.sh" "$HOME/.local/bin/dub"
    echo "  [WARN] run_dub.sh missing; fallback shortcut created -> $project_dir/converter.sh"
fi

# 6. Ensure $HOME/.local/bin is in PATH for future sessions if 'dub' is not found
if ! command -v dub >/dev/null 2>&1; then
    PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'
    touch "$HOME/.bashrc"
    if ! grep -Fqx "$PATH_LINE" "$HOME/.bashrc"; then
        printf '\n%s\n' "$PATH_LINE" >> "$HOME/.bashrc"
        echo "  [OK] Added \$HOME/.local/bin to ~/.bashrc"
    fi
    echo "  [NOTE] Run 'source ~/.bashrc' (or reopen your terminal) to use the 'dub' command."
fi

echo ""
echo "=========================================="
echo "Setup complete!"
echo "Config file : $config_file"
echo "Project dir : $project_dir"
echo "Input dir   : $input_dir"
echo "Output dir  : $output_dir"
echo "Venv path   : $venv_path"
echo "Run command : dub  (via $project_dir/run_dub.sh)"
echo "=========================================="
