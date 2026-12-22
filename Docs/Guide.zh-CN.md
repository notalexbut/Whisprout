# 声芽使用指南

[返回声芽首页](../README.zh-CN.md)

## 首次打开

打开[安装包](https://github.com/notalexbut/Whisprout/releases/latest/download/Whisprout.dmg)，双击「安装声芽」，再点「安装并打开」。声芽会从「应用程序」自动启动。若已安装同一版，会直接打开已有窗口。

更新时，双击新安装包里的图标，选择「更新并打开」。退出旧版会清空听写历史，请先复制需要保留的内容。模型和设置会保留。

启动后，声芽会尝试弹出对应的安装磁盘。若磁盘仍在使用，可稍后在访达中手动弹出。下载的文件不会被删除。若 macOS 阻止首次打开，请参考 [Apple 的说明](https://support.apple.com/zh-cn/102445)。

点「开始设置」下载缺少的模型。麦克风用于录音，辅助功能用于监听快捷键和输入文字。部分 macOS 版本会将辅助功能授权列在「隐私与安全性」下的「设备控制与数据访问」（Device Control and Data Access）中。如果列表里没有声芽，把引导浮窗里的图标拖进去即可。只有智能改写需要屏幕录制权限。

首页显示已加载模型的估算内存。关闭智能改写会卸载第二个模型。活动监视器还会计入运行环境和缓存等开销，数值可能更高。

## 一个快捷键，两种录音方式

<img align="right" src="zh-settings.png" width="245" alt="设置页提供录音方式、语言检测和本地模型选择">

默认的「自动」模式同时支持两种手势。按住 **右 ⌘** 说话，松开就输入。想腾出双手时，轻按一次开始，说完再按一次结束。只想用其中一种时，点右上角齿轮，在「录音方式」里选「按住说话」或「按一下切换」。

在首页点击当前快捷键，就能录入右 ⌥、F6 等单键，或 **⌃⌥K** 等组合键。按 Esc 取消。若选择单个字母，声芽会先请你确认，因为这会影响正常打字。

在首页或菜单栏中选择**输入设备**。默认跟随系统，也可以为声芽单独指定麦克风。指定的设备断开后，请重新连接或选择其他设备。

**听写历史**保留最近 20 条结果，可以展开、复制或逐条删除。退出应用后自动清空。

<br clear="right">

## 常见问题

<details>
<summary><strong>我的 Mac 会用哪个模型？需要多少空间？</strong></summary>

声芽按统一内存总量推荐模型，也可以手动选择。安装时会准备两个模型，方便离线切换。请为应用和内置运行环境合计预留约 1 GB，模型文件另计。

| 统一内存 | Qwen3-ASR 语音识别 | Qwen3.5 智能改写 | 模型文件合计 |
| --- | --- | --- | --- |
| 低于 16 GB | 0.6B Q6 | 0.8B Q4 | 1.5 GB |
| 16 至不足 24 GB | 1.7B Q6 | 2B Q4 | 3.8 GB |
| 24 至不足 32 GB | 1.7B Q6 | 4B Q4 | 5.1 GB |
| 32 至不足 48 GB | 1.7B Q8 | 4B Q4 | 5.5 GB |
| 48 GB 及以上 | 1.7B Q8 | 9B Q4 | 8.4 GB |

Q4、Q6、Q8 分别代表 4、6、8 位量化。大小按[模型清单](../Source/models.json)估算。安装时可以复用校验通过的 Hugging Face 和 TypeWhisper 本地缓存。本地测试机为 M1 Pro、16 GB。

</details>

<details>
<summary><strong>语音、截图和文字会保存在哪里？</strong></summary>

语音识别、窗口术语识别和智能改写都由本机进程完成。声芽不会把音频和截图写入文件。最近 20 条听写只保留在内存中，可逐条删除，退出应用后全部清空。个人词典和设置会保存在本机。模型位于 `~/Library/Application Support/Whisprout/Models`。已签名的安装包将运行环境内置在应用中。

自动输入可能短暂使用系统剪贴板，剪贴板管理器可能留存文字。插入后的文字由目标应用按其自身设置处理。

</details>

<details>
<summary><strong>授权后没反应，或者按快捷键没用怎么办？</strong></summary>

更新后，声芽会跳过仍然有效的权限。如果辅助功能或屏幕录制列表中已有声芽，打开开关即可。若已开启，先关掉再打开。仍然无效时，选中声芽，点「−」移除旧条目，再拖入引导浮窗里的图标并开启。如果系统要求「退出并重新打开」，请接受，重新打开后会恢复准备进度。

若 TypeWhisper 占用了同一个键，请退出它或换键。单次录音最长两分钟。部分网页编辑器无法确认写入，按 **⌃⌥C** 复制上一次听写，再按 **⌘V** 粘贴。

</details>

<details>
<summary><strong>如何校验安装包？</strong></summary>

将 [SHA256SUMS](https://github.com/notalexbut/Whisprout/releases/latest/download/SHA256SUMS) 和 DMG 放到同一目录，在该目录执行 `shasum -a 256 -c SHA256SUMS`。显示 `Whisprout.dmg: OK` 表示文件校验通过。

</details>

## 从源码构建

普通用户直接[下载安装包](https://github.com/notalexbut/Whisprout/releases/latest/download/Whisprout.dmg)即可。自行构建 SwiftUI 应用时，请在 Apple 芯片的 Mac 上安装 Apple Command Line Tools 和 [uv](https://docs.astral.sh/uv/)。

```sh
git clone https://github.com/notalexbut/Whisprout.git
cd Whisprout
bash test.sh
bash build.sh dist
bash dmg.sh dist
```

请使用空的输出目录。构建会下载 CPython 3.12.12 和[固定版本的依赖](../requirements.txt)，无须下载模型或准备开发者证书。产物位于 `dist/Whisprout.dmg`。GitHub Actions 生成测试包。公开下载的安装包另行签名和公证。

若要用正式版运行离线识别测试，请先准备 16 GB 机型的推荐模型和系统语音 Samantha、Tingting，然后在仓库根目录运行以下命令。

```sh
/Applications/Whisprout.app/Contents/Resources/Runtime/python/bin/python3.12 -I -B Tests/engine_check.py
```

[反馈问题](https://github.com/notalexbut/Whisprout/issues) · [第三方说明](../THIRD_PARTY.md)
