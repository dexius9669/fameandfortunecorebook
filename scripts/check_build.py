#!/usr/bin/env python3
"""Automatic checks for the built Fame & Fortune PDFs.

Covers the editorial readiness criteria that can be verified mechanically:
- source structure and semantic markup;
- every heading present in both PDFs;
- internal link targets exist and page references are emitted;
- generated TOC and PDF bookmarks;
- all tables and illustrations present;
- all fonts embedded, special glyphs present;
- no main text outside the horizontal type area;
- image resolution warnings.

Run after `make all`:  python3 scripts/check_build.py
"""
from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

import fitz

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Fame_and_Fortune_3.3.20.md"
SCREEN = ROOT / "build" / "fnf-screen.pdf"
PRINT = ROOT / "build" / "fnf-print.pdf"
COVER = ROOT / "build" / "fnf-cover.pdf"
BODY_TYP = ROOT / ".body.typ"
SCREEN_TYP = ROOT / ".screen.typ"
PRINT_TYP = ROOT / ".print.typ"

MM = 72 / 25.4
TOL_MM = 1.0

errors: list[str] = []
warnings: list[str] = []


def ok(msg: str) -> None:
    print(f"PASS  {msg}")


def fail(msg: str) -> None:
    errors.append(msg)
    print(f"FAIL  {msg}")


def warn(msg: str) -> None:
    warnings.append(msg)
    print(f"WARN  {msg}")


def check(cond: bool, msg: str) -> None:
    if cond:
        ok(msg)
    else:
        fail(msg)


def normalize(text: str) -> str:
    text = text.replace("\u00ad", "")
    text = re.sub(r"\s+", " ", text)
    return text.strip()


def parse_headings(src: str) -> list[tuple[int, str, str]]:
    result = []
    for m in re.finditer(r"^(#{1,6})\s+(.*?)\s*\{#([A-Za-z0-9_-]+)\}\s*$", src, re.M):
        result.append((len(m.group(1)), m.group(2), m.group(3)))
    return result


