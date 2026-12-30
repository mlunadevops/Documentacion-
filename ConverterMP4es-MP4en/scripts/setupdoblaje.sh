#!/usr/bin/env bash
set -euo pipefail

# 1. Validate sudo / root authentication upfront
if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Root/sudo privileges are required to install system packages."
    sudo -v
    (while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done 2>/dev/null &)
    APT_PREFIX="sudo"
else
    APT_PREFIX=""
fi

echo "=== Step 1: Updating APT and installing system dependencies ==="
$APT_PREFIX apt-get update
$APT_PREFIX apt-get install -y python3 python3-venv python3-pip ffmpeg

# 2. Ask for project directory and venv name
read -r -p "Project folder name [doblaje]: " folder_name
folder_name="${folder_name:-doblaje}"
project_dir="$HOME/$folder_name"

read -r -p "Virtual environment folder name [venv]: " venv_name
venv_name="${venv_name:-venv}"
venv_path="$project_dir/$venv_name"

mkdir -p "$project_dir/cache"
cd "$project_dir"

echo "=== Step 2: Creating virtual environment and installing Python packages ==="
python3 -m venv "$venv_path"
# shellcheck disable=SC1091
source "$venv_path/bin/activate"
pip install --upgrade pip
pip install faster-whisper piper-tts

# 3. Interactive Piper voice menu
echo ""
echo "=== Step 3: Select default English Piper voice ==="
echo "  1) en_US-ryan-medium    - Male, natural & clear (great for tutorials)"
echo "  2) en_US-lessac-medium  - Female, neutral & crisp (general narration)"
echo "  3) en_US-john-medium    - Male, deeper & calm tone"
echo "  4) en_US-bryce-medium   - Male, energetic / younger tone"

voice_model=""
while [ -z "$voice_model" ]; do
    read -r -p "Enter voice number [1-4]: " choice
    case "$choice" in
        1) voice_model="en_US-ryan-medium" ;;
        2) voice_model="en_US-lessac-medium" ;;
        3) voice_model="en_US-john-medium" ;;
        4) voice_model="en_US-bryce-medium" ;;
        *) echo "Invalid option. Please choose 1, 2, 3, or 4." ;;
    esac
done

echo "Downloading voice model: $voice_model ..."
python -m piper.download_voices "$voice_model"

onnx_file="$project_dir/${voice_model}.onnx"
if [ ! -f "$onnx_file" ]; then
    found_onnx="$(find "$project_dir" -maxdepth 2 -name "${voice_model}*.onnx" | head -n 1 || true)"
    if [ -n "$found_onnx" ]; then
        onnx_file="$found_onnx"
    fi
fi

# 4. Interactive default Whisper model menu
echo ""
echo "=== Step 4: Select default faster-whisper model (CPU int8) ==="
echo "  1) base   - Fastest on older CPUs (lower accuracy on technical terms)"
echo "  2) small  - Balanced speed and accuracy (recommended for 6th-gen i5)"
echo "  3) medium - Higher accuracy (slower and uses more RAM)"

whisper_default=""
while [ -z "$whisper_default" ]; do
    read -r -p "Enter model number [1-3] (default 2): " wchoice
    wchoice="${wchoice:-2}"
    case "$wchoice" in
        1) whisper_default="base" ;;
        2) whisper_default="small" ;;
        3) whisper_default="medium" ;;
        *) echo "Invalid option. Please choose 1, 2, or 3." ;;
    esac
done

# 5. Ask for Python script filename and generate it
read -r -p "Python script filename to create [dub.py]: " script_name
script_name="${script_name:-dub.py}"
case "$script_name" in
    *.py) ;;
    *) script_name="${script_name}.py" ;;
esac

cat <<EOF > "$project_dir/$script_name"
import argparse
import os
import subprocess
import sys
import tempfile

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CACHE_DIR = os.path.join(SCRIPT_DIR, "cache")
os.environ.setdefault("HF_HOME", CACHE_DIR)
os.environ.setdefault("XDG_CACHE_HOME", CACHE_DIR)

from faster_whisper import WhisperModel

