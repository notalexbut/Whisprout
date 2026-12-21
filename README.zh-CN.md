# Whisprout · 声芽

在任意输入框按住 **右 Command** 说话，松开输入。Qwen3-ASR 在本机识别语音，Qwen3.5 可选做清理和窗口术语识别。

[下载 v0.2.0 预发布版](https://github.com/notalexbut/Whisprout/releases/tag/v0.2.0) · [English](README.md)

**仅支持 Apple 芯片和 macOS 15 以上。** 此版只使用 ad hoc 签名，没有 Developer ID 签名和 Apple 公证。首次打开可能受阻，升级可能需要重新授权。请先核对 SHA256SUMS，确认信任来源后参考 [Apple 的说明](https://support.apple.com/zh-cn/102445)。无需关闭系统安全保护。

## 首次使用

<img align="right" src="Docs/zh-guide.png" width="234" alt="将浮窗中的 Whisprout 图标拖入权限列表">

1. 从菜单栏退出旧版。打开 DMG，把 App 拖到「应用程序」，再从那里启动。
2. 点「使用推荐配置」。首次安装需要联网下载缺少的模型，已有的本地模型会先校验。
3. 允许麦克风，再点「打开辅助功能设置」。如果列表里已有 Whisprout，打开开关即可。没有就把浮窗里的图标拖入列表。系统不接受拖放时，可用「＋」添加。
4. 准备完成后按住 **右 ⌘** 听写。按 **Esc** 取消，按 **⌃⌥C** 复制上一次听写。若与 TypeWhisper 冲突，退出它或在偏好设置中换键。

屏幕录制可以跳过。若系统要求「退出并重新打开」，请接受，重新启动后会检查权限并恢复准备进度。旧授权失效时，移除旧的 Whisprout 条目，再拖入当前版本。

<br clear="right">

## 模型与听写

按统一内存总量自动推荐，也能自行选择。Q4、Q6、Q8 分别代表 4、6、8 位量化。

| 统一内存 | Qwen3-ASR 语音识别 | Qwen3.5 看图与清理 |
| --- | --- | --- |
| 低于 16 GB | 0.6B Q6 | 0.8B Q4 |
| 16 至不足 24 GB | 1.7B Q6 | 2B Q4 |
| 24 至不足 32 GB | 1.7B Q6 | 4B Q4 |
| 32 至不足 48 GB | 1.7B Q8 | 4B Q4 |
| 48 GB 及以上 | 1.7B Q8 | 9B Q4 |

- 新用户默认开启智能清理。关闭即切到快速听写，释放清理模型，停用截图。安装时会准备两个模型以便离线切换。
- 默认自动识别语言，适合中英混说。短句经常识别错语言时，可在偏好设置里指定。界面跟随系统显示英文或简体中文。
- 个人词典每行一个词，每词最多 64 字，使用前 32 个有效词。默认也会参考前台应用名称，可关闭。两种模式均支持这些拼写提示。
- 开启截图上下文并授权后，智能听写每次最多截取前台窗口一次。画面可能包含敏感信息，可随时关闭。请在发送前检查文字。

## 隐私与限制

安装时会检查匹配的 Hugging Face 和 TypeWhisper 本地缓存，按固定版本下载缺少的文件。模型和内置 Python 运行环境位于 `~/Library/Application Support/Whisprout`。除界面显示的模型大小外，请为运行环境多留约 1 GB。

推理通过本地进程完成。App 不将语音或截图保存到文件，最近一次文字在清除或退出时丢弃。个人词典和偏好设置保存在本机。自动输入可能短暂借用系统剪贴板，剪贴板管理工具可能留存文字。

单次听写最长两分钟。部分网页编辑器无法确认写入，可在偏好设置里用空白输入框测试。系统的授权界面、首次启动限制和重启要求会因版本而异。本地测试机为 M1 Pro、16 GB，其他档位欢迎反馈。

## 从源码构建

在 Apple 芯片的 Mac 上安装 Apple Command Line Tools 和 [uv](https://docs.astral.sh/uv/)，使用空的输出目录。

```sh
git clone https://github.com/notalexbut/Whisprout.git
cd Whisprout
bash test.sh
bash build.sh dist
bash dmg.sh dist
```

构建会下载 Python 3.12.12 和依赖，无须下载模型或准备开发者证书。产物位于 `dist/Whisprout.dmg`。已下载的安装包可与 SHA256SUMS 放在同一目录，执行 `shasum -a 256 -c SHA256SUMS` 校验。

项目采用 [MIT 许可](LICENSE)。运行环境和模型见[第三方说明](THIRD_PARTY.md)。
