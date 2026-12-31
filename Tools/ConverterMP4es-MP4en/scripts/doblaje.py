import argparse
import glob
import os
import shutil
import subprocess
import sys
import tempfile

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CACHE_DIR = os.path.join(SCRIPT_DIR, "cache")
os.environ.setdefault("HF_HOME", CACHE_DIR)
os.environ.setdefault("XDG_CACHE_HOME", CACHE_DIR)

from faster_whisper import WhisperModel

DEFAULT_WHISPER_MODEL = "medium"
AUDIO_EXTS = {".mp3", ".wav", ".m4a", ".aac", ".ogg", ".flac"}


def resolve_default_piper_model() -> str:
    """Pick the first *.onnx model in SCRIPT_DIR, falling back to lessac."""
    onnx_files = sorted(glob.glob(os.path.join(SCRIPT_DIR, "*.onnx")))
    if onnx_files:
        return onnx_files[0]
    return os.path.join(SCRIPT_DIR, "en_US-lessac-medium.onnx")


DEFAULT_PIPER_MODEL = resolve_default_piper_model()


def run_ffmpeg(cmd: list[str], step_label: str) -> None:
    """Run an FFmpeg command and print stderr only if it fails."""
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        print(f"Error during {step_label} (exit code {result.returncode}).")
        if result.stderr:
            print(result.stderr.strip())
        sys.exit(result.returncode)


def install_apt_ffmpeg() -> bool:
    """Attempt to install ffmpeg (which provides ffprobe) via apt-get with live progress."""
    if shutil.which("apt-get") is None:
        return False

    prefix = []
    if hasattr(os, "geteuid") and os.geteuid() != 0:
        if shutil.which("sudo") is None:
            return False
        prefix = ["sudo"]

    env = os.environ.copy()
    env["DEBIAN_FRONTEND"] = "noninteractive"

    print("Automatic installation started: ffmpeg / ffprobe (via apt-get).")
    print("This may take a few minutes and requires free disk space. Showing live progress...")

    update = subprocess.run(
        [*prefix, "apt-get", "update"],
        env=env,
        stdout=sys.stdout,
        stderr=sys.stderr,
    )
    if update.returncode != 0:
        return False

    install = subprocess.run(
        [*prefix, "apt-get", "install", "-y", "ffmpeg"],
        env=env,
        stdout=sys.stdout,
        stderr=sys.stderr,
    )
    return install.returncode == 0


def install_pip_piper() -> bool:
    """Attempt to install piper-tts with live progress in the active Python environment."""
    print("Automatic installation started: piper-tts (via pip).")
    print(
        "Warning: Downloading Piper and its dependencies (such as torch/runtime libraries) "
        "can take a long time and requires significant disk space. Showing live progress..."
    )

    pip_cmd = [
        sys.executable,
        "-m",
        "pip",
        "install",
        "--progress-bar",
        "on",
        "piper-tts",
    ]
    res = subprocess.run(pip_cmd, stdout=sys.stdout, stderr=sys.stderr)
    if res.returncode == 0:
        return True

    # Fallback for PEP 668 externally managed environments if not in a venv
    if os.environ.get("VIRTUAL_ENV") is None:
        print("Retrying piper-tts installation with --break-system-packages (live progress)...")
        res_break = subprocess.run(
            [*pip_cmd, "--break-system-packages"],
            stdout=sys.stdout,
            stderr=sys.stderr,
        )
        return res_break.returncode == 0
    return False


def ensure_dependencies() -> None:
    """Verify ffmpeg, ffprobe, and piper at startup; auto-install if missing."""
    missing_ffmpeg = shutil.which("ffmpeg") is None or shutil.which("ffprobe") is None
    if missing_ffmpeg:
        print("Missing ffmpeg/ffprobe dependency. Starting automatic installation...")
        if not install_apt_ffmpeg() or shutil.which("ffmpeg") is None or shutil.which("ffprobe") is None:
            print("Error: Could not automatically install ffmpeg/ffprobe. Please install it manually and retry.")
            sys.exit(1)
        print("ffmpeg/ffprobe installation completed.")

    if shutil.which("piper") is None:
        print("Missing piper CLI dependency. Starting automatic installation...")
        if not install_pip_piper() or shutil.which("piper") is None:
            print("Error: Could not automatically install piper. Please install piper-tts manually and retry.")
            sys.exit(1)
        print("piper-tts installation completed.")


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
    ensure_dependencies()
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
        run_ffmpeg(extract_cmd, "audio extraction")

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

        run_ffmpeg([
            "ffmpeg", "-y", *inputs,
            "-filter_complex", filter_complex,
            "-map", "[out]",
            "-c:a", "libmp3lame", "-q:a", "2", mp3_en
        ], "audio mixing/loudnorm")

        # 5. If input is video, mux the original video stream (-c:v copy) with the new English audio
        if not is_audio_only:
            print(f"[5/{total_steps}] Muxing original video (lossless copy) with English audio into {mp4_en}...")
            run_ffmpeg([
                "ffmpeg", "-y",
                "-i", args.input_file,
                "-i", mp3_en,
                "-map", "0:v:0",
                "-map", "1:a:0",
                "-c:v", "copy",
                "-c:a", "aac", "-b:a", "192k",
                "-shortest",
                mp4_en
            ], "video muxing")

    print("\nDone! Generated files:")
    if not is_audio_only:
        print(f" - Dubbed video (lossless): {mp4_en}")
    print(f" - Dubbed audio (MP3):      {mp3_en}")
    if not args.no_srt:
        print(f" - Subtitles (SRT):         {srt_en}")


if __name__ == "__main__":
    main()
