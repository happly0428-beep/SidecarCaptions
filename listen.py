import json
import os
import re
import sqlite3
from functools import lru_cache
import sys
import threading
import time
import traceback
from pathlib import Path

os.environ["GAMESUB_OBS_PORT"] = "0"
os.environ["OPENBLAS_NUM_THREADS"] = "1"
output_lock = threading.Lock()


def notify(**data):
    # Audio and caption callbacks share one newline-delimited output pipe.
    with output_lock:
        sys.stdout.write(json.dumps(data) + "\n")
        sys.stdout.flush()


def clean_zh(text):
    return re.sub(r"(?<=[一-鿿。，、！？；：…“”]) +| +(?=[一-鿿。，、！？；：…“”])", "", text or "")


def follow_story(stopped):
    while not stopped.is_set():
        try:
            read_story(stopped)
            return
        except Exception as exc:
            notify(story_state=f"剧情暂停 · {exc} · 15 秒后重试")
            stopped.wait(15)


def read_story(stopped):
    # DualCaption 1.9.1, MIT, https://github.com/ttk19-ctrl/DualCaption
    dual = str(Path(__file__).resolve().parent / "dual")
    if dual not in sys.path:
        sys.path.insert(0, dual)
    config = json.loads(Path(__file__).with_name("config.local.json").read_text("utf-8-sig"))
    games = [Path(p) for p in config.get("players", [])]
    if not games:
        notify(story_state="未启用")
        return
    import engine
    import game_text
    import windows_game
    from story_reader import Story

    if "z" not in engine.probe():
        raise RuntimeError("缺少 Windows 简体中文 OCR")
    library = engine.LOCAL / "library"
    cached = game_text._cached(library, [region[2] for region in game_text.REGIONS])
    if not cached:
        raise RuntimeError("双语索引校验失败")
    database = cached[0]
    while not stopped.is_set():
        notify(story_state="等待游戏")
        target = None
        while not stopped.is_set():
            found = next((match for game in games if game.is_file()
                          and (match := windows_game.running(game))), None)
            if found:
                target = windows_game.Target(*found)
                break
            stopped.wait(2)
        if not target:
            return
        reader = None
        try:
            reader = Story(target.pid, database=database, reader=engine.READER)
            reader.set_mode("z", "auto")
            previous = None
            state = None
            while target.alive() and not stopped.is_set():
                if reader.error:
                    raise RuntimeError(reader.status)
                active = bool(windows_game.foreground_rect(target.pid))
                label = "识别中" if active else "等待游戏前台"
                if state != label:
                    notify(story_state=label)
                    state = label
                cue = reader.current() if active else None
                pair = (clean_zh(cue[4]).strip(), cue[0]) if cue else ("", "")
                if pair != previous:
                    turns = []
                    if cue and all(t.count("\n")==1 for t in pair):
                        turns = [dict(zh=z.strip(), en=e.strip()) for z,e in zip(pair[0].splitlines(),pair[1].splitlines())]
                    notify(kind="story", zh=pair[0], en=pair[1], turns=turns)
                    previous = pair
                stopped.wait(0.08 if active else 0.45)
        finally:
            target.close()
            notify(kind="story", zh="", en="")
            if reader:
                reader.close()



@lru_cache(maxsize=192)
def clip_lines(audio_id):
    # Only timestamps within a recorded clip are chronological.
    path = Path("npc/subtitles.zh-Hans.sqlite").resolve()
    if not path.is_file():
        return ()
    db = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=.05)
    try:
        return tuple(db.execute("SELECT a,b,src,zh FROM subtitle_cue "
                                "WHERE audio_id=? ORDER BY a", (audio_id,)))
    finally:
        db.close()


def add_context(item, channel):
    info = channel.get("conversation") or {}
    item["topics"] = info.get("topics") or []
    aid = channel.get("audio_id") or ""
    item["clip"] = aid
    item["predicted"] = info.get("mode") == "predicted" or aid.startswith("npc-prediction:")
    if not aid or item["predicted"]:
        return
    try:
        lines = clip_lines(aid)
    except sqlite3.Error:
        return
    hits = [i for i, (_, _, en, zh) in enumerate(lines)
            if (item["en"] and item["en"] == (en or "").strip())
            or (item["zh"] and item["zh"] == (zh or "").strip())]
    if len(hits) != 1 or hits[0]+1 >= len(lines):
        return
    i = hits[0]
    a, b, en, zh = lines[i+1]
    if 0 <= a-lines[i][1] <= 1.25 and b > a and (en or zh):
        item["upcoming"] = dict(zh=zh or "", en=en or "")


def route_captions(fields):
    groups = {"npc": [], "radio": []}
    channels = fields.get("channels") or [dict(
        source_kind=fields.get("source_kind"), translated_text=fields.get("translation"),
        source_text=fields.get("source"))]
    for channel in channels:
        source = (channel.get("source_text") or "").strip()
        zh = (channel.get("translated_text") or "").strip()
        if not (zh or source):
            continue
        item = dict(zh=zh, en=source if source != zh else "")
        kinds = (channel.get("channel") or "", channel.get("source_kind") or "")
        if any(kind.startswith("police") for kind in kinds):
            notify(kind="police", **item)
        elif "music" not in kinds:
            group = "radio" if any(k.startswith(("radio", "podcast")) for k in kinds) else "npc"
            if group == "npc":
                add_context(item, channel)
            groups[group].append(item)
    notify(kind="speech", **groups)


