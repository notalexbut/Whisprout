# Whisprout 声芽 · 免费的 Mac 离线语音输入工具

**按住右 ⌘ 说话，松开就输入。** 回消息、写笔记、给 AI 助手口述提示词，文字直接填进当前输入框。首次下载好模型，断网也能听写。支持 **30 种语言**，中英文可以混在一句话里说。

**[下载 Mac 安装包 ↓](https://github.com/notalexbut/Whisprout/releases/download/v0.3.0/Whisprout.dmg)** &nbsp; · &nbsp; [v0.3.0 预发布版](https://github.com/notalexbut/Whisprout/releases/tag/v0.3.0) &nbsp; · &nbsp; [English](README.md) &nbsp; · &nbsp; [从源码构建](#从源码构建)

Apple 芯片（M1 或更新）· macOS 15 及以上 · 约 222 MB DMG · [MIT 开源许可](LICENSE)

<img align="right" src="Docs/zh-ready.png" width="282" alt="声芽的听写界面，显示快捷键和可复制的上一次听写内容">

## 准备好 Mac 就行

**免费，无需注册、订阅、云端 API、密钥或 Token。** 不按分钟收费。用 Mac 自带的麦克风就能说，不用打开终端、安装 Python 或另外配置模型服务。

第一次打开，声芽会根据这台 Mac 的内存推荐模型，点一下就能下载。语音识别和可选的文字清理都在本机完成。

## 听写效果

| | 本地听写示例 |
| --- | --- |
| 原始转录 | 嗯，明天下午三点，帮我把这个项目的测试结果发给小李。 |
| 智能清理 | 明天下午三点，帮我把这个项目的测试结果发给小李。 |

以上是用合成语音在本机实测的结果，未开启截图。[查看英文示例](README.md#what-gets-typed)

<br clear="right">

## 第一次使用

> **测试版提醒** · 当前仅使用 ad hoc 签名，尚无 Apple Developer ID 签名和公证，macOS 可能拦截首次启动。请先[核对校验值](https://github.com/notalexbut/Whisprout/releases/download/v0.3.0/SHA256SUMS)，确认信任来源后参考 [Apple 的说明](https://support.apple.com/zh-cn/102445)。请保持系统安全保护开启。

<img align="right" src="Docs/zh-guide.png" width="210" alt="辅助功能引导浮窗，可把声芽图标直接拖进系统权限列表">

1. **安装。** 打开 [DMG](https://github.com/notalexbut/Whisprout/releases/download/v0.3.0/Whisprout.dmg)，把 Whisprout 拖到「应用程序」，再从那里启动。如果已有旧版，先从菜单栏退出。
2. **点「使用推荐配置」。** 16 GB 的 Mac 默认需要约 3.8 GB 的模型文件。首次安装会从 Hugging Face 下载缺少的文件，下载期间就能授权。
3. **允许麦克风和辅助功能。** 列表里已有 Whisprout 就打开开关，没有就把浮窗图标拖进去。屏幕录制可以跳过，不影响智能清理。

看到「可以开始听写了」后，点进备忘录，按住键盘右侧的 **⌘** 说一句话。松开后让光标留在原处，等文字出现。

<br clear="right">

| 想做什么 | 怎么做 |
| --- | --- |
| 取消本次听写 | 按 **Esc** |
| 文字没填进输入框 | 按 **⌃⌥C** 复制上一次听写，再按 **⌘V** 粘贴 |
| 换一个听写键 | 设置 → 录音快捷键，点当前按键，再按新键或组合键 |
| 测试某个应用能否自动输入 | 设置 → 通用 → 测试输入，再点另一个应用的空白输入框 |

## 一个快捷键，两种录音方式

<img align="right" src="Docs/zh-settings.png" width="245" alt="统一设置页，可录入按键、选择录音方式和听写语言">

打开「设置」，点击当前快捷键，直接按下想用的单键或组合键，例如右 ⌥、F6 或 **⌃⌥K**。按 Esc 取消。普通字母键可能影响其他应用打字，保存前会请你确认。部分按键可能被系统或其他应用占用。

- **按住说话（Hold，默认）** 按下开始录音，松开结束并输入。
- **按一下切换（Toggle）** 第一次轻按后开始录音，讲完再按一次结束。录的是两次按键之间的声音，无需快速双击。

默认快捷键是 **右 ⌘**。按键和录音方式可以独立选择。语言、词典、智能清理和模型都在同一个设置页。向下滚动到「本地模型」即可手动选择。

<br clear="right">

## 按自己的说话习惯选择

- **快速听写**只运行 Qwen3-ASR。关掉「智能清理」会释放清理模型占用的内存，同时停止截图。
- **智能清理**默认开启，在本机用 Qwen3.5 去掉口头禅和重复短语。模型偶尔会误解改口，或把中英混说翻译成单一语言。发送前请核对日期、人名和改口的内容。想尽量保留原话时，建议用快速听写。
- **截图上下文**可选。开启并允许屏幕录制后，每次智能听写最多截取一张前台窗口画面，帮助辨认名字和代码里的术语。处理敏感内容时可以关闭。
- **个人词典**在两种模式下都能用。把常说的人名或产品名写进去，每行一个，最多 32 个有效词，每词最长 64 字。默认也会参考前台应用名，可单独关闭。这两种拼写提示都不需要截图。
- **多语言语音输入**默认自动检测，适合中英混说。短句经常识别错语言时，可在设置里手动指定，提供 30 个语言选项。界面跟随 macOS 显示简体中文或英文。

## 支持哪些语言？

中英混说时，语言选「自动检测」即可。本地合成语音实测保留了这句话：“请把这个项目推到 GitHub，然后发一个 download link 给我。” 如果清理后中文或拉丁字母全部消失，声芽会保留原始转录。重要内容仍建议核对。

<details>
<summary><strong>查看全部 30 种语言</strong></summary>

中文（普通话）、英语、粤语、阿拉伯语、德语、法语、西班牙语、葡萄牙语、印度尼西亚语、意大利语、韩语、俄语、泰语、越南语、日语、土耳其语、印地语、马来语、荷兰语、瑞典语、丹麦语、芬兰语、波兰语、捷克语、菲律宾语、波斯语、希腊语、罗马尼亚语、匈牙利语和马其顿语。

[Qwen3-ASR 官方模型说明](https://huggingface.co/Qwen/Qwen3-ASR-1.7B)列出 0.6B 和 1.7B 都支持这 30 种语言，并覆盖 22 种中文方言或口音。这是模型的覆盖范围。声芽提供 30 个手动语言选项，方言无需单独设置。

</details>

## 常见问题

<details>
<summary><strong>我的 Mac 会用哪个模型？需要多少空间？</strong></summary>

声芽按统一内存总量推荐模型，也可以手动选择。安装时会准备两个模型，方便离线切换。除应用和模型外，请为内置运行环境多留约 1 GB 空间。

| 统一内存 | Qwen3-ASR 语音识别 | Qwen3.5 看图与清理 | 模型文件合计 |
| --- | --- | --- | --- |
| 低于 16 GB | 0.6B Q6 | 0.8B Q4 | 1.5 GB |
| 16 至不足 24 GB | 1.7B Q6 | 2B Q4 | 3.8 GB |
| 24 至不足 32 GB | 1.7B Q6 | 4B Q4 | 5.1 GB |
| 32 至不足 48 GB | 1.7B Q8 | 4B Q4 | 5.5 GB |
| 48 GB 及以上 | 1.7B Q8 | 9B Q4 | 8.4 GB |

Q4、Q6、Q8 分别代表 4、6、8 位量化。大小按[模型清单](Source/models.json)估算。安装时可以复用校验通过的 Hugging Face 和 TypeWhisper 本地缓存。本地测试机为 M1 Pro、16 GB。

</details>

<details>
<summary><strong>语音、截图和文字会保存在哪里？</strong></summary>

语音识别、窗口术语识别和文字清理都由本机进程完成。声芽不会把音频和截图写入文件。最近一次听写只留在内存里，下一次结果会覆盖它，清除或退出后丢弃。个人词典和设置会保存在本机。模型和运行环境位于 `~/Library/Application Support/Whisprout`。

自动输入可能短暂使用系统剪贴板，剪贴板管理器可能留存文字。插入后的文字由目标应用按其自身设置处理。

</details>

<details>
<summary><strong>授权后没反应，或者按快捷键没用怎么办？</strong></summary>

系统列表不接受拖动时，用「＋」选择已安装的 App。如果系统要求「退出并重新打开」，请接受，重新打开后会恢复准备进度。升级后旧授权失效时，可以移除旧的 Whisprout 权限条目，再拖入已安装的新版。

若 TypeWhisper 占用了同一个键，请退出它或换键。单次录音最长两分钟。部分网页编辑器无法确认写入，可用「复制」取回上一次听写。

</details>

<details>
<summary><strong>如何校验安装包？</strong></summary>

将 [SHA256SUMS](https://github.com/notalexbut/Whisprout/releases/download/v0.3.0/SHA256SUMS) 和 DMG 放到同一目录，在该目录执行 `shasum -a 256 -c SHA256SUMS`。显示 `Whisprout.dmg: OK` 表示文件校验通过。此版本尚未经 Apple 公证。

</details>

## 从源码构建

普通用户直接[下载安装包](https://github.com/notalexbut/Whisprout/releases/download/v0.3.0/Whisprout.dmg)即可。自行构建 SwiftUI 应用时，请在 Apple 芯片的 Mac 上安装 Apple Command Line Tools 和 [uv](https://docs.astral.sh/uv/)。

```sh
git clone https://github.com/notalexbut/Whisprout.git
cd Whisprout
bash test.sh
bash build.sh dist
bash dmg.sh dist
```

请使用空的输出目录。构建会下载 CPython 3.12.12 和[固定版本的依赖](requirements.txt)，无须下载模型或准备开发者证书。产物位于 `dist/Whisprout.dmg`。

[给 AI 助手的产品说明](llms.txt) · [反馈问题](https://github.com/notalexbut/Whisprout/issues) · [MIT 许可](LICENSE) · [第三方说明](THIRD_PARTY.md)