DEFAULT_PIPER_MODEL = "${onnx_file}"
DEFAULT_WHISPER_MODEL = "${whisper_default}"
AUDIO_EXTS = {".mp3", ".wav", ".m4a", ".aac", ".ogg", ".flac"}


def format_timestamp(seconds: float) -> str:
    ms = int(round(seconds * 1000))
    hrs, ms = divmod(ms, 3600000)
    mins, ms = divmod(ms, 60000)
    secs, ms = divmod(ms, 1000)
    return f"{hrs:02d}:{mins:02d}:{secs:02d},{ms:03d}"


def build_atempo_chain(speed: float) -> str:
    """Build an FFmpeg atempo filter chain supporting speeds > 2.0 safely."""
    filters = []
    remaining = speed
    while remaining > 2.0:
        filters.append("atempo=2.0")
        remaining /= 2.0
    while remaining < 0.5:
        filters.append("atempo=0.5")
        remaining /= 0.5
    filters.append(f"atempo={remaining:.2f}")
    return ",".join(filters)


def parse_args():
    parser = argparse.ArgumentParser(
        description="Translate Spanish MP4 or MP3 to English with synced Piper voice and Kdenlive-ready SRT subtitles."
    )
    parser.add_argument("input_file", help="Path to the input MP4/MKV video or MP3/WAV audio file")
    parser.add_argument(
        "-t", "--track", type=int, default=0,
        help="Audio track index to extract for video files (default: 0)"
    )
    parser.add_argument(
        "-m", "--model", default=DEFAULT_WHISPER_MODEL,
        choices=["tiny", "base", "small", "medium", "large-v3"],
        help=f"faster-whisper model size (default: {DEFAULT_WHISPER_MODEL})"
    )
    parser.add_argument(
        "-v", "--voice", default=DEFAULT_PIPER_MODEL,
        help=f"Path to Piper .onnx voice model (default: {DEFAULT_PIPER_MODEL})"
    )
    parser.add_argument(
        "--max-speed", type=float, default=1.4,
        help="Maximum speech speed-up factor to fit original timing (default: 1.4)"
    )
    parser.add_argument(
        "--no-loudnorm", action="store_true",
        help="Disable FFmpeg loudnorm volume normalization on output audio"
    )
    parser.add_argument(
        "--no-srt", action="store_true",
        help="Skip generating the separate English .srt subtitle file"
    )
    return parser.parse_args()


