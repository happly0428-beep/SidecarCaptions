# SidecarCaptions

[简体中文](README.md) | **English**

> [!IMPORTANT]
> **Second monitor required.** Set Windows to **Extend** your displays. Play on the main screen and read captions on the second. Captions do not appear over the game.
>
> **I made this project one AI wish at a time.** I described what I wanted and tried it out while playing. OpenAI Codex wrote the code to bring those ideas to life. I liked using it, so I decided to share it.
>
> **Updates happen when I have time. I can't offer technical support.** I can't troubleshoot individual setups or promise replies or fixes for issues. If you get stuck, try the tips below or make a wish to an AI like I did.

SidecarCaptions is a Windows companion for people who play GTA VI in Simplified Chinese. It displays Chinese and English dialogue, scrolling lyrics, radio shows and police dispatches on a second screen. This English guide covers the existing Chinese setup prompts and interface.

![Sample lyrics above a street conversation on a second monitor, using fictional text](docs/preview.png)

Audio recognition comes from [GameSub in Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus). [DualCaption](https://github.com/ttk19-ctrl/DualCaption) provides story subtitle recognition and indexing. See [credits, licenses and modifications](NOTICE.en.md).

## Requirements

- Windows x64, preferably Windows 11. Install [PowerShell 7](https://github.com/PowerShell/PowerShell/releases) so that `pwsh.exe` is on your PATH, or extract the official portable build into `runtime` in this project.
- A trusted Veyra installation with the Simplified Chinese GameSub resources. I tested the Windows NVIDIA build of Veyra 2.2.5.9. The integration uses internal interfaces that may change in other versions.
- Optional story captions require Windows OCR for Simplified Chinese, .NET Framework 4.x, Windows metadata, the x64 Python 3.12 runtime bundled with GameSub, compatible local game text and the `larp.exe` you use to run the game.

## First launch

1. Extract the project to a writable local folder. Double-click **Setup.cmd**. At the first prompt, enter the path to the `GameSub` folder inside your Veyra installation. It should contain `resources.json`, `runtime` and `app`. Setup runs Python from that folder, so use a trusted copy.
2. For audio captions only, press **Enter** at the game folder prompt. For story captions, enter the game folder containing `pack`, then the full path to `larp.exe`. Separate multiple executable paths with a semicolon. Setup builds the OCR helper and bilingual index locally. If resource verification fails, run setup again and skip story captions.
3. Double-click **Start.cmd** and wait for the audio status at the bottom. For story captions, enable the game's Simplified Chinese subtitles and keep the game in the foreground. Run setup again if you move any installation.

## Controls

Click the caption window before using these shortcuts.

| Key | Action |
| --- | --- |
| F11 or double-click | Toggle full screen |
| L | Cycle through bilingual, Chinese and original text |
| + / − / 0 | Increase, decrease or reset text size |
| R | Reconnect the playback device |
| H | Show or hide the status bar |
| D | Focus on story dialogue while it is present, then bring back the other channels |
| F1 / F2 / F3 | Status, recent captions, progress and performance |
| C / F8 | High contrast, performance bar |
| Ctrl + R / right-click | Restart recognition, open the menu with diagnostics |
| Esc | Return to captions, leave full screen, then quit |

### Updating from an earlier version

Close the caption window and update the source files. Keep your local resources and configuration. **Run Setup.cmd again** and select the same story folder to rebuild the updated OCR helper. Audio-only users can skip story setup. Run Start.cmd to launch or double-click 一键自检.cmd for diagnostics.

The updated reader preserves small strokes and checks uncertain matches twice. Chinese text is restored from the index only when the English and Chinese entries agree in both directions. When possible, each speaker gets a bilingual pair. Story dialogue gets more room by default. F2 keeps up to 80 recent captions in memory until exit and skips predicted lines.

### Optional local status

F3 compares up to three installations. FPS and VRAM readings come from local logs and can lag. Progress reflects completed writes on supported layouts. The tool cannot force a save. **Automatic backup is off by default in this repository.** Enable it in the right-click menu to copy stable saves and storage folders into 私人备份. Press B to open it. Each installation retains up to 30 verified snapshots. The tool has no restore, overwrite or synchronization feature for game saves. Do not share backups, preferences.json or local configuration.

## Recognition and privacy

- Windows audio loopback captures sound from the default playback device, including other apps. Pausing unrelated audio can improve matching. The tool does not use the microphone or save recordings.
- Story mode reads the subtitle area only while the selected game is in the foreground. Short lines, obstructions and game version differences can cause missed matches. When the next line is uncertain, the display retains previously recognized dialogue.
- Street dialogue uses GameSub's completion mode. A dim preview can show the next line of the same recording. Predictions across recordings carry the label **对白推测** and may be wrong. The current line takes priority when space is limited.
- If you hear audio but see no captions, check that the resources are installed and the game uses your default output device. Press **R** to reconnect. A running tool can go some time without finding a match.
- Local paths are stored in `config.local.json`, text size in `zoom.txt`, and OCR components and the game text index in `dual/local`. Keep these files, saves, recordings and game resources private.

## Development and tests

Run these checks in PowerShell 7 on Windows with Python 3.12. Both use simulated data to test dialogue stability, lyric positioning, routing and context previews.

```powershell
pwsh -NoProfile -STA -File tests/view.ps1
python tests/test_routes.py
```

After setup, run `pwsh -NoProfile -STA -File screen.ps1 -Test` to check the local audio pipeline. This briefly reads audio from the default playback device.

## License

The project's original code and documentation use [GPL-3.0-only](LICENSE). Files in `dual` retain their [MIT license](dual/LICENSE). Keep the applicable licenses and attribution when modifying or redistributing the project. The repository excludes subtitle packs, game launchers and third-party runtimes.

## Disclaimer

I’m a player sharing a free, unofficial hobby project. I’m not a professional developer. This project does not provide the game, copyrighted game assets or cracks.

SidecarCaptions is independent. Rockstar Games, Take-Two Interactive and other rights holders have not endorsed or sponsored it. Use legally obtained copies of the game and related resources, and follow applicable laws and terms of use.

The project is provided as is, without guarantees of compatibility, stability or continued maintenance.
