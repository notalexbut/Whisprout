"""Run with the app's bundled Python -I after the recommended 16 GB setup."""
import array
import base64
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

support = Path.home() / "Library/Application Support/Whisprout"
sys.path.insert(0, str(Path(sys.executable).parents[2] / "deps"))
from PIL import Image, ImageDraw

engine = Path(__file__).resolve().parents[1] / "Source/engine.py"
voice, editor = "Qwen3-ASR-1.7B-6bit", "Qwen3.5-2B-4bit"

def sample(voice, sentence):
    with tempfile.TemporaryDirectory() as folder:
        source = Path(folder) / "voice.aiff"
        target = Path(folder) / "voice.wav"
        subprocess.run(["say", "-v", voice, "-o", source, sentence], check=True)
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@16000", "-c", "1", source, target], check=True)
        with wave.open(str(target), "rb") as f:
            pcm = array.array("h", f.readframes(f.getnframes()))
        assert len(pcm) > 16000
        return base64.b64encode(array.array("f", (x/32768 for x in pcm))).decode()

def run(profile, requests):
    child = subprocess.run([sys.executable, "-I", "-u", "-B", engine, profile, voice, editor, "--offline"],
            input="".join(json.dumps(item)+"\n" for item in requests), text=True, capture_output=True, timeout=240)
    return [json.loads(row) for row in child.stdout.splitlines() if row.startswith("{")]

with tempfile.TemporaryDirectory() as directory:
    assert run(directory, [])[-1]["event"] == "fatal", "missing model must fail offline"

image = Image.new("RGB", (650, 240), "white")
ImageDraw.Draw(image).text((24,50), "Project: Qwen and MLX", fill="black", font_size=40)
data = io.BytesIO()
image.save(data, format="PNG")
zh = sample("Tingting", "嗯，明天下午三点，帮我把这个项目的测试结果发给小李。")
en = sample("Samantha", "This is a local voice recognition test. The project uses Quin and M L X on an Apple M one Pro.")
mixed = sample("Tingting", "请把这个项目推到 GitHub，然后发一个 download link 给我。")
events = run(support, [
    dict(pcm=en, rate=16000, smart=False, language="en", terms=["MLX"]),
    dict(image=base64.b64encode(data.getvalue()).decode()),
    dict(pcm=en, rate=16000, smart=True),
    dict(pcm=zh, rate=16000, smart=True, language="zh", terms=["小李"]),
    dict(pcm=base64.b64encode(bytes(80000)).decode(), rate=16000, smart=True),
    dict(pcm=mixed, rate=16000, smart=True, terms=["GitHub", "download link"])
])
results = [e for e in events if e["event"] == "result"]
for item in events:
    if item["event"] != "progress":
        print(item)
assert len(results) == 5
assert results[0]["text"] and results[1].get("visual")
assert not results[2].get("visual") and "三点" in results[2]["text"]
assert not results[3]["text"]

assert "项目" in results[4]["text"] and "github" in results[4]["text"].lower()
