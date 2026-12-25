#!/usr/bin/env python3
"""Prüft, dass jeder Text der Oberfläche eine englische Übersetzung hat.

Alle Zeichenketten in Sources/ müssen in Resources/en.lproj/Localizable.strings
stehen oder unten als technische Zeichenkette ausgenommen sein.
"""
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent


def literals(source):
    """Zeichenketten ohne Kommentare; Einsetzungen werden zu %@."""
    i, n = 0, len(source)

    def string(i):
        out = ""
        while i < n and source[i] != '"':
            if source[i] == "\\" and source[i + 1] == "(":
                depth, i = 1, i + 2
                while depth:
                    if source[i] == '"':
                        _, i = string(i + 1)
                        continue
                    depth += {"(": 1, ")": -1}.get(source[i], 0)
                    i += 1
                out += "%@"
            elif source[i] == "\\":
                out += source[i:i + 2]
                i += 2
            else:
                out += source[i]
                i += 1
        return out, i + 1

    while i < n:
        if source.startswith("//", i):
            i = source.find("\n", i)
            i = n if i < 0 else i
        elif source[i] == '"':
            text, i = string(i + 1)
            yield text
        else:
            i += 1


def technical(text):
    words = re.sub(r"%@|\\.", "", text)
    if not re.search(r"[A-Za-zÄÖÜäöü]{2}", words):
        return True
    # Kennungen, Pfade, Symbolnamen, Dateiendungen und Befehle
    if re.fullmatch(r"[a-z0-9._\-%@/]+", text):
        return True
    return text in IGNORE


IGNORE = set((root / "Tests/strings-ignore.txt").read_text().splitlines())
table = (root / "Resources/en.lproj/Localizable.strings").read_text()
translated = set(re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', table, re.M))
missing = sorted({t for f in (root / "Sources").glob("*.swift") for t in literals(f.read_text())
                  if not technical(t) and t not in translated})
if "--list" in sys.argv:
    print("\n".join(missing))
elif missing:
    print("Ohne englische Übersetzung:\n" + "\n".join(missing))
    sys.exit(1)
else:
    print("Alle Texte sind übersetzt.")
