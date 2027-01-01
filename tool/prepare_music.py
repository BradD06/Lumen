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
    # Для музыки по сценам, по настроениям: тревожно, жутко, грустно, радостно, нежно, бой, тайна.
    "greenhouse": [
        (FREEPD + "World_mp3/Midnight in the Green House.mp3",
         "2a13476ce634cb8ec8fa553f212980e8f25e612c717bbd5133d73700d979571c", None),
    ],
    "tactics": [
        (FREEPD + "Underscoring_mp3/Guerilla Tactics.mp3",
         "12b42daa4f1f8ca71947bd0d71e3382e3cea8ac29bd6ca291f5b313ada37e8a8", None),
    ],
    "desert": [
        (FREEPD + "Underscoring_mp3/Desert Fox Underscore.mp3",
         "8fb3dfde65cc9686f736ac952a631ac8a88a70742fb9e86237465aae6bd50737", None),
    ],
    "bleu": [
        (FREEPD + "Miscellaneaous_mp3/Bleu.mp3",
         "e54bda704c045d90b452d1a2f7ddea9e4d97debfbd5f3f9fa7dcf26a8341888c", None),
    ],
    "lights": [
        (FREEPD + "Horror_mp3/Mysterious Lights.mp3",
         "1f0fb7f9ba9611bcdb9eef077cb0662d17e50d213e1f14ddfd1f6e6c90d1125f", None),
    ],
    "rustle": [
        (FREEPD + "Horror_mp3/Horror Mytery.mp3",
         "2b927ffb79014193185940e52656bfcf1ef2d10269f3f19236e68570f81bba98", None),
    ],
    "eyes": [
        (FREEPD + "Epic_Dramatic_mp3/Big Eyes.mp3",
         "393113f66996904b617f9f2aa38010a63902fa7d7e11006118cc6b2058f554a7", None),
    ],
    "patience": [
        (FREEPD + "Romantic_Sentimental_mp3/Patience Party.mp3",
         "9fdd4b8b672e04c57c81263a005882ac73d4ae5e43efe0258ff51784fffd9ae9", 180),
    ],
    "piano": [
        (FREEPD + "Romantic_Sentimental_mp3/Nostalgic Piano.mp3",
         "5d932737a07dc1f0fadc713d188a059964bc156371e1569f5a6267dc39547865", None),
    ],
    "vigil": [
        (FREEPD + "Epic_Dramatic_mp3/Night Vigil.mp3",
         "315009fda5154a093570b9f49c1d98202ab5ba4906078713380d130710ada442", 180),
    ],
    "ukulele": [
        (FREEPD + "Uplifting_mp3/Pickled Pink.mp3",
         "3eacbde6e5322792cec71bc4942c4f7bff86f6b33e1836a1520db198c475b904", None),
    ],
    "breeze": [
        (FREEPD + "Romantic_Sentimental_mp3/Landra's Dream.mp3",
         "fc55b6cbadaef9c2bff8645c43bf04882cc5f41fe0f1af257d11ff15c1d9aba9", None),
    ],
    "flight": [
        (FREEPD + "Uplifting_mp3/Inventing Flight.mp3",
         "916e736efa3caed4ea8534e727670dbac41af0fb44f00fa667aebaab9b2b6407", None),
    ],
    "confession": [
        (FREEPD + "Romantic_Sentimental_mp3/Lovely Piano Song.mp3",
         "4c8e8fbda8f2e6cbfa22db6689faa4eb0fd1bb7f3163ade72aff37fdd0fb9388", None),
    ],
    "pond": [
        (FREEPD + "Romantic_Sentimental_mp3/Pond.mp3",
         "68bf0d67ca7c3304bfecad346547dda5a5d95c7d2f5631d6e4e8bd3d3b87fb8c", None),
    ],
    "together": [
        (FREEPD + "Romantic_Sentimental_mp3/Romantic Inspiration.mp3",
         "5d96bd468d1edde0370c2a1d18e9fc5f6b8f208668a772537b7f145ddff8c445", None),
    ],
    "evil": [
        (FREEPD + "Epic_Dramatic_mp3/Evil Incoming.mp3",
         "c3e4a55339eb79ebb29f51f29e5a4641cfe46dd6db49b257c280ace51462060e", None),
    ],
    "honor": [
        (FREEPD + "Epic_Dramatic_mp3/Honor Bound.mp3",
         "d9d592d5bc2b1bb7e69aededa2364b7f5cf108daa58099bd320755bcc1861ebc", None),
    ],
    "lines": [
        (FREEPD + "Epic_Dramatic_mp3/Behind Enemy Lines.mp3",
         "2dbfbfd7f66f5f3748bde860235eaf18e386eeb2323f7edb23f30bd978f266e5", None),
    ],
    "sunken": [
        (FREEPD + "World_mp3/Aquatic City Vanished.mp3",
         "450ea7731fa05cbb1d992540ddf7248d88473dd327bee082a1f8fccbb416a6e4", None),
    ],
    "forest": [
        (FREEPD + "Fantasy_mp3/Forest Night.mp3",
         "f087318d48e22ca27e4ef570e2625b7079cd092424d9b205abc77ad51aa1454c", None),
    ],
    "snow": [
        (FREEPD + "Underscoring_mp3/Ice and Snow.mp3",
         "61e8c88cff9d24eb03ffa8ab55adfefcaaf3f4e2dabf3dec6816d315f49aa99a", None),
    ],
    "wonder": [
        (FREEPD + "Miscellaneaous_Chill_mp3/Infinite Wonder.mp3",
         "490f745de87525dd6da563da266c8823804a3f787573ff317b4788d6d5566e54", None),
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
