# Credits, contributions and licensing

[简体中文](NOTICE.md) | **English** · [Back to the English guide](README.en.md)

SidecarCaptions is an independent community project with no official ties to Rockstar Games, Take-Two, Veyra, DualCaption or LarpCity.

## Included in this repository

- [ttk19-ctrl/DualCaption 1.9.1](https://github.com/ttk19-ctrl/DualCaption/tree/032f9768bf7f84b93e473949938644caa2da6b38) — Copyright (c) 2026 DualCaption contributors. [Full MIT license](dual/LICENSE). The following files provide window detection, OCR, self-checks, indexing and bilingual matching. SidecarCaptions adapted CaptionReader.cs to preserve edges on small glyphs and story_reader.py to verify Chinese and English matches in both directions. These edits retain the MIT license. The other listed files are unchanged. The full upstream application is not bundled.
  - `CaptionReader.cs`, `catalog.py`, `dialogue.py`, `engine.py`
  - `game_text.py`, `loopback.py`, `story_reader.py`, `windows_game.py`
- SidecarCaptions contributors — [GPL-3.0-only](LICENSE). This project adds the second-screen window and layout, audio device detection, event routing, lyric animation, dialogue buffering, context previews, setup, index integration and tests. The project icon and preview were created for this project. The preview uses fictional text. OpenAI Codex assisted with development and testing.

## Local dependencies and integrations

These components are not bundled with the repository.

- [liusihang/Veyra-LocalizationPlus](https://github.com/liusihang/Veyra-LocalizationPlus/tree/297171f6d3b917ef0fc73f7d691077d94423e12d), tested with build 2.2.5.9. Thanks to the Veyra and GameSub developers and community translators. `listen.py` uses the GameSub worker, resource loader, audio protocol and local databases for audio fingerprinting, NPC dialogue completion, police dispatch, radio and music recognition. The repository excludes upstream packages, fingerprints, lyrics and community translations. The [upstream licensing notes](https://github.com/liusihang/Veyra-LocalizationPlus/blob/297171f6d3b917ef0fc73f7d691077d94423e12d/LICENSE-TRANSLATIONS.md) distinguish GPL-3.0-only software from original community translations under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Rights to third-party source material remain separate.
- GameSub supplies [Python](https://www.python.org/psf/license/) (PSF), [NumPy](https://numpy.org/doc/stable/license.html) (BSD), [PyAudioWPatch](https://github.com/s0d3s/PyAudioWPatch) (MIT) and [PortAudio](https://www.portaudio.com/license.html) (MIT-style) for execution, audio processing and WASAPI loopback. Indexing uses Python's sqlite3 module and [SQLite](https://sqlite.org/copyright.html).
- [PowerShell 7](https://github.com/PowerShell/PowerShell) (MIT), [Windows Forms](https://github.com/dotnet/winforms), System.Drawing, Windows Core Audio, Windows OCR and the .NET Framework compiler are installed separately or supplied by Windows. Each retains its own license.
- [LarpCity](https://git.larpcity.xyz/larpcity/larp/releases) and [Delusion](https://github.com/DelusionalWizard/Delusion) are configurable window targets. This project distributes none of their code, executables, caches or game files.

Apple Music inspired the scrolling lyrics interaction. This project uses none of its APIs, interface assets or songs. GTA VI, trademarks, game dialogue, music and other materials belong to their respective rights holders. The project license grants no rights to redistribute that content.