def main():
    args = parse_args()

    if not os.path.isfile(args.input_file):
        print(f"Error: Input file not found: {args.input_file}")
        sys.exit(1)

    if not os.path.isfile(args.voice):
        print(f"Error: Piper model not found at {args.voice}")
        sys.exit(1)

    base_name = os.path.splitext(os.path.basename(args.input_file))[0]
    ext = os.path.splitext(args.input_file)[1].lower()
    is_audio_only = ext in AUDIO_EXTS

    output_dir = os.path.dirname(os.path.abspath(args.input_file))
    srt_en = os.path.join(output_dir, f"{base_name}_en.srt")
    mp3_en = os.path.join(output_dir, f"{base_name}_en.mp3")
    mp4_en = os.path.join(output_dir, f"{base_name}_en.mp4")

    total_steps = 4 if is_audio_only else 5

    with tempfile.TemporaryDirectory(prefix="dub_") as tmp_dir:
        wav_es = os.path.join(tmp_dir, "input_es.wav")

        # 1. Extract the voice track
        print(f"[1/{total_steps}] Extracting audio from {os.path.basename(args.input_file)}...")
        extract_cmd = ["ffmpeg", "-y", "-i", args.input_file]
        if not is_audio_only:
            extract_cmd.extend(["-map", f"0:a:{args.track}"])
        extract_cmd.extend(["-ac", "1", "-ar", "16000", wav_es])
        subprocess.run(extract_cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        # 2. Transcribe and translate to English with faster-whisper (CPU int8)
        print(f"[2/{total_steps}] Transcribing and translating to English (model: {args.model}, int8)...")
        model = WhisperModel(args.model, device="cpu", compute_type="int8")
        segments, _ = model.transcribe(wav_es, language="es", task="translate", vad_filter=True)
        segments = list(segments)

        # 3. Save English .srt subtitles
        if not args.no_srt:
            print(f"[3/{total_steps}] Generating Kdenlive-ready subtitles: {srt_en}...")
            with open(srt_en, "w", encoding="utf-8") as f:
                idx = 1
                for seg in segments:
                    text = seg.text.strip()
                    if not text:
                        continue
                    start_ts = format_timestamp(seg.start)
                    end_ts = format_timestamp(seg.end)
                    f.write(f"{idx}\n{start_ts} --> {end_ts}\n{text}\n\n")
                    idx += 1
        else:
            print(f"[3/{total_steps}] Skipping subtitles (--no-srt)...")

        # 4. Synthesize English voice with Piper and align timestamps into MP3
        print(f"[4/{total_steps}] Synthesizing voice and aligning timestamps into {mp3_en}...")
        filter_parts = []
        inputs = []
        valid_count = 0

        for seg in segments:
            text = seg.text.strip()
            if not text:
                continue

            seg_wav = os.path.join(tmp_dir, f"seg_{valid_count}.wav")
            subprocess.run(
                ["piper", "--model", args.voice, "--output_file", seg_wav],
                input=text.encode("utf-8"),
                check=True
            )

            probe = subprocess.run([
                "ffprobe", "-v", "error", "-show_entries", "format=duration",
                "-of", "default=noprint_wrappers=1:nokey=1", seg_wav
            ], capture_output=True, text=True, check=True)
            actual_dur = float(probe.stdout.strip())
            target_dur = max(0.2, seg.end - seg.start)

            delay_ms = int(seg.start * 1000)
            inputs.extend(["-i", seg_wav])

            if actual_dur > target_dur:
                speed = min(args.max_speed, actual_dur / target_dur)
                tempo_filter = build_atempo_chain(speed)
                filter_parts.append(
                    f"[{valid_count}:a]{tempo_filter},adelay={delay_ms}|{delay_ms}[a{valid_count}]"
                )
            else:
                filter_parts.append(
                    f"[{valid_count}:a]adelay={delay_ms}|{delay_ms}[a{valid_count}]"
                )
            valid_count += 1

        if valid_count == 0:
            print("No speech detected in the audio.")
            sys.exit(1)

        mix_inputs = "".join(f"[a{i}]" for i in range(valid_count))
        if args.no_loudnorm:
            final_chain = f"{mix_inputs}amix=inputs={valid_count}:normalize=0[out]"
        else:
            final_chain = (
                f"{mix_inputs}amix=inputs={valid_count}:normalize=0,"
                "loudnorm=I=-16:TP=-1.5:LRA=11[out]"
            )

        filter_complex = ";".join(filter_parts) + f";{final_chain}"

        subprocess.run([
            "ffmpeg", "-y", *inputs,
            "-filter_complex", filter_complex,
            "-map", "[out]",
            "-c:a", "libmp3lame", "-q:a", "2", mp3_en
        ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        # 5. If input is video, mux the original video stream (-c:v copy) with the new English audio
        if not is_audio_only:
            print(f"[5/{total_steps}] Muxing original video (lossless copy) with English audio into {mp4_en}...")
            subprocess.run([
                "ffmpeg", "-y",
                "-i", args.input_file,
                "-i", mp3_en,
                "-map", "0:v:0",
                "-map", "1:a:0",
                "-c:v", "copy",
                "-c:a", "aac", "-b:a", "192k",
                "-shortest",
                mp4_en
            ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    print("\nDone! Generated files:")
    if not is_audio_only:
        print(f" - Dubbed video (lossless): {mp4_en}")
    print(f" - Dubbed audio (MP3):      {mp3_en}")
    if not args.no_srt:
        print(f" - Subtitles (SRT):         {srt_en}")


if __name__ == "__main__":
    main()
EOF

chmod +x "$project_dir/$script_name"

echo ""
echo "Setup complete!"
echo "Activate venv: source \"$venv_path/bin/activate\""
echo "Video example: python \"$project_dir/$script_name\" video_es.mp4 -t 0"
echo "Audio example: python \"$project_dir/$script_name\" audio_es.mp3"
