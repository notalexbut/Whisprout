# Whisprout guide

[Back to Whisprout](../README.md)

## First launch

Open the [DMG](https://github.com/notalexbut/Whisprout/releases/latest/download/Whisprout.dmg), double-click **Install Whisprout**, then click **Install & Open**. Whisprout opens from Applications. If this build is already installed, it opens directly.

To update, double-click **Install Whisprout** in the new DMG and choose **Update & Open**. Copy any history you need first. Quitting clears the current session’s history but keeps your models and settings.

After launch, Whisprout tries to eject the matching disk image. If it’s busy, eject it later in Finder. The downloaded file stays on your Mac. If macOS blocks the first launch, see [Apple’s guidance](https://support.apple.com/en-us/102445).

Click **Start setup** to download any missing models. Allow Microphone for recording and Accessibility for the shortcut and text insertion. On some macOS versions, the switch appears under **Privacy & Security → Device Control and Data Access**. If Whisprout is missing from the list, drag the icon from the floating guide into the list. Screen Recording is only needed for Smart Rewrite.

## One shortcut, two ways to record

<img align="right" src="en-settings.png" width="245" alt="Recording mode, language detection and local model selection in Settings">

**Auto** supports both gestures on the same key. Hold **Right ⌘** while you speak and release to type. For a longer thought, tap once, speak hands-free and tap again to finish. If you prefer just one gesture, use the gear → **Recording** → **Hold** or **Toggle**.

To change the shortcut, click it on the home screen and press a single key such as Right ⌥ or F6, or a combination such as **⌃⌥K**. Esc cancels. A plain letter can take over typing that character while the app runs, so Whisprout asks before assigning it.

Choose **Input device** on the home screen or in the menu bar. Whisprout follows the system default unless you select a microphone. If it disconnects, reconnect it or choose another input.

The home screen estimates memory used by the loaded models. Turning Smart Rewrite off unloads the second model. The total in Activity Monitor can be higher because it includes the runtime and other buffers.

**Dictation history** lets you expand, copy or delete any of the last 20 results. Quitting clears the list.

<br clear="right">

## Common questions

<details>
<summary><strong>How much space do I need? Which models run on my Mac?</strong></summary>

Whisprout uses total unified memory to recommend a pair. You can pick models manually. Setup prepares both for offline switching, even if you plan to start in Quick mode. Allow about 1 GB for the installed app, which includes its runtime, plus the model files below.

| Unified memory | Qwen3-ASR | Qwen3.5 Smart Rewrite | Model files |
| --- | --- | --- | --- |
| Below 16 GB | 0.6B Q6 | 0.8B Q4 | 1.5 GB |
| 16 to under 24 GB | 1.7B Q6 | 2B Q4 | 3.8 GB |
| 24 to under 32 GB | 1.7B Q6 | 4B Q4 | 5.1 GB |
| 32 to under 48 GB | 1.7B Q8 | 4B Q4 | 5.5 GB |
| 48 GB and up | 1.7B Q8 | 9B Q4 | 8.4 GB |

Q4, Q6 and Q8 mean 4-, 6- and 8-bit quantization. File sizes are rounded, based on the [model catalog](../Source/models.json). The app can reuse verified copies in supported Hugging Face and TypeWhisper caches. Local testing used an M1 Pro with 16 GB.

</details>

<details>
<summary><strong>What stays on my Mac?</strong></summary>

Whisprout processes audio, window images and transcripts locally through private pipes. It does not write audio or screenshots to files. Up to 20 dictations stay in memory. You can delete individual entries. Quitting clears all history. Preferences and vocabulary persist locally. Models live under `~/Library/Application Support/Whisprout/Models`. The signed download includes the runtime inside the app.

Insertion may briefly use the system clipboard. Clipboard managers can retain text, and the app you dictate into handles the inserted text according to its own settings.

</details>

<details>
<summary><strong>What if permissions or the shortcut don’t work?</strong></summary>

After an update, Whisprout skips permissions that still work. In Accessibility or Screen Recording, turn on the existing entry first. If it’s already on, toggle it off and back on. If that fails, select Whisprout, click **−**, then drag the icon from the guide and turn it on. If macOS asks to **Quit & Reopen**, accept it. Setup resumes on relaunch.

Quit TypeWhisper if it uses the same key, or change the shortcut. Dictation is limited to two minutes per recording. Some web editors don’t confirm insertion. Press **⌃⌥C** to copy the last result and **⌘V** to paste it.

</details>

<details>
<summary><strong>How can I verify the download?</strong></summary>

Download [SHA256SUMS](https://github.com/notalexbut/Whisprout/releases/latest/download/SHA256SUMS) into the same folder as the DMG. In that folder, run `shasum -a 256 -c SHA256SUMS`. Expect `Whisprout.dmg: OK`. This checks file integrity.

</details>

## Build from source

The [Mac download](https://github.com/notalexbut/Whisprout/releases/latest/download/Whisprout.dmg) is ready to install. To build the native SwiftUI app yourself, install Apple Command Line Tools and [uv](https://docs.astral.sh/uv/) on Apple silicon.

```sh
git clone https://github.com/notalexbut/Whisprout.git
cd Whisprout
bash test.sh
bash build.sh dist
bash dmg.sh dist
```

Use an empty output directory. The build downloads CPython 3.12.12 and the [pinned MLX dependencies](../requirements.txt), then creates `dist/Whisprout.dmg`. It needs no model weights or developer certificate. GitHub Actions builds test artifacts. The public DMG is signed and notarized separately.

To test local inference with the signed release, install the 16 GB model pair and the Samantha and Tingting system voices. From the repository root, run

```sh
/Applications/Whisprout.app/Contents/Resources/Runtime/python/bin/python3.12 -I -B Tests/engine_check.py
```

[Report an issue](https://github.com/notalexbut/Whisprout/issues) · [Third-party notices](../THIRD_PARTY.md)
