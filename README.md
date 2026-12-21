# Whisprout

Local push-to-talk dictation for Apple Silicon Macs. Hold **Right Command** in a text field and release to type. Whisprout runs Qwen3-ASR and optional Qwen3.5 cleanup on device.

[Download v0.2.0 beta](https://github.com/notalexbut/Whisprout/releases/tag/v0.2.0) · [简体中文](README.zh-CN.md) · [Build from source](#build-from-source)

**macOS 15+ · Apple Silicon only · No Apple notarization.** This beta uses an ad hoc signature. macOS may block first launch or ask for permissions again after an update. Verify the release checksum and review [Apple’s guidance](https://support.apple.com/en-us/102445) before deciding whether to open it. Keep Gatekeeper enabled.

## First run

<img align="right" src="Docs/en-guide.png" width="234" alt="Floating Accessibility guide with draggable Whisprout icon">

1. Quit any older copy from the menu bar. Open **Whisprout.dmg**, drag Whisprout to **Applications** and launch it there.
2. Choose **Use recommended models**. Missing files download from Hugging Face. Setup checks the model files and warms up the engine.
3. Allow the microphone. Open Accessibility settings from Whisprout. Switch it on if listed, or drag the floating icon into the list. If drag is unavailable, click **+** and select the installed app.
4. Once ready, hold **Right ⌘** to speak. **Esc** cancels. **Control–Option–C** copies your last dictation. If TypeWhisper uses the same shortcut, quit it or choose another key in Preferences.

Window context is optional. You can skip Screen Recording and still use cleanup. If macOS requests **Quit & Reopen**, accept it. Whisprout remembers your setup and checks permissions on relaunch. If an old permission entry stops working after an upgrade, remove only the old Whisprout entry and drag the installed copy back in.

<br clear="right">

## Local models

The recommendation uses total unified memory. It does not benchmark your Mac. You can select either model manually. Q4, Q6 and Q8 denote 4-, 6- and 8-bit quantization.

| Unified memory | Qwen3-ASR | Qwen3.5 vision and cleanup |
| --- | --- | --- |
| Below 16 GB | 0.6B Q6 | 0.8B Q4 |
| 16 to <24 GB | 1.7B Q6 | 2B Q4 |
| 24 to <32 GB | 1.7B Q6 | 4B Q4 |
| 32 to <48 GB | 1.7B Q8 | 4B Q4 |
| 48 GB and up | 1.7B Q8 | 9B Q4 |

- **Smart cleanup** defaults on for new users. Turning it off unloads the editor and disables screenshots. Quick dictation only loads the speech model. Setup prepares both selected models for offline use.
- **Language** defaults to automatic, useful for mixed-language speech. Set a fixed language in Preferences if short phrases are misidentified. The interface follows macOS in English or Simplified Chinese.
- **Vocabulary** uses up to 32 unique terms, one per line, plus the active app name unless disabled. Hints work in both modes. They can bias recognition and do not guarantee spelling.
- **Window context** uses a single active-window image per dictation for spelling hints when enabled and authorized. Private information can appear in that window. Turn it off for sensitive work.

## Storage and limitations

Model setup can reuse matching local Hugging Face or TypeWhisper caches. It verifies pinned file sizes and digests and fetches missing files. An interrupted setup can resume after reopening. The app includes its own Python runtime and MLX dependencies. Allow space for the model size shown in setup and about 1 GB extra for the runtime.

Inference runs locally over private pipes. There is no account or cloud transcription service. Whisprout keeps the last transcript in memory until cleared or quit. It does not write audio or screenshots to a file. Preferences and dictionary persist locally. Model and runtime files live under `~/Library/Application Support/Whisprout`. Insertion may briefly use the system clipboard, so clipboard managers can retain text. Check the result before sending it.

Dictation is capped at two minutes. Web editors vary in their support for Accessibility. Use **Test insertion** in Preferences with a blank field, or **Copy last** to recover text. Screenshots and cleanup can make mistakes. First-run Gatekeeper behavior, permission lists and restart prompts vary by macOS version. The beta has been tested locally on an M1 Pro with 16 GB. Other configurations need feedback.

## Build from source

Install Apple Command Line Tools and [uv](https://docs.astral.sh/uv/). Use an Apple Silicon Mac. The build fetches CPython 3.12.12 and the packages in `requirements.txt`. No model weights or developer certificate are required to build.

```sh
git clone https://github.com/notalexbut/Whisprout.git
cd Whisprout
bash test.sh
bash build.sh dist
bash dmg.sh dist
```

Choose an empty destination when rebuilding. The result is `dist/Whisprout.dmg`. Run `shasum -a 256 -c SHA256SUMS` beside the downloaded DMG and checksum file. GitHub Actions packages a DMG on manual runs and publishes a prerelease for version tags.

`bash test.sh` checks recommendations, supported models, permission ordering, drag payloads, saved setup state, vocabulary, language encoding and insertion matching. For a local inference smoke test, install the 16 GB model pair, ensure Samantha and Tingting voices are available, then run

```sh
"$HOME/Library/Application Support/Whisprout/Runtime-1/python/bin/python3.12" -I -B Tests/engine_check.py
```

[MIT](LICENSE) for Whisprout. [Third-party notices](THIRD_PARTY.md) cover the bundled runtime and model sources.
