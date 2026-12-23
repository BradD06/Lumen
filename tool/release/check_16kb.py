#!/usr/bin/env python3
"""Все 64-битные библиотеки сборки выровнены под страницы памяти 16 КБ.

Без этого Google Play не примет приложение: check_16kb.py <файл .aab или .apk>
"""

import struct
import sys
import zipfile

PT_LOAD = 1


def alignment(elf):
    """Наименьшее выравнивание загружаемых частей 64-битного ELF."""
    offset, = struct.unpack_from("<Q", elf, 32)
    size, count = struct.unpack_from("<HH", elf, 54)
    headers = (struct.unpack_from("<IIQQQQQQ", elf, offset + i * size) for i in range(count))
    return min(h[7] for h in headers if h[0] == PT_LOAD)


bad = []
checked = 0
with zipfile.ZipFile(sys.argv[1]) as archive:
    for name in archive.namelist():
        if name.endswith(".so") and ("/arm64-v8a/" in name or "/x86_64/" in name):
            checked += 1
            if alignment(archive.read(name)) < 16384:
                bad.append(name)
if bad or not checked:
    sys.exit("Не подходят под 16 КБ:\n" + "\n".join(bad) if bad else "Библиотек не нашлось")
print(f"Библиотек проверено: {checked}, все под 16 КБ")
