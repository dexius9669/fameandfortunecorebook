#!/usr/bin/env python3
"""Build a side-by-side comparison sample for tables.

Part 1: main layout (smart alignment: numeric columns centred, prose left)
versus the legacy all-centred variant.

Part 2: compact tables (content-based width <= 75%, whole table centred)
versus full-width tables (100% of the type area) from the main layout.

Usage: python3 scripts/make_table_sample.py MAIN.pdf CENTERED.pdf OUT.pdf
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

import fitz

SAMPLES = [
    (
        ("Наименование", "Свойство", "Древковое оружие"),
        "Оружие — текстовые свойства",
    ),
    (
        ("Наименование", "Цена", "Нагрузка"),
        "Снаряжение — наименования, цены, нагрузка",
    ),
    (
        ("Плотник", "Требования", "Содержание"),
        "Ремесло — длинные описательные колонки",
    ),
    (
        ("Знак", "Звук", "Обращённая сфера"),
        "Руническая письменность — смешанные колонки",
    ),
]

WIDTH_SAMPLES = [
    (
        ("2к6", "Значение Черты", "Крайне низкое"),
        "Компактная таблица: 2к6 — значение Черты (42%, по центру)",
        ("Черта", "Значение", "Самообладание перед лицом"),
        "Полноширинная таблица: Черты — описания (100%)",
    ),
    (
        ("Оружие", "Ближняя", "Средняя", "Предельная"),
        "Компактная таблица: дистанции оружия (60%, по центру)",
        ("Наименование", "Цена", "Свойство", "Древковое оружие"),
        "Полноширинная таблица: Оружие — свойства (100%)",
    ),
    (
        ("Название", "Базовая стоимость", "Подготовка, раундов", "Спасбросок"),
        "Компактная таблица: Общие Чары (75%, по центру)",
        ("Плотник", "Требования", "Содержание"),
        "Полноширинная таблица: Ремесло — длинные описания (100%)",
    ),
]


def find_page(doc: fitz.Document, needles: tuple[str, ...]) -> int | None:
    for i, page in enumerate(doc):
        text = page.get_text().replace("\u00ad", "")
        if all(n in text for n in needles):
            return i
    return None


def font_path() -> str | None:
    try:
        out = subprocess.check_output(
            ["fc-match", "-f", "%{file}", "Noto Serif"], text=True
        ).strip()
        if out and Path(out).exists():
            return out
    except Exception:
        pass
    for candidate in Path("/usr/share/fonts").rglob("NotoSerif-Regular.ttf"):
        return str(candidate)
    return None


def add_pair_page(
    out: fitz.Document,
    fontfile: str | None,
    title: str,
    left_doc: fitz.Document,
    left_idx: int,
    left_label: str,
    right_doc: fitz.Document,
    right_idx: int,
    right_label: str,
) -> None:
    W, H = 841.89, 595.28  # A4 landscape
    margin = 22.0
    gap = 16.0
    caption_h = 30.0
    col_w = (W - 2 * margin - gap) / 2
    col_h = H - 2 * margin - caption_h

    page = out.new_page(width=W, height=H)
    if fontfile:
        page.insert_font(fontname="F0", fontfile=fontfile)
        fontname = "F0"
    else:
        fontname = "helv"
    page.insert_text(
        (margin, margin + 10),
        title,
        fontsize=10,
        fontname=fontname,
        color=(0, 0, 0),
    )
    for idx, (src, pidx, side_label) in enumerate(
        (
            (left_doc, left_idx, left_label),
            (right_doc, right_idx, right_label),
        )
    ):
        x = margin + idx * (col_w + gap)
        src_page = src[pidx]
        scale = min(col_w / src_page.rect.width, col_h / src_page.rect.height)
        w = src_page.rect.width * scale
        h = src_page.rect.height * scale
        x_img = x + (col_w - w) / 2
        y_img = margin + caption_h + (col_h - h) / 2
        page.insert_text(
            (x, margin + caption_h - 6),
            side_label,
            fontsize=8,
            fontname=fontname,
            color=(0.15, 0.15, 0.15),
        )
        pix = src_page.get_pixmap(matrix=fitz.Matrix(scale, scale), alpha=False)
        page.insert_image(fitz.Rect(x_img, y_img, x_img + w, y_img + h), pixmap=pix)
        page.draw_rect(
            fitz.Rect(x_img, y_img, x_img + w, y_img + h),
            color=(0.72, 0.72, 0.72),
            width=0.4,
        )


def main() -> int:
    if len(sys.argv) != 4:
        print("usage: make_table_sample.py MAIN.pdf CENTERED.pdf OUT.pdf", file=sys.stderr)
        return 2
    main_pdf = fitz.open(sys.argv[1])
    centered_pdf = fitz.open(sys.argv[2])
    out_path = Path(sys.argv[3])
    fontfile = font_path()

    out = fitz.open()

    for needles, label in SAMPLES:
        p_main = find_page(main_pdf, needles)
        p_centered = find_page(centered_pdf, needles)
        if p_main is None or p_centered is None:
            print(f"WARN: sample not found: {label}", file=sys.stderr)
            continue
        add_pair_page(
            out,
            fontfile,
            label,
            main_pdf,
            p_main,
            "Основной макет: числа по центру, текст влево",
            centered_pdf,
            p_centered,
            "Прежнее требование: все ячейки по центру",
        )

    for compact_needles, compact_label, full_needles, full_label in WIDTH_SAMPLES:
        p_compact = find_page(main_pdf, compact_needles)
        p_full = find_page(main_pdf, full_needles)
        if p_compact is None or p_full is None:
            print(f"WARN: width sample not found: {compact_label}", file=sys.stderr)
            continue
        add_pair_page(
            out,
            fontfile,
            "Ширина таблиц: компактная и полноширинная",
            main_pdf,
            p_compact,
            compact_label,
            main_pdf,
            p_full,
            full_label,
        )

    out.save(out_path)
    print(f"saved {out_path} ({out.page_count} pages)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
