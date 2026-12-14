#!/usr/bin/env python3
"""Assign stable Latin IDs ({#id}) to every Markdown heading.

Usage: python3 scripts/assign_heading_ids.py [path/to/source.md]

Idempotent: headings that already have an explicit {#id} attribute are kept.
"""
from __future__ import annotations

import re
import sys
from collections import Counter
from pathlib import Path

CYRILLIC = {
    "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "e",
    "ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
    "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
    "ф": "f", "х": "h", "ц": "c", "ч": "ch", "ш": "sh", "щ": "sch",
    "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya",
}

HEADING_RE = re.compile(r"^(#{1,6})\s+(.*?)\s*$")
ATTR_RE = re.compile(r"\s*\{#([A-Za-z0-9_-]+)\}\s*$")


def transliterate(text: str) -> str:
    out = []
    for ch in text:
        low = ch.lower()
        if low in CYRILLIC:
            rep = CYRILLIC[low]
            if ch.isupper():
                rep = rep.upper()
            out.append(rep)
        else:
            out.append(ch)
    return "".join(out)


def slugify(text: str) -> str:
    # Drop formatting markers and leftover markup.
    text = re.sub(r"[*_`~]", "", text)
    text = transliterate(text)
    text = text.lower()
    text = re.sub(r"[^a-z0-9]+", "-", text)
    text = re.sub(r"-{2,}", "-", text).strip("-")
    if not text:
        text = "section"
    if text[0].isdigit():
        text = "s-" + text
    return text


def main() -> int:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else "Fame_and_Fortune_3.3.20.md")
    lines = path.read_text(encoding="utf-8").splitlines(keepends=True)

    used: set[str] = set()
    bases: Counter[str] = Counter()
    changed = 0
    total = 0

    # First pass: collect existing IDs so generated IDs never collide with them.
    for line in lines:
        m = HEADING_RE.match(line.rstrip("\r\n"))
        if not m:
            continue
        total += 1
        am = ATTR_RE.search(m.group(2))
        if am:
            used.add(am.group(1))

    # Second pass: rewrite headings.
    for idx, line in enumerate(lines):
        eol = line.endswith("\r\n") and "\r\n" or line.endswith("\n") and "\n" or ""
        body = line[: len(line) - len(eol)] if eol else line
        m = HEADING_RE.match(body)
        if not m:
            continue
        hashes, title = m.group(1), m.group(2)
        am = ATTR_RE.search(title)
        if am:
            ident = am.group(1)
            title = title[: am.start()].rstrip()
        else:
            base = slugify(title)
            bases[base] += 1
            ident = base
            if ident in used:
                n = 2
                while f"{base}-{n}" in used:
                    n += 1
                ident = f"{base}-{n}"
            used.add(ident)
            title = f"{title} {{#{ident}}}"
            lines[idx] = f"{hashes} {title}{eol}"
            changed += 1

    # Pandoc does not start an ATX heading without a preceding blank line.
    normalized: list[str] = []
    for line in lines:
        if HEADING_RE.match(line.rstrip("\r\n")) and normalized and normalized[-1].strip() != "":
            normalized.append("\r\n" if line.endswith("\r\n") else "\n")
        normalized.append(line)
    lines = normalized

    path.write_text("".join(lines), encoding="utf-8")
    print(f"{path}: {total} headings, {changed} got new IDs, {len(used)} IDs in use")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
