# 来源、贡献和授权边界

**简体中文** | [English](NOTICE.en.md) · [返回项目首页](README.md)

SidecarCaptions 是独立社区项目，与 Rockstar Games、Take-Two、Veyra、DualCaption 和 LarpCity 没有官方从属关系。以下列出直接使用的组件及项目中的具体用途。

## 随仓库分发

| 来源 | 使用方式与许可 |
| --- | --- |
| [ttk19-ctrl/DualCaption 1.9.1](https://github.com/ttk19-ctrl/DualCaption/tree/032f9768bf7f84b93e473949938644caa2da6b38) | Copyright (c) 2026 DualCaption contributors. [MIT 许可全文](dual/LICENSE)。基于该提交。CaptionReader.cs 增加低分辨率小字笔画边缘处理，story_reader.py 增加中英双向校验。两处改动同样采用 MIT 许可。catalog.py、dialogue.py、engine.py、game_text.py、loopback.py、windows_game.py 沿用上游。用于窗口识别、文字识别、自检、索引及双语匹配。未复制完整上游应用。 |
| SidecarCaptions contributors | [GPL-3.0-only](LICENSE)。新增副屏窗口、上下布局及绘制、音频设备检测、事件分区、歌词动画、对白缓冲与上下文预览、配置入口、索引调用和测试。项目图标与演示图由本项目生成，演示文字为示例。使用 OpenAI Codex 辅助开发和测试。 |

## 本地调用，不随仓库分发

- [liusihang/Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus/tree/297171f6d3b917ef0fc73f7d691077d94423e12d)，本机测试构建 2.2.5.9。感谢 Veyra、GameSub 作者和社区翻译贡献者。listen.py 调用 gamesub.veyra_worker、resources、音频协议及本地字幕库，使用上游的音频指纹、路人对话补全、警情、电台和音乐识别。未复制上游程序包、音频指纹、歌词或社区译文。[上游许可说明](https://github.com/liusihang/Veyra-LocalizationPlus/blob/297171f6d3b917ef0fc73f7d691077d94423e12d/LICENSE-TRANSLATIONS.md) 区分 GPL-3.0-only 软件和 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 社区原创译文。第三方原文权利另计。
- GameSub 环境提供 [Python](https://www.python.org/psf/license/)（PSF）、[NumPy](https://numpy.org/doc/stable/license.html)（BSD）、[PyAudioWPatch](https://github.com/s0d3s/PyAudioWPatch)（MIT）和 [PortAudio](https://www.portaudio.com/license.html)（MIT 风格），用于运行、处理声音和 WASAPI 回环采集。索引使用 Python sqlite3 和 [SQLite](https://sqlite.org/copyright.html)。
- [PowerShell 7](https://github.com/PowerShell/PowerShell)（MIT）、[Windows Forms](https://github.com/dotnet/winforms)、System.Drawing、Windows Core Audio、Windows OCR 以及 .NET Framework 编译器由用户安装或由 Windows 提供，适用各自许可。
- [LarpCity](https://git.larpcity.xyz/larpcity/larp/releases) 和 [Delusion](https://github.com/DelusionalWizard/Delusion) 仅为可配置的窗口目标。未分发其代码、可执行文件、缓存或游戏文件。

Apple Music 仅作为滚动歌词交互参考，没有使用其接口、界面素材或歌曲。GTA VI 及相关商标、游戏对白、音乐和其他素材属于各自权利人。项目许可不授予这些内容的再分发权。
