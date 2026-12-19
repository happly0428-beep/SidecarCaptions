"""Read-only diagnostics. Optional simulated saves write only to a temp directory."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import os
import sys

ROOT = Path(__file__).resolve().parent
sys.path[:0] = [str(ROOT), str(ROOT / "dual")]
import save_guard as sg


def test_snapshot():
    with TemporaryDirectory() as tmp:
        base = Path(tmp)
        watch = sg.Watch("Preview", base / "test-game", base / "backups")
        folder = watch.root / "saves/player/user/SARC0015~demo/v5"
        folder.mkdir(parents=True)
        stamp = folder / "1"
        stamp.write_bytes((bytes(36) + "测试任务".encode("utf-16-le")).ljust(296, b"\0"))
        os.utime(stamp, (100, 100))
        (folder / "0").write_bytes(b"first")
        (folder / "manifest").write_bytes(b"ok")
        original = sg.inventory(watch.root)
        assert not watch.poll()["archive"]
        assert not watch.poll(False)["archive"]
        row = watch.poll()
        assert row["archive"], row["status"]
        first = Path(row["archive"])
        assert sg.check_zip(first)["task"] == "测试任务"
        assert original == sg.inventory(watch.root)
        assert Path(watch.poll()["archive"]) == first
        (folder / "0").write_bytes(b"second")
        assert not watch.poll()["archive"]
        row = watch.poll()
        assert row["archive"], row["status"]
        second = Path(row["archive"])
        assert second != first and first.is_file() and second.is_file()
        assert (folder / "0").read_bytes() == b"second"
        (folder / "manifest").unlink()
        assert not watch.poll()["archive"]
        assert not watch.poll()["archive"]
        assert len(list(watch.dest.glob("*.zip"))) == 2


def check_ocr():
    import engine
    import game_text
    if "z" not in engine.probe():
        raise RuntimeError("请在 Windows 安装简体中文 OCR")
    cached = game_text._cached(engine.LOCAL / "library", [r[2] for r in game_text.REGIONS])
    if not cached:
        raise RuntimeError("请检查 dual/local 下的剧情索引")
    return f"本地索引 {cached[1]:,} 对"


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    failures = 0
    games = sg.configured_games()
    tests = [("模拟存档保护", test_snapshot)]
    if games:
        tests.append(("剧情文字识别", check_ocr))
    for name, fn in tests:
        try:
            print("  [通过]", name, fn() or "")
        except Exception as exc:
            failures += 1
            print("  [检查]", name, type(exc).__name__, str(exc)[:120])
    for branch, folder in games.items():
        watch = sg.Watch(branch, folder)
        try:
            latest = max(watch.dest.glob("save-*.zip"), default=None)
            msg = "尚无副本"
            if latest:
                meta = sg.check_zip(latest)
                msg = f"备份校验通过，{len(meta['files'])} 个文件"
            binary = "路径正常" if (Path(folder)/"bin/larp.exe").is_file() else "请检查游戏路径"
            if binary != "路径正常":
                failures += 1
            print(f"  {branch}    {binary}    {msg}")
        except Exception as exc:
            failures += 1
            print("  [检查]", branch, "备份校验失败", type(exc).__name__)
    sys.exit(int(failures > 0))
