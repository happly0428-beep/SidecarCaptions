# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent / "dual"))
import engine
import game_text

if __name__ == "__main__":
    engine.compile_reader()
    if "z" not in engine.probe():
        raise SystemExit("需要 Windows 简体中文 OCR。")
    _, count, _ = game_text.build(Path(sys.argv[1]), engine.LOCAL / "library", print)
    print(f"本地双语索引已就绪，共 {count} 对。")
