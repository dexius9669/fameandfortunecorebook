#!/usr/bin/env python3
"""Prepare the Markdown source for the automated build.

- removes the stale hand-written «Содержание» section (auto TOC replaces it);
- escapes the author's @handle so Pandoc does not parse it as a citation;
- turns explicit (см. ...) references into internal Markdown links.

Usage: python3 scripts/linkify_crossrefs.py [path/to/source.md]
Idempotent: already-linkified references and a missing manual TOC are left alone.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

# Explicit reference text (inside "(см. ...)") -> heading ID from the source.
TARGETS = {
    "«Яды и Болезни»": "yady-i-bolezni",
    "«Мораль»": "moral",
    "«Общество, знания и профессии»": "obschestvo-znaniya-i-professii",
    "«Языки»": "yazyki",
    "«Изучение и совершенствование магии»": "izuchenie-i-sovershenstvovanie-magii",
    "Приложение II": "prilozhenie-ii-o-charah-pesnyah-i-runah",
    "«Сверхъестественные искусства»": "sverhestestvennye-iskusstva",
    "«Нагрузка»": "nagruzka",
    "«Создание Персонажа»": "sozdanie-personazha",
    "«Схватка»": "shvatka",
    "«Создание боевой прибавки Б и защиты М»": "sozdanie-boevoy-pribavki-b-i-zaschity-m",
    "«Еда и Питьё»": "eda-i-pite",
    "«Начертательная магия и постоянное зачарование»": "nachertatelnaya-magiya-i-postoyannoe-zacharovanie",
    "«Тролль»": "troll",
    "«Дварф»": "dvarf",
    "Приложение III": "prilozhenie-iii-o-sokrovischah",
    "«Дети гидры»": "deti-gidry",
    "«Животновод»": "zhivotnovod",
    "«Что при человеке»": "chto-pri-cheloveke",
    "«Принадлежность Заклинателя»": "prinadlezhnost-zaklinatelya",
    "Тьма": "tma",
    "Бестиарий": "prilozhenie-i-o-monstrah-i-lyudyah",
    "«Мечи»": "mechi",
    "«Сверхъестественное обучение»": "sverhestestvennoe-obuchenie",
    "«Ремёсла и занятия»": "remesla-i-zanyatiya",
    "«Область знаний»": "oblast-znaniy",
    "описание профессии": "gornyak",
    "таблицу": "vladenie-oruzhiem",
    "«Наследство при создании Персонажа» в Приложении III": "nasledstvo-pri-sozdanii-personazha",
}


def remove_manual_toc(text: str) -> str:
    return re.sub(
        r"(?ms)^##\s+Содержание[^\n]*\n.*?(?=^##\s+)",
        "",
        text,
        count=1,
    )


def split_refs(inner: str) -> list[str]:
    """Split a comma-separated list, ignoring commas inside «...»."""
    parts, buf, depth = [], [], 0
    for ch in inner:
        if ch == "«":
            depth += 1
        elif ch == "»":
            depth = max(0, depth - 1)
        if ch == "," and depth == 0:
            parts.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf).strip())
    return parts


def linkify_inner(inner: str) -> str:
    if "](" in inner:
        return inner
    parts = split_refs(inner)
    out = []
    for part in parts:
        if part in TARGETS:
            out.append(f"[{part}](#{TARGETS[part]})")
        else:
            out.append(part)
    return ", ".join(out)


def linkify_refs(text: str) -> tuple[str, int]:
    count = 0

    def repl(m: re.Match[str]) -> str:
        nonlocal count
        inner = m.group(1)
        new_inner = linkify_inner(inner)
        if new_inner != inner:
            count += 1
        return f"(см. {new_inner})"

    return re.sub(r"\(см\. ([^)]*)\)", repl, text), count


def main() -> int:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else "Fame_and_Fortune_3.3.20.md")
    text = path.read_text(encoding="utf-8")
    text = remove_manual_toc(text)
    text = re.sub(r"\\*@pcspeoplestoo", lambda m: r"\@pcspeoplestoo", text)
    text, count = linkify_refs(text)
    path.write_text(text, encoding="utf-8")
    print(f"{path}: linkified {count} cross-references")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
