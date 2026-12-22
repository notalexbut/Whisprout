"""macOS regression test. Run with Whisprout's own Python after the 16 GB setup."""
from pathlib import Path
import array
import base64
import ctypes
import io
import json
import subprocess
import sys
import tempfile
import time
import wave

base = Path.home() / "Library/Application Support/Whisprout"
sys.path.insert(0, str(Path(sys.executable).parents[2] / "deps"))
from PIL import Image, ImageDraw
engine = Path(__file__).resolve().parents[1] / "Source/engine.py"
voice = "Qwen3-ASR-1.7B-6bit"
editor = "Qwen3.5-2B-4bit"

def footprint(pid):
    # proc_pid_rusage, RUSAGE_INFO_V2. Only inspect this test's own child.
    data = (ctypes.c_uint64 * 20)()
    if ctypes.CDLL(None).proc_pid_rusage(pid, 2, ctypes.byref(data)) != 0:
        raise RuntimeError("Could not inspect test worker")
    return data[9] / 1e9

def sample():
    if len(sys.argv) > 1:
        return Path(sys.argv[1]).read_bytes()
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder)
        subprocess.run(["say", "-v", "Tingting", "-o", path/"voice.aiff",
                        "嗯，明天下午三点，帮我把这个项目的测试结果发给小李。"],check=True)
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@16000", "-c", "1",
                        path/"voice.aiff", path/"voice.wav"],check=True)
        return (path/"voice.wav").read_bytes()

with wave.open(io.BytesIO(sample()), "rb") as audio:
    samples = array.array("h", audio.readframes(audio.getnframes()))
    pcm = base64.b64encode(array.array("f",(n/32768 for n in samples))).decode()
    rate = audio.getframerate()
im = Image.new("RGB",(600,200),"white")
ImageDraw.Draw(im).text((20,60),"Project: Qwen and MLX",fill="black",font_size=36)
buf=io.BytesIO()
im.save(buf,format="PNG")
picture = dict(image=base64.b64encode(buf.getvalue()).decode())

def run(profile, quick, missing=False):
    cmd = [sys.executable, "-I", "-u", "-B", engine, profile, voice, editor, "--offline"]
    if quick:
        cmd.append("--quick")
    p = subprocess.Popen(cmd,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    def write(payload):
        print(json.dumps(payload), file=p.stdin, flush=True)
    def receive(event):
        while True:
            row = json.loads(p.stdout.readline())
            if row["event"] in ("progress","raw"):
                continue
            assert row["event"] == event, row
            return row
    def measure(label):
        time.sleep(.35)
        value = footprint(p.pid)
        print(f"{label}: {value:.3f} GB", flush=True)
        return value
    def toggle(enabled):
        t = time.monotonic()
        write(dict(editor=enabled))
        row=receive("editor")
        assert row["loaded"] == (enabled and not missing), row
        print(f"editor={row['loaded']} in {time.monotonic()-t:.2f}s", row.get("label",""),flush=True)
    def speak(smart):
        write(dict(pcm=pcm,rate=rate,smart=smart))
        row=receive("result")
        print(row, flush=True)
        assert "三点" in row["text"]
        return row
    try:
        row = receive("ready")
        assert row["loaded"] == (not quick and not missing), row
        measure("launch")
        if missing:
            toggle(True)
            speak(False)
            return
        if not quick:
            toggle(False)
        original = speak(False)
        first = measure("ASR only")
        toggle(True)
        write(picture)
        assert speak(True).get("visual")
        both = measure("ASR + cleanup after image")
        toggle(False)
        assert speak(False) == original
        off = measure("ASR only after cleanup")
        assert both-off > 1.0, (both,off)
        toggle(True)
        assert not speak(True).get("visual")
        toggle(False)
        again = measure("ASR only after second unload")
        assert again < off + .3 and both-again > 1.0, (first,both,off,again)
    finally:
        p.stdin.close()
        try:
            p.wait(timeout=15)
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait()

run(base, True)
with tempfile.TemporaryDirectory() as folder:
    models=Path(folder)/"Models"
    models.mkdir()
    (models/voice).symlink_to(base/"Models"/voice)
    run(folder,True,True)
    run(folder,False,True)