def main() -> int:
    for p in (SOURCE, SCREEN, PRINT, COVER, BODY_TYP, SCREEN_TYP, PRINT_TYP):
        check(p.exists(), f"exists: {p.relative_to(ROOT)}")
    if errors:
        return 1

    src = SOURCE.read_text(encoding="utf-8")
    body_typ = BODY_TYP.read_text(encoding="utf-8")
    screen_typ = SCREEN_TYP.read_text(encoding="utf-8")
    print_typ = PRINT_TYP.read_text(encoding="utf-8")

    # 1. Source markup
    headings = parse_headings(src)
    check(len(headings) == 555, f"source has 555 headings with IDs (found {len(headings)})")
    ids = [h[2] for h in headings]
    check(len(ids) == len(set(ids)), "heading IDs are unique")
    check(
        re.search(r"^##\s+Содержание\b", src, re.M) is None,
        "manual «Содержание» section removed from source",
    )
    refs = re.findall(r"\(см\. ([^)]*)\)", src)
    check(len(refs) == 38, f"38 explicit (см. ...) references (found {len(refs)})")
    check(all("](" in r for r in refs), "every (см. ...) reference contains a link")
    check(len(re.findall(r"\]\(#[A-Za-z0-9_-]+\)", src)) == 39, "39 internal Markdown links in source")
    check("@pcspeoplestoo" not in src.replace(r"\@pcspeoplestoo", ""), "author @handle escaped")

    # 2. Generated Typst markup
    check(len(re.findall(r"^<([^<>]+)>$", screen_typ, re.M)) == 555, "all 555 heading labels present in Typst")
    link_targets = set(re.findall(r"#link\(<([^<>]+)>\)", body_typ))
    ref_targets = re.findall(r"#ref\(<([^<>]+)>", body_typ)
    check(len(re.findall(r"#link\(<", body_typ)) == 39, "39 internal Typst links emitted")
    check(len(ref_targets) == 39, "39 page references emitted")
    check(link_targets <= set(ids) and set(ref_targets) <= set(ids), "all link/ref targets exist")
    check("#cite(" not in screen_typ and "#cite(" not in print_typ, "no accidental citation nodes")
    check("#fnf-toc()" in screen_typ, "automatic TOC is included")
    check("#columns(" not in body_typ and "#columns(" not in screen_typ, "single-column layout (no column wrappers)")
    check(body_typ.count("#table(") == 208, "208 tables rendered")
    check(body_typ.count("table.header(") == 208, "all tables keep repeating headers")
    check(body_typ.count("#fnf-table[") == 208, "all tables go through fnf-table wrapper")
    check(body_typ.count("#fnf-keep[") > 0, f"headings are grouped with their tables ({body_typ.count('#fnf-keep[')} groups)")
    check("#figure(" not in body_typ, "tables are not wrapped in unbreakable figure blocks")
    check("<br>" not in body_typ and "#linebreak()" in body_typ, "HTML <br> converted to Typst linebreak")
    # Every body level-2 heading must start a new page.
    typ_lines = print_typ.splitlines()
    after_toc = False
    bad_h2 = []
    h2_seen = 0
    for idx, line in enumerate(typ_lines):
        if "#fnf-toc()" in line:
            after_toc = True
            continue
        if after_toc and line.startswith("== "):
            h2_seen += 1
            k = idx - 1
            while k >= 0 and not typ_lines[k].strip():
                k -= 1
            if k < 0 or "#pagebreak(weak: true)" not in typ_lines[k]:
                bad_h2.append(line.strip())
    check(h2_seen == 10 and not bad_h2, f"all 10 level-2 sections start on a new page (found {h2_seen}) {bad_h2[:3]}")
    break_pages = re.findall(r"#fnf-break-page\(([^)]*)\)", body_typ)
    check(len(break_pages) == 0, f"no illustrations inserted into the book (found {len(break_pages)})")

    # 3. PDFs
    screen = fitz.open(SCREEN)
    printer = fitz.open(PRINT)
    cover = fitz.open(COVER)
    for name, doc in (("screen", screen), ("print", printer), ("cover", cover)):
        check(doc.page_count >= (1 if name == "cover" else 100), f"{name}: page count {doc.page_count}")
        if name == "cover":
            check(doc.page_count == 1, "cover PDF has 1 page")
        for i, page in enumerate(doc):
            w, h = page.rect.width / MM, page.rect.height / MM
            if abs(w - 210) > 1 or abs(h - 297) > 1:
                fail(f"{name}: page {i + 1} is not A4 ({w:.1f}x{h:.1f} mm)")
                break
        else:
            ok(f"{name}: all pages are A4")

    check(screen.page_count == printer.page_count + 1, "screen has cover page, print has none")
    check(len(screen[0].get_images(full=True)) == 1, "screen page 1 is the cover image")
    check(len(printer[0].get_images(full=True)) == 0, "print page 1 is the title page")

    # 4. Headings visible in both PDFs
    screen_text = normalize("\n".join(p.get_text() for p in screen))
    print_text = normalize("\n".join(p.get_text() for p in printer))
    missing_screen = [h for h in headings if normalize(h[1]) not in screen_text]
    missing_print = [h for h in headings if normalize(h[1]) not in print_text]
    check(not missing_screen, f"all heading texts present in screen PDF ({len(missing_screen)} missing)")
    check(not missing_print, f"all heading texts present in print PDF ({len(missing_print)} missing)")
    for h in missing_screen[:10]:
        print("       missing:", h)

    # 5. Navigation
    check("Содержание" in screen[2].get_text() or "Содержание" in screen[1].get_text(), "TOC page present")
    toc_screen = screen.get_toc()
    check(len(toc_screen) >= 550, f"PDF bookmarks cover headings ({len(toc_screen)} entries)")
    internal_links = [l for p in screen for l in p.get_links()]
    check(len(internal_links) >= 120, f"clickable internal links present ({len(internal_links)})")

    # 6. Fonts
    for path in (SCREEN, PRINT):
        out = subprocess.check_output(["pdffonts", str(path)], text=True)
        lines = [l for l in out.splitlines()[2:] if l.strip()]
        not_embedded = []
        wrong_fonts = []
        for line in lines:
            parts = line.split()
            # columns: name type encoding emb sub uni object ID
            emb = parts[-5] if len(parts) >= 5 else "no"
            if emb != "yes":
                not_embedded.append(line)
            font_name = parts[0] if parts else ""
            if "NotoSerif" not in font_name and "NotoSansRunic" not in font_name \
               and "NotoSansArabic" not in font_name and "NotoSansMath" not in font_name:
                wrong_fonts.append(font_name)
        check(not not_embedded, f"all fonts embedded in {path.name} ({len(lines)} fonts)")
        for line in not_embedded:
            print("       not embedded:", line)
        check(not wrong_fonts and any("NotoSerif" in l for l in lines),
              f"{path.name}: fonts are Noto Serif (+ rune/Arabic/math fallbacks) {wrong_fonts}")

    # 7. Special glyphs from the source are present in the PDF
    special = sorted(
        {
            c
            for c in src
            if ord(c) > 127
            and not ("\u0400" <= c <= "\u04ff")
            and c not in "—–«»…№\u00a0ёЁ"
            and not c.isspace()
        }
    )
    missing_chars = [c for c in special if c not in screen_text]
    check(not missing_chars, f"all special source glyphs present ({len(special)} checked) {missing_chars[:5]}")

    # 8. Horizontal type area
    max_dev = 0.0
    worst = None
    for i, page in enumerate(screen):
        if i == 0:
            continue
        if page.get_images(full=True) and not page.get_text().strip():
            continue
        left = 23 if (i + 1) % 2 == 1 else 17
        right = 210 - (17 if (i + 1) % 2 == 1 else 23)
        for word in page.get_text("words"):
            x0, x1 = word[0] / MM, word[2] / MM
            dev = max(left - x0, x1 - right)
            if dev > max_dev:
                max_dev = dev
                worst = (i + 1, round(x0, 2), round(x1, 2), left, right, word[4])
    check(max_dev <= TOL_MM, f"no text outside horizontal type area (max deviation {max_dev:.2f} mm)")
    if worst and max_dev > TOL_MM:
        print("       worst:", worst)

    # 9. Images and resolution warnings
    page_images = [(p.number + 1, p) for p in screen if p.get_images(full=True)]
    check(len(page_images) == 1, f"only cover image in screen, no illustrations (found {len(page_images)})")
    print_image_pages = [p.number + 1 for p in printer if p.get_images(full=True)]
    check(not print_image_pages, f"no images in print book block (found pages {print_image_pages[:5]})")
    for pno, page in page_images:
        for info in page.get_image_info(xrefs=True):
            bbox = info["bbox"]
            w_in = (bbox[2] - bbox[0]) / 72
            h_in = (bbox[3] - bbox[1]) / 72
            if w_in <= 0 or h_in <= 0:
                continue
            dpi = min(info["width"] / w_in, info["height"] / h_in)
            if dpi < 150:
                warn(f"page {pno}: image {info['width']}x{info['height']} has ~{dpi:.0f} DPI at placed size (print needs 300)")
            elif dpi < 300:
                warn(f"page {pno}: image {info['width']}x{info['height']} has ~{dpi:.0f} DPI at placed size (target 300)")

    print()
    if warnings:
        print(f"Warnings: {len(warnings)}")
    if errors:
        print(f"FAILED: {len(errors)} check(s)")
        return 1
    print("All checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
