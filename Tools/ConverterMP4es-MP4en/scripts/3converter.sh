#!/usr/bin/env bash
set -euo pipefail

# Dynamic paths based on the current user ($HOME)
BASE_DIR="$HOME/doblaje"
VENV_ACTIVATE="$BASE_DIR/ste/bin/activate"
SCRIPT_PY="$BASE_DIR/doblaje.py"
INPUT_DIR="$BASE_DIR/input"
OUTPUT_DIR="$BASE_DIR/output"

# Ensure input/output directories exist
mkdir -p "$INPUT_DIR" "$OUTPUT_DIR"

echo "=========================================="
echo "   Spanish -> English Dubbing Launcher    "
echo "=========================================="
echo "Input folder : $INPUT_DIR"
echo "Output folder: $OUTPUT_DIR"
echo ""

# 1. Ask to activate the environment
read -r -p "Do you want to activate the dubbing application now? [y/N]: " activate_ans
case "${activate_ans,,}" in
    y|yes)
        if [ ! -f "$VENV_ACTIVATE" ]; then
            echo "Error: Virtual environment not found at $VENV_ACTIVATE"
            exit 1
        fi
        # shellcheck disable=SC1090
        source "$VENV_ACTIVATE"
        echo "Virtual environment activated."
        ;;
    *)
        echo "Cancelled. Run this script again when you are ready."
        exit 0
        ;;
esac

# 2. List files inside input/
echo ""
echo "Place your Spanish MP4/MKV or MP3/WAV files in:"
echo "  $INPUT_DIR"
echo ""
read -r -p "Press Enter once your file is inside the input folder..."

mapfile -t input_files < <(find "$INPUT_DIR" -maxdepth 1 -type f \( \
    -iname "*.mp4" -o -iname "*.mkv" -o -iname "*.mp3" -o -iname "*.wav" -o -iname "*.m4a" \
\) | sort)

if [ "${#input_files[@]}" -eq 0 ]; then
    echo "No supported audio/video files found in $INPUT_DIR."
    exit 1
fi

echo ""
echo "=== Select input file ==="
for i in "${!input_files[@]}"; do
    printf "  %d) %s\n" "$((i + 1))" "$(basename "${input_files[$i]}")"
done

selected_file=""
while [ -z "$selected_file" ]; do
    read -r -p "Enter file number [1-${#input_files[@]}]: " fchoice
    if [[ "$fchoice" =~ ^[0-9]+$ ]] && [ "$fchoice" -ge 1 ] && [ "$fchoice" -le "${#input_files[@]}" ]; then
        selected_file="${input_files[$((fchoice - 1))]}"
    else
        echo "Invalid choice."
    fi
done

# 3. Select Piper voice (shows downloaded vs not downloaded)
VOICES=(
    "en_US-john-medium|Male, deeper & calm tone"
    "en_US-ryan-medium|Male, natural & clear (great for tutorials)"
    "en_US-lessac-medium|Female, neutral & crisp (general narration)"
    "en_US-bryce-medium|Male, energetic / younger tone"
)

echo ""
echo "=== Select English Piper voice ==="
for i in "${!VOICES[@]}"; do
    vname="${VOICES[$i]%%|*}"
    vdesc="${VOICES[$i]#*|}"
    if [ -f "$BASE_DIR/${vname}.onnx" ]; then
        status="[Downloaded]"
    else
        status="[Will download]"
    fi
    printf "  %d) %-20s %-16s - %s\n" "$((i + 1))" "$vname" "$status" "$vdesc"
done

voice_name=""
while [ -z "$voice_name" ]; do
    read -r -p "Enter voice number [1-${#VOICES[@]}]: " vchoice
    if [[ "$vchoice" =~ ^[0-9]+$ ]] && [ "$vchoice" -ge 1 ] && [ "$vchoice" -le "${#VOICES[@]}" ]; then
        voice_name="${VOICES[$((vchoice - 1))]%%|*}"
    else
        echo "Invalid choice."
    fi
done

voice_path="$BASE_DIR/${voice_name}.onnx"
if [ ! -f "$voice_path" ]; then
    echo "Downloading voice model: $voice_name ..."
    (cd "$BASE_DIR" && python -m piper.download_voices "$voice_name")
fi

# 4. Select Whisper model
echo ""
echo "=== Select faster-whisper model (CPU int8) ==="
echo "  1) base   - Fastest on older CPUs"
echo "  2) small  - Balanced speed & accuracy"
echo "  3) medium - Higher accuracy (slower, more RAM)"

whisper_model=""
while [ -z "$whisper_model" ]; do
    read -r -p "Enter model number [1-3]: " mchoice
    case "$mchoice" in
        1) whisper_model="base" ;;
        2) whisper_model="small" ;;
        3) whisper_model="medium" ;;
        *) echo "Invalid choice." ;;
    esac
done

# 5. Ask about subtitles
echo ""
read -r -p "Generate Kdenlive-ready .srt subtitles? [Y/n]: " srt_ans
srt_flag=""
case "${srt_ans,,}" in
    n|no) srt_flag="--no-srt" ;;
esac

# 6. Build and run command (-t 0 is default in doblaje.py)
cmd=(python "$SCRIPT_PY" "$selected_file" -t 0 -m "$whisper_model" -v "$voice_path")
if [ -n "$srt_flag" ]; then
    cmd+=("$srt_flag")
fi

echo ""
echo "Running: ${cmd[*]}"
"${cmd[@]}"

# 7. Move generated outputs into the fixed output/ folder
base_name="$(basename "${selected_file%.*}")"
for out_ext in "_en.mp4" "_en.mp3" "_en.srt"; do
    src="$INPUT_DIR/${base_name}${out_ext}"
    if [ -f "$src" ]; then
        mv -f "$src" "$OUTPUT_DIR/"
    fi
done

echo ""
echo "=========================================="
echo "Done! Your translated files are ready in:"
echo "  $OUTPUT_DIR"
ls -lh "$OUTPUT_DIR/${base_name}_en"* 2>/dev/null || true
echo "=========================================="
