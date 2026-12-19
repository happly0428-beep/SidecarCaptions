"""Local snapshots. Never write to a game's data tree."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import threading
import time
import zipfile
from datetime import datetime

HERE = Path(__file__).resolve().parent
VAULT = HERE / "私人备份"
TITLE = "7952987A"
KEEP = 30
PATTERN = re.compile(r"save-\d{8}-\d{6}-[0-9a-f]{20}\.zip")


def regular(path):
    info = path.lstat()
    if info.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        raise ValueError("目录或文件是链接")
    return info


def inventory(root):
    regular(root)
    result = {}
    def visit(folder):
        for item in folder.iterdir():
            info = regular(item)
            if stat.S_ISDIR(info.st_mode):
                visit(item)
            elif stat.S_ISREG(info.st_mode):
                result[item.relative_to(root).as_posix()] = (info.st_size, info.st_mtime_ns)
    for name in ("saves", "storage"):
        folder = root / name
        if name == "storage" and not folder.exists():
            continue
        regular(folder)
        visit(folder)
    return result


def inspect_slots(root, files):
    slots = []
    for path, (size, stamp) in files.items():
        if not re.search(r"^saves/.+/SARC\d+~[^/]+/v\d+/1$", path):
            continue
        folder = path[:-1]
        if size != 296 or any(files.get(folder + x, (0,))[0] == 0 for x in ("manifest", "0")):
            raise ValueError("存档尚未写完或格式不兼容")
        name = (root / path).read_bytes()[36:].decode("utf-16-le", "replace").split("\0")[0]
        name = " ".join(name.split())[:64] or "未命名"
        slots.append((stamp, name))
    return max(slots, default=None)


def checksum(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def check_zip(path):
    with zipfile.ZipFile(path) as z:
        manifest = json.loads(z.read("snapshot.json"))
        if manifest["format"] != "SidecarCaptions/1" or not manifest["files"]:
            raise ValueError("无法识别的快照")
        for name, digest in manifest["files"].items():
            with z.open(name) as f:
                if hashlib.file_digest(f, "sha256").hexdigest() != digest:
                    raise ValueError("校验失败")
        return manifest


def snapshot(root, dest, files, branch, task):
    # A redirected vault must never place an archive inside a game folder.
    vault = dest.parent
    if (dest.name in ("", ".", "..") or dest.resolve().parent != vault.resolve()
            or dest.resolve().is_relative_to(root.resolve().parents[1])):
        raise ValueError("备份必须独立于游戏目录")
    vault.mkdir(exist_ok=True)
    regular(vault)
    size = sum(s for s, _ in files.values())
    if size > 256 * 1024**2:
        raise ValueError("存档异常大，已暂停备份")
    dest.mkdir(exist_ok=True)
    regular(dest)
    if shutil.disk_usage(dest).free < size + 1024**3:
        raise ValueError("备份盘空间不足")
    hashes = {name: checksum(root / name) for name in sorted(files)}
    key = hashlib.sha256(json.dumps(hashes, sort_keys=True).encode()).hexdigest()[:20]
    for p in dest.glob(f"save-*-{key}.zip"):
        if PATTERN.fullmatch(p.name):
            try:
                regular(p)
                meta = check_zip(p)
                if meta["branch"] == branch and meta["files"] == hashes and inventory(root) == files:
                    return p
            except (OSError, ValueError, KeyError, zipfile.BadZipFile):
                continue
    path = dest / f"save-{datetime.now():%Y%m%d-%H%M%S}-{key}.zip"
    tmp = path.with_suffix(f".{os.getpid()}.part")
    try:
        with zipfile.ZipFile(tmp, "x", zipfile.ZIP_DEFLATED, compresslevel=1, strict_timestamps=False) as z:
            for name in hashes:
                z.write(root / name, name)
            z.writestr("snapshot.json", json.dumps(dict(format="SidecarCaptions/1",
                       branch=branch, task=task, files=hashes), ensure_ascii=False))
        check_zip(tmp)
        if inventory(root) != files:
            raise ValueError("存档写入中")
        tmp.rename(path)
    finally:
        tmp.unlink(missing_ok=True)
    # Rotate only this app's own verified archives, never game files.
    history = sorted((p for p in dest.glob("save-*.zip") if PATTERN.fullmatch(p.name)), reverse=True)
    if len(history) > KEEP:
        valid = 1
        for old in history:
            if old == path:
                continue
            try:
                regular(old)
                info = check_zip(old)
                fingerprint = hashlib.sha256(json.dumps(info["files"], sort_keys=True).encode()).hexdigest()[:20]
                if info["branch"] == branch and old.name.endswith(f"-{fingerprint}.zip"):
                    valid += 1
                    if valid > KEEP:
                        old.unlink()
            except (OSError, ValueError, KeyError, zipfile.BadZipFile):
                continue
    return path


class Watch:
    def __init__(self, branch, folder, vault=VAULT):
        self.branch = branch
        self.root = Path(folder) / "data" / TITLE
        suffix = hashlib.sha256(str(self.root).casefold().encode()).hexdigest()[:10]
        self.dest = vault / (re.sub(r'[^A-Za-z0-9._-]', '_', branch)[:60] + '-' + suffix)
        self.observed = self.done = self.archive = None

    def poll(self, enabled=True):
        row = dict(branch=self.branch, task="", stamp=0, status="未发现进度", archive="")
        try:
            if not self.root.is_dir():
                return row
            files = inventory(self.root)
            latest = inspect_slots(self.root, files)
            if not latest:
                return row
            stamp, row["task"] = latest
            row["stamp"] = stamp // 1_000_000_000
            signature = {k:v for k,v in files.items() if k.startswith("saves/") and "/SARC" in k}
            stable = files == self.observed
            self.observed = files
            if not enabled:
                row["status"] = "备份已暂停"
            elif not stable or time.time_ns() - stamp < 3_000_000_000:
                row["status"] = "等待写入稳定"
            else:
                if signature != self.done or not self.archive or not self.archive.exists():
                    self.archive = snapshot(self.root, self.dest, files, self.branch, row["task"])
                    self.done = signature
                row.update(status="已备份", archive=str(self.archive))
        except (OSError, ValueError, KeyError, zipfile.BadZipFile) as exc:
            self.observed = None
            row["status"] = str(exc)[:24] if isinstance(exc, ValueError) else "校验或读取失败，重试中"
        return row


def configured_games():
    config = json.loads((HERE / "config.local.json").read_text("utf-8-sig"))
    folders = [Path(p).parent.parent for p in config.get("players", [])]
    return {f"{i} · {p.name}": p for i,p in enumerate(folders,1)}


def main():
    watches = [Watch(k, v) for k, v in configured_games().items()]
    stop = threading.Event()
    def parent():
        sys.stdin.read()
        stop.set()
    threading.Thread(target=parent, daemon=True).start()
    while not stop.is_set():
        try:
            prefs = HERE / "preferences.json"
            enabled = prefs.exists() and json.loads(prefs.read_text("utf-8-sig")).get("backup", False)
        except (OSError, ValueError):
            enabled = False
        print(json.dumps(dict(saves=[w.poll(enabled) for w in watches])), flush=True)
        stop.wait(5)


if __name__ == "__main__":
    main()
