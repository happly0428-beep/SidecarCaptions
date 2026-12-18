# SidecarCaptions

**简体中文** | [English](README.en.md)

> [!IMPORTANT]
> **仅支持副屏使用。** 需要两块屏幕，Windows 显示模式请选择「扩展」。主屏玩游戏，副屏看字幕。字幕不会叠加到游戏画面上。
>
> **整个项目都是我向 AI 一点点许愿做出来的。** 我负责提愿望、边玩边试，OpenAI Codex 负责把这些想法做出来。自己用着挺顺手，就放上来分享给大家。
>
> **更新随缘，不提供技术支持。** 我没能力帮大家逐个排查安装、兼容性或运行问题，Issue 也不保证回复或修复。遇到问题可以参考下面的说明，或者像我一样向 AI 许个愿。

SidecarCaptions 是一款 Windows 副屏双语字幕工具，面向使用简体中文游玩 GTA VI 的玩家。副屏可以显示中英文对白、滚动歌词、电台节目和警情。

![副屏上方是歌词，下方是街头对白，使用虚构的演示文本](docs/preview.png)

本项目是非官方的显示与整合工具。音频识别来自 [Veyra-LocalizationPlus 的 GameSub](https://github.com/liusihang/Veyra-LocalizationPlus)，剧情文字识别和索引来自 [DualCaption](https://github.com/ttk19-ctrl/DualCaption)。请先阅读 [来源、许可证和改动说明](NOTICE.md)。

## 准备

- Windows x64，建议使用 Windows 11。安装 [PowerShell 7](https://github.com/PowerShell/PowerShell/releases)，确保能运行 pwsh.exe，或者将官方便携版解压到项目的 runtime 文件夹。
- 自行安装可信来源的 Veyra，准备好 GameSub 的简中资源。测试版本为 2.2.5.9 Windows NVIDIA 版。依赖内部接口，其他版本未验证。
- 剧情双语字幕可选。需要简体中文 Windows OCR、.NET Framework 4.x、Windows 元数据、GameSub 自带的 x64 Python 3.12、兼容的本地游戏文本，以及运行游戏的 larp.exe。使用支持的自有本地资源。

## 第一次使用

1. 下载并解压本项目到可写的本地文件夹，双击 **Setup.cmd**。从 Veyra 安装目录选择 GameSub 路径，里面应该有 resources.json、runtime 和 app。安装脚本会执行此目录的 Python，请检查来源。
2. 只需要音频字幕时，在游戏目录提示处直接按回车。也可以填写含 pack 的游戏根目录，再填写 larp.exe 完整路径。多个版本用英文分号隔开。首次会在本地编译 OCR 辅助程序并生成中英索引。若资源版本校验失败，可重新运行并跳过剧情功能。
3. 双击 **Start.cmd**，等待底栏出现音频状态。主屏启用游戏自带的简体中文字幕，并让游戏保持在前台。更换安装路径后重新运行 Setup.cmd。

| 副屏窗口获得焦点时 | 操作 |
| --- | --- |
| F11 或双击 | 切换全屏 |
| L | 双语、中文、原文 |
| + / − / 0 | 调整、重置字号 |
| R / H | 重连播放设备、显示或隐藏状态栏 |
| Esc | 退出全屏，再按关闭程序 |

## 识别与隐私

- 音频使用 Windows 默认播放设备的回环音频，可能包含其他程序声音。关闭无关播放源有助于匹配。程序不主动保存录音，也不使用麦克风。
- 剧情模式仅在所选游戏进程处于前台时读取字幕区域。文字匹配依靠本地资源。短句、遮挡和不同游戏版本可能导致缺字。无法确定下一句剧情时，只保留已识别的上文。
- 路人对白使用 GameSub 的 completion 模式。同一录音内的相邻台词可以提前淡显。跨录音推断的内容标为「对白推测」，可能有误。显示空间不足时优先保留当前句。
- 播放声音却没有字幕时，检查资源是否已装好、游戏是否使用默认输出设备，按 R 重连。没有声音匹配不等于程序停止。
- 本地路径在 config.local.json，字号在 zoom.txt，OCR 组件和游戏文本索引在 dual/local。它们不属于发布内容。反馈问题时请勿上传这些文件、存档、录音或游戏资源。

## 开发与验证

在 Windows PowerShell 7 中运行 `pwsh -NoProfile -STA -File tests/view.ps1` 验证对白防闪和歌词定位。用 Python 3.12 运行 `python tests/test_routes.py` 验证分区与台词衔接。两组测试均使用模拟数据。配置完成后可运行 `pwsh -NoProfile -STA -File screen.ps1 -Test` 检查本机音频链路，测试期间会短暂读取默认播放设备。

## 许可

本项目原创代码和文档采用 [GPL-3.0-only](LICENSE)。dual 目录沿用 [MIT](dual/LICENSE)。不附带游戏、字幕资源包、游戏启动器或第三方运行库。请在修改与再发布时保留相关许可和署名。

## 免责声明

这是我出于个人兴趣制作并免费分享的非官方工具。我不是专业开发者，只是把自己用得上的工具分享给其他玩家。项目不提供游戏本体、受版权保护的游戏资源或破解程序。

本项目与 Rockstar Games、Take-Two Interactive 及其他相关权利人没有官方关联，也未获得其认可或赞助。请使用合法取得的游戏及相关资源，并遵守适用法律和相关使用条款。

本项目按现状提供，不保证兼容性、稳定性或持续维护。
