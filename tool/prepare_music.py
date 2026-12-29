#!/usr/bin/env python3
"""Готовые записи для фоновой музыки Lumen: скачать, срезать гул, выровнять громкость.

Запуск: python3 tool/prepare_music.py [папка с уже скачанными записями] (нужен ffmpeg).
Пишет assets/music/*.mp3.
Берём только CC0 (общественное достояние): можно в платном приложении без условий.
Кто автор и откуда лицензия каждой записи — assets/music/LICENSES.txt; новую запись
сначала впиши туда. Дорожки «Тихий вечер» и «Дождь» рисует make_music.py.
"""

import concurrent.futures
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "music"
HUB = "https://huggingface.co/datasets/"
FMA = HUB + "SoundSafari/Public-Domain-Music/resolve/main/"
FREEPD = HUB + "Youmiel/FreePD-Data/resolve/main/music/"

# Громкость всех дорожек одна: переключил мелодию — ползунок трогать не надо.
LOUDNESS = -17.0
# Ниже — срез: на динамике телефона басы звучат в паузах голоса как гул.
LOW_CUT = 140

# Дорожка → записи подряд: (адрес, sha256, сколько секунд взять или None — целиком).
TRACKS = {
    "aria": [
        (FMA + "Kimiko Ishizaka - Aria.mp3",
         "6412a52127ef4c16b6cf7e4abc134ba3fbdb7419e542690135d5def80c09cfb4", None),
    ],
    "harp": [
        (FREEPD + "World_mp3/Connecting Rainbows.mp3",
         "85f77462ba2ff846ed5bfa911a267f8a8ea0b2c579b58278a2bcef1e26efb81a", None),
        (FREEPD + "Fantasy_mp3/Painting Room.mp3",
         "ddfb9a5aa5420f1894902b290b7afc421ae644f6b5f4d4d9e24e5d464d95b1d1", None),
    ],
    "guitar": [
        (FREEPD + "Romantic_Sentimental_mp3/Champ de tournesol.mp3",
         "999bd6b98ffd4a74d6ad1ea1c068886c7e37f76210c202ab79ed52ce2d768fc8", None),
        (FREEPD + "Romantic_Sentimental_mp3/La Citadelle.mp3",
         "20e8c0245d5205af455d0b32c05e2a5402a35ab165c0d4ee3cd3b177d34446f6", None),
    ],
    "kalimba": [
        (FREEPD + "Miscellaneaous_Chill_mp3/Kalimba Relaxation Music.mp3",
         "96e24b49f4da2956bb626f1d7465b7cd7a0dc1e35565870c001e850b2140c6a0", 180),
    ],
    "sun": [
        (FREEPD + "Miscellaneaous_Chill_mp3/Wisdom in the Sun.mp3",
         "07ac4ab1f6d54893615d48aeee8bb3f2e5c1f2d16c6385973c97b28ef83c7ee0", None),
    ],
    "lofi": [
        (FREEPD + "Miscellaneaous_Chill_mp3/Study and Relax.mp3",
         "9cba2a3c2d1c9d364220db1691f618a0f25b8d9cf6f2a857fe389ef614fd18a4", None),
    ],
}


def ffmpeg(*args):
    return subprocess.run(
        ["ffmpeg", "-hide_banner", "-y", *args], check=True, capture_output=True, text=True
    ).stderr


def seconds(path):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_format", "-of", "json", str(path)],
        check=True, capture_output=True, text=True,
    ).stdout
    return float(json.loads(out)["format"]["duration"])


def loudness(path):
    return float(re.findall(r"I:\s+(\S+) LUFS", ffmpeg("-i", str(path), "-af", "ebur128",
                                                       "-f", "null", "-"))[-1])


def fetch(url, digest, folder):
    path = pathlib.Path(sys.argv[1]) / url.split("/")[-1] if len(sys.argv) > 1 else None
    if path is None or not path.exists():
        path = folder / "source.mp3"
        urllib.request.urlretrieve(urllib.parse.quote(url, safe=":/"), path)
    found = hashlib.sha256(path.read_bytes()).hexdigest()
    if found != digest:
        raise SystemExit(f"Файл не тот, что проверяли: {url}\n  sha256 {found}")
    return path


def piece(source, take, target):
    """Одна запись: без тишины по краям, без низа, мягкий вход и конец, общая громкость."""
    low = ",".join([f"highpass=f={LOW_CUT}"] * 2)
    # Мягкое сжатие: тихие места слышно под чтение, громкие не отвлекают.
    clean = (
        "silenceremove=start_periods=1:start_threshold=-55dB,areverse,"
        "silenceremove=start_periods=1:start_threshold=-55dB,areverse,"
        f"{low},acompressor=threshold=-28dB:ratio=2.5:attack=30:release=600"
    )
    cut = ["-t", str(take)] if take else []
    middle = target.with_suffix(".mid.wav")
    ffmpeg("-i", str(source), *cut, "-af", clean, "-ar", "44100", "-ac", "2", str(middle))
    end = 6 if take else 2.5
    gain = LOUDNESS - loudness(middle)
    ffmpeg(
        "-i", str(middle), "-af",
        f"volume={gain:.2f}dB,alimiter=limit=0.8:level=0,afade=t=in:d=0.8,"
        f"afade=t=out:st={seconds(middle) - end:.2f}:d={end},apad=pad_dur=1.5",
        str(target),
    )


def track(name, sources):
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        parts = []
        for i, (url, digest, take) in enumerate(sources):
            parts.append(tmp / f"part{i}.wav")
            piece(fetch(url, digest, tmp), take, parts[-1])
        inputs = [x for p in parts for x in ("-i", str(p))]
        target = OUT / f"{name}.mp3"
        ffmpeg(
            *inputs, "-filter_complex", f"concat=n={len(parts)}:v=0:a=1",
            "-map_metadata", "-1", "-ar", "32000", "-codec:a", "libmp3lame",
            "-b:a", "64k", str(target),
        )
        return (f"{target.name}: {seconds(target):.0f} с, {target.stat().st_size // 1024} КБ, "
                f"{loudness(target):.1f} LUFS")


def main():
    with concurrent.futures.ThreadPoolExecutor(3) as pool:
        for line in pool.map(track, TRACKS.keys(), TRACKS.values()):
            print(line)


if __name__ == "__main__":
    main()
