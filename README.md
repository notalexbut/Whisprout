# Whisprout · Free offline voice typing for Mac

**Hold Right ⌘ to talk, or tap once to start and again to finish.** Reply to a message, write a note or dictate a prompt without leaving the text field. Whisprout turns speech into text on your Mac, even with Wi-Fi off after setup. Dictate in **30 languages** and mix Chinese and English in one sentence.

**[Download Whisprout for Mac ↓](https://github.com/notalexbut/Whisprout/releases/download/v0.4.1/Whisprout.dmg)** &nbsp; · &nbsp; [v0.4.1 beta](https://github.com/notalexbut/Whisprout/releases/tag/v0.4.1) &nbsp; · &nbsp; [简体中文](README.zh-CN.md) &nbsp; · &nbsp; [Build from source](#build-from-source)

Apple silicon (M1 or later) · macOS 15+ · ~222 MB DMG · [MIT license](LICENSE)

<img align="right" src="Docs/en-ready.png" width="282" alt="Whisprout home with a recording shortcut, Smart Rewrite, personal dictionary and dictation history">

## Free, even for daily dictation

**No signup, subscription, cloud API, API key or access token.** Your Mac’s built-in microphone works. The app includes its own runtime. You don’t need Terminal, Python or a separate model manager.

Whisprout recommends models for your Mac and downloads them during setup. After that, speech recognition and optional Smart Rewrite run offline. There’s no per-minute charge.

## What gets typed

| | Local dictation example |
| --- | --- |
| Original transcript | I think. Ah, I think we should ship the beta on Friday. |
| Smart Rewrite | I think we should ship the beta on Friday. |

Example of removing a false start. Results vary by recording and model. [See a Chinese example](README.zh-CN.md#听写效果).

<br clear="right">

## Get started

> **Beta notice** · This build is ad hoc signed, without Apple Developer ID or notarization. macOS may block it. Check the [SHA-256 checksum](https://github.com/notalexbut/Whisprout/releases/download/v0.4.1/SHA256SUMS) and follow [Apple’s guidance](https://support.apple.com/en-us/102445) only if you trust the source. Keep Gatekeeper enabled.

<img align="right" src="Docs/en-guide.png" width="210" alt="Floating guide with a Whisprout icon you can drag into the macOS Accessibility list">

1. **Install.** Open the [DMG](https://github.com/notalexbut/Whisprout/releases/download/v0.4.1/Whisprout.dmg), drag Whisprout to **Applications**, then open it there. Quit any older copy first.
2. Click **Use recommended models**. On a 16 GB Mac, the two models total about 3.8 GB. Setup downloads missing files from Hugging Face. You can grant access while it runs.
3. **Allow Microphone and Accessibility.** Turn on Whisprout in the list or drag the floating icon into it. Only Smart Rewrite needs Screen Recording. It starts off.

When the home screen appears, click a text field in Notes, hold **Right ⌘**, say a sentence and release. Keep the cursor there until the text appears.

<br clear="right">

| Want to… | How |
| --- | --- |
| Cancel a dictation | Press **Esc** |
| Recover text if insertion failed | Press **⌃⌥C** to copy, then **⌘V** to paste |
| Change the shortcut | Click the shortcut on the home screen, then press a key or combination |
| Check an unfamiliar editor | Settings → General → Test insertion, then click an empty field |

## One shortcut, two ways to record

<img align="right" src="Docs/en-settings.png" width="245" alt="Recording mode, language detection and local model selection in Settings">

**Auto** supports both gestures on the same key. Hold **Right ⌘** while you speak and release to type. For a longer thought, tap once, speak hands-free and tap again to finish. If you prefer just one gesture, use the gear → **Recording** → **Hold** or **Toggle**.

To change the shortcut, click it on the home screen and press a single key such as Right ⌥ or F6, or a combination such as **⌃⌥K**. Esc cancels. A plain letter can take over typing that character while the app runs, so Whisprout asks before assigning it.

**Dictation history** lets you expand, copy or delete any of the last 20 results. Quitting clears the list.

<br clear="right">

## Smart Rewrite and spelling hints

- **Quick dictation** is the default. It runs Qwen3-ASR alone and needs no Screen Recording permission.
- **Smart Rewrite** uses a small Qwen3.5 language model on your Mac to remove filler words and add punctuation. It takes one screenshot of the active window per dictation to check the spelling of terms you say. This requires Screen Recording access. If the window is unavailable, Whisprout keeps the original transcript. Review names, numbers and corrections before sending. Turn the switch off to stop screenshots and unload the model.

- **Personal dictionary** works in either mode. Add up to 32 terms such as product names, one per line, up to 64 characters each. The active app’s name is also a spelling hint unless you turn that off. Neither feature needs a screenshot.
- **Multilingual voice typing** defaults to automatic language detection. Try it for Chinese and English in the same sentence. If short phrases are misidentified, choose one of 30 language options in Settings. The interface follows macOS in English or Simplified Chinese.

## Languages and mixed dictation

Leave **Language** on **Auto-detect** for mixed input. In our local synthetic speech test, Whisprout preserved “请把这个项目推到 GitHub，然后发一个 download link 给我。” If Smart Rewrite drops all Chinese or all Latin letters from a mixed transcript, the app keeps the original. Always check important wording.

<details>
<summary><strong>See all 30 languages</strong></summary>

Chinese (Mandarin), English, Cantonese, Arabic, German, French, Spanish, Portuguese, Indonesian, Italian, Korean, Russian, Thai, Vietnamese, Japanese, Turkish, Hindi, Malay, Dutch, Swedish, Danish, Finnish, Polish, Czech, Filipino, Persian, Greek, Romanian, Hungarian and Macedonian.

The [Qwen3-ASR model card](https://huggingface.co/Qwen/Qwen3-ASR-1.7B) lists the same 30 languages for 0.6B and 1.7B and reports support for 22 Chinese dialects and accents. These are model capabilities. Whisprout has 30 manual choices and does not expose separate switches for individual dialects.

</details>

## Common questions

<details>
<summary><strong>How much space do I need? Which models run on my Mac?</strong></summary>

Whisprout uses total unified memory to recommend a pair. You can pick models manually. Setup prepares both for offline switching, even if you plan to start in Quick mode. Allow about 1 GB extra for the bundled runtime in addition to the app and models.

| Unified memory | Qwen3-ASR | Qwen3.5 Smart Rewrite | Model files |
| --- | --- | --- | --- |
| Below 16 GB | 0.6B Q6 | 0.8B Q4 | 1.5 GB |
| 16 to under 24 GB | 1.7B Q6 | 2B Q4 | 3.8 GB |
| 24 to under 32 GB | 1.7B Q6 | 4B Q4 | 5.1 GB |
| 32 to under 48 GB | 1.7B Q8 | 4B Q4 | 5.5 GB |
| 48 GB and up | 1.7B Q8 | 9B Q4 | 8.4 GB |

Q4, Q6 and Q8 mean 4-, 6- and 8-bit quantization. File sizes are rounded, based on the [model catalog](Source/models.json). The app can reuse verified copies in supported Hugging Face and TypeWhisper caches. Local testing used an M1 Pro with 16 GB.

</details>

<details>
<summary><strong>What stays on my Mac?</strong></summary>

Whisprout processes audio, window images and transcripts locally through private pipes. It does not write audio or screenshots to files. Up to 20 dictations stay in memory. You can delete individual entries. Quitting clears all history. Preferences and vocabulary persist locally. Model and runtime files live under `~/Library/Application Support/Whisprout`.

Insertion may briefly use the system clipboard. Clipboard managers can retain text, and the app you dictate into handles the inserted text according to its own settings.

</details>

<details>
<summary><strong>What if permissions or the shortcut don’t work?</strong></summary>

Use **+** to select the installed app if the list won’t accept a drop. If macOS asks to **Quit & Reopen**, accept it. Setup resumes on relaunch. After an update, you may need to remove the old Whisprout permission entry and add the installed copy again.

Quit TypeWhisper if it uses the same key, or change the shortcut. Dictation is limited to two minutes per recording. Some web editors don’t confirm insertion. Use **Copy** to recover the last result.

</details>

<details>
<summary><strong>How can I verify the download?</strong></summary>

Download [SHA256SUMS](https://github.com/notalexbut/Whisprout/releases/download/v0.4.1/SHA256SUMS) into the same folder as the DMG. In that folder, run `shasum -a 256 -c SHA256SUMS`. Expect `Whisprout.dmg: OK`. This checks file integrity. The beta has no Apple notarization.

</details>

## Build from source

The [Mac download](https://github.com/notalexbut/Whisprout/releases/download/v0.4.1/Whisprout.dmg) is ready to install. To build the native SwiftUI app yourself, install Apple Command Line Tools and [uv](https://docs.astral.sh/uv/) on Apple silicon.

```sh
git clone https://github.com/notalexbut/Whisprout.git
cd Whisprout
bash test.sh
bash build.sh dist
bash dmg.sh dist
```

Use an empty output directory. The build downloads CPython 3.12.12 and the [pinned MLX dependencies](requirements.txt), then creates `dist/Whisprout.dmg`. It needs no model weights or developer certificate. GitHub Actions builds a DMG on manual runs and publishes a prerelease for version tags.

The test suite checks model recommendations, shortcut gestures, permissions routing, drag payloads, setup state, vocabulary, language encoding and insertion matching. With the 16 GB model pair and the Samantha and Tingting system voices installed, run this local inference smoke test.

```sh
"$HOME/Library/Application Support/Whisprout/Runtime-1/python/bin/python3.12" -I -B Tests/engine_check.py
```

[Agent reference](llms.txt) · [Report an issue](https://github.com/notalexbut/Whisprout/issues) · [MIT license](LICENSE) · [Third-party notices](THIRD_PARTY.md)
