#!/usr/bin/env python3
"""Lightweight MPRIS D-Bus controller & metadata fetcher (zero external deps, uses gdbus + curl)."""

import base64
import hashlib
import os
import re
import subprocess
import sys
import urllib.parse

CACHE_DIR = "/tmp/awesome-mpris-art"


def _run(cmd: list[str], timeout: float = 2.0) -> str:
    try:
        out = subprocess.check_output(cmd, stderr=subprocess.DEVNULL, text=True, timeout=timeout)
        return out.strip()
    except Exception:
        return ""


def list_players() -> list[str]:
    out = _run([
        "gdbus", "call", "--session",
        "--dest", "org.freedesktop.DBus",
        "--object-path", "/org/freedesktop/DBus",
        "--method", "org.freedesktop.DBus.ListNames",
    ])
    return sorted(set(re.findall(r"org\.mpris\.MediaPlayer2\.[A-Za-z0-9_.-]+", out)))


def get_prop(bus: str, prop: str) -> str:
    return _run([
        "gdbus", "call", "--session",
        "--dest", bus,
        "--object-path", "/org/mpris/MediaPlayer2",
        "--method", "org.freedesktop.DBus.Properties.Get",
        "org.mpris.MediaPlayer2.Player", prop,
    ])


def pick_player() -> tuple[str, str]:
    players = list_players()
    if not players:
        return "", "Stopped"
    paused = ""
    for bus in players:
        raw = get_prop(bus, "PlaybackStatus")
        if "Playing" in raw:
            return bus, "Playing"
        if "Paused" in raw and not paused:
            paused = bus
    if paused:
        return paused, "Paused"
    return players[0], "Stopped"


def _extract_str(meta: str, key: str) -> str:
    # Matches 'xesam:title': <'Track Name'> or 'xesam:title': <"Track Name">
    m = re.search(rf"'{re.escape(key)}':\s*<(?:'([^']*)'|\"([^\"]*)\")>", meta)
    if m:
        return (m.group(1) if m.group(1) is not None else m.group(2)).strip()
    return ""


def _extract_array_str(meta: str, key: str) -> str:
    # Matches 'xesam:artist': <['Artist 1', 'Artist 2']>
    m = re.search(rf"'{re.escape(key)}':\s*<\[([^\]]*)\]>", meta)
    if not m:
        return _extract_str(meta, key)
    items = re.findall(r"'([^']*)'|\"([^\"]*)\"", m.group(1))
    names = [a if a else b for a, b in items if (a or b)]
    return ", ".join(names).strip()


def _save_square_cover(raw_bytes: bytes, dest_png: str, size: int = 116) -> str:
    try:
        from io import BytesIO
        from PIL import Image

        img = Image.open(BytesIO(raw_bytes)).convert("RGB")
        w, h = img.size
        side = min(w, h)
        left = (w - side) // 2
        top = (h - side) // 2
        img = img.crop((left, top, left + side, top + side))
        img = img.resize((size, size), Image.Resampling.LANCZOS)
        img.save(dest_png, "PNG")
        return dest_png
    except Exception:
        try:
            with open(dest_png, "wb") as fp:
                fp.write(raw_bytes)
            return dest_png
        except Exception:
            return ""


def resolve_art(art_url: str) -> str:
    if not art_url:
        return ""
    os.makedirs(CACHE_DIR, exist_ok=True)
    h = hashlib.md5(art_url.encode("utf-8")).hexdigest()
    dest = os.path.join(CACHE_DIR, f"{h}-116.png")
    if os.path.isfile(dest) and os.path.getsize(dest) > 0:
        return dest

    if art_url.startswith("data:image/") and ";base64," in art_url:
        try:
            raw = base64.b64decode(art_url.split(";base64,", 1)[1])
            return _save_square_cover(raw, dest)
        except Exception:
            return ""

    if art_url.startswith("file://"):
        path = urllib.parse.unquote(art_url[7:])
        if os.path.isfile(path):
            try:
                with open(path, "rb") as fp:
                    return _save_square_cover(fp.read(), dest)
            except Exception:
                return path
        return ""

    if art_url.startswith(("http://", "https://")):
        tmp = os.path.join(CACHE_DIR, f"{h}.tmp")
        subprocess.run(
            ["curl", "-sSL", "--max-time", "4", "-o", tmp, art_url],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        if os.path.isfile(tmp) and os.path.getsize(tmp) > 0:
            try:
                with open(tmp, "rb") as fp:
                    raw = fp.read()
                os.remove(tmp)
                return _save_square_cover(raw, dest)
            except Exception:
                return ""
    return ""


def player_method(method: str) -> None:
    bus, _ = pick_player()
    if not bus:
        return
    subprocess.run(
        [
            "gdbus", "call", "--session",
            "--dest", bus,
            "--object-path", "/org/mpris/MediaPlayer2",
            "--method", f"org.mpris.MediaPlayer2.Player.{method}",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def main() -> None:
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "toggle":
        player_method("PlayPause")
        return
    if cmd == "next":
        player_method("Next")
        return
    if cmd == "prev":
        player_method("Previous")
        return

    bus, status = pick_player()
    if not bus:
        print("None\n\n\n\n")
        return

    meta = get_prop(bus, "Metadata")
    title = _extract_str(meta, "xesam:title").replace("\n", " ")
    artist = _extract_array_str(meta, "xesam:artist").replace("\n", " ")
    art_url = _extract_str(meta, "mpris:artUrl")
    art = resolve_art(art_url).replace("\n", "")
    player_name = bus.replace("org.mpris.MediaPlayer2.", "").split(".")[0]

    print(f"{status}\n{title}\n{artist}\n{art}\n{player_name}")


if __name__ == "__main__":
    main()