def main():
    import numpy as np
    import pyaudiowpatch as pa
    from gamesub import veyra_worker as worker

    reader, writer = os.pipe()
    ready = threading.Event()
    stopped = threading.Event()
    reconnect = threading.Event()
    testing = "--test" in sys.argv
    last_song = None
    received = 0
    matches = 0

    def receive(event, **fields):
        nonlocal received, matches, last_song
        if event == "credit":
            received += 1
            return
        if event == "ready":
            notify(channels=fields["channels"])
            ready.set()
        elif event == "music":
            song = fields.get("music") or {}
            view = {key: song.get(key) for key in ("title", "artist", "audio_id", "current_index", "cues")}
            cues = view["cues"] or []
            if cues:
                # The recognizer leaves current_index at -1 between verses.
                # Keep a stable center without sending every clock tick to the UI.
                center = view["current_index"]
                if center is None or center < 0:
                    at = song.get("position_seconds") or 0
                    center = next((c["index"] for c in cues if c["start_seconds"] >= at),
                                  cues[-1]["index"])
                view["center"] = center
            if view != last_song:
                last_song = view
                if song:
                    matches += 1
                notify(kind="music", song=view)
        elif event == "police":
            status = fields.get("status") or {}
            place = status.get("displayLocation") or status.get("location") or {}
            movement = status.get("mobility") or {}
            notify(kind="dispatch", place=place.get("place"), movement=movement.get("description"),
                   reset=not status)
        elif event == "caption":
            route_captions(fields)
            if fields.get("source") or fields.get("translation"):
                matches += 1
        elif event == "error":
            notify(error=fields["message"])
        elif event == "resource_status" and fields.get("issues"):
            notify(warning=str(fields["issues"])[:240])

    worker._write = receive

    def recognize():
        try:
            from gamesub.resources import load_resources
            manifest = Path("resources.json").resolve()
            issues = []
            resources = load_resources(manifest, "zh-Hans", issues=issues)
            if not resources:
                raise RuntimeError(str(issues))
            worker._serve_resources(resources, reader, manifest, path_issues=issues)
        except Exception:
            notify(error=traceback.format_exc()[-650:])
        finally:
            stopped.set()
            ready.set()
            os.close(reader)

    epoch = 0

    def send(kind, data=b"", timestamp=0):
        packet = worker.HEADER.pack(worker.MAGIC, kind, epoch, timestamp, len(data), 0) + data
        os.write(writer, packet)

    engine = threading.Thread(target=recognize)
    engine.start()
    ready.wait()
    if stopped.is_set():
        return
    def commands():
        for line in sys.stdin:
            if line.strip() == "reconnect":
                reconnect.set()

    if not testing:
        threading.Thread(target=follow_story, args=(stopped,), daemon=True).start()
        threading.Thread(target=commands, daemon=True).start()
    start = time.monotonic()

    def capture():
        with pa.PyAudio() as audio:
            device = audio.get_default_wasapi_loopback()
            rate = int(device["defaultSampleRate"])
            channels = int(device["maxInputChannels"])
            size = max(1, min(rate // 50, 4096 // channels))
            config = dict(protocol=2, npc_mode="completion", media_stereo_filter=False, sample_rate=rate, channels=min(2, channels),
                          channel_mask=3 if channels > 1 else 4, sample_format="f32le")
            send(worker.FrameType.CONFIG, json.dumps(config).encode())
            stream = audio.open(format=pa.paFloat32, channels=channels, rate=rate,
                                input=True, input_device_index=device["index"], frames_per_buffer=size)
            notify(device=device["name"])
            last = time.monotonic()
            peak = 0
            while not stopped.is_set() and not reconnect.is_set():
                if not stream.is_active():
                    raise OSError("Playback device disconnected")
                if stream.get_read_available() >= size:
                    data = stream.read(size, exception_on_overflow=False)
                    samples = np.frombuffer(data, dtype="<f4").reshape(-1, channels)[:, :2]
                    peak = max(peak, float(np.max(np.abs(samples))))
                    send(worker.FrameType.AUDIO, samples.tobytes(), worker._clock_us() - size * 1000000 // rate)
                else:
                    reconnect.wait(0.012 if peak else 0.024)
                now = time.monotonic()
                if now - last >= 1:
                    notify(signal=peak > 0.0005, packets=received, matches=matches)
                    peak, last = 0, now
                if testing and now - start > 6:
                    break
            stream.close()
    try:
        while not stopped.is_set():
            reconnect.clear()
            epoch += 1
            send(worker.FrameType.RESET)
            try:
                capture()
            except (OSError, ValueError, LookupError, StopIteration) as exc:
                if testing:
                    raise
                notify(reconnecting=str(exc))
                reconnect.wait(3)
            if testing:
                break
    finally:
        if not stopped.is_set():
            send(worker.FrameType.QUIT)
        os.close(writer)
        engine.join()


if __name__ == "__main__":
    try:
        main()
    except Exception:
        notify(error=traceback.format_exc()[-650:])
        sys.exit(1)
