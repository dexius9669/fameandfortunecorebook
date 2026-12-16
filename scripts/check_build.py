#!/usr/bin/env python3
"""Automatic checks for the built Fame & Fortune PDFs.

Covers the editorial readiness criteria that can be verified mechanically:
- source structure and semantic markup (counts derived from the Markdown);
- every heading present in both PDFs and in PDF bookmarks;
- internal link targets and displayed page references;
- generated TOC and front-matter composition;
- all tables rendered and all illustration hooks preserved;
- front matter / body page numbering consistency;
- all fonts embedded, special glyphs present;
- no blank pages and no text outside the type area;
- image resolution warnings.

Run after `make all`:  python3 scripts/check_build.py
"""
from __future__ import annotations

import math
import re
import subprocess
import sys
from collections import Counter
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
BOOK_TYP = ROOT / "layout" / "book.typ"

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
    text = text.replace("\u00a0", " ")
    text = re.sub(r"\s+", " ", text)
    return text.strip()


def parse_headings(src: str) -> tuple[list[tuple[int, str, str]], list[tuple[int, str]]]:
    parsed: list[tuple[int, str, str]] = []
    unprefixed: list[tuple[int, str]] = []
    for m in re.finditer(r"^(#{1,6})\s+(.*?)\s*$", src, re.M):
        level = len(m.group(1))
        text = m.group(2)
        am = re.search(r"\s*\{#([A-Za-z0-9_-]+)\}\s*$", text)
        if am:
            parsed.append((level, text[: am.start()].strip(), am.group(1)))
        else:
            unprefixed.append((level, text))
    return parsed, unprefixed


def parse_layout_geometry(book_typ: str) -> dict[str, float]:
    geometry = {"inside": 24.0, "outside": 20.0, "top": 20.0, "bottom": 24.0}
    m = re.search(r"#set page\((.*?)\n\)", book_typ, re.S)
    if not m:
        return geometry
    block = m.group(1)
    for key in geometry:
        km = re.search(rf"{key}:\s*([\d.]+)mm", block)
        if km:
            geometry[key] = float(km.group(1))
    return geometry


def collect_table_font_issues(doc: fitz.Document) -> dict[str, object]:
    """Check rendered table header and body text fonts.

    Each table segment is bounded by its black top/bottom border rectangles and
    has a 0.5pt black rule under the header. Continuation pages with a repeated
    header form their own segment and are checked as well.
    """
    segments = 0
    missing_bold_header = []
    regular_header = []
    bold_body = []
    for pno, page in enumerate(doc, start=1):
        borders = []
        header_rules = []
        for drawing in page.get_drawings():
            rect = drawing["rect"]
            if rect.width <= 100:
                continue
            if drawing["type"] == "f" and rect.height < 2:
                fill = drawing.get("fill") or ()
                if fill and all(c < 0.05 for c in fill):
                    borders.append(rect)
            elif drawing["type"] == "s" and abs(rect.height) < 0.5:
                width = drawing.get("width") or 0
                color = drawing.get("color") or ()
                if 0.45 < width < 0.55 and color and all(c < 0.05 for c in color):
                    header_rules.append(rect)

        spans = []
        for block in page.get_text("dict")["blocks"]:
            for line in block.get("lines", []):
                for span in line["spans"]:
                    if span["text"].strip():
                        spans.append(span)

        for rule in header_rules:
            tops = [
                r for r in borders
                if r.x0 - 1 <= rule.x0 and r.x1 + 1 >= rule.x1 and r.y1 <= rule.y0
            ]
            bottoms = [
                r for r in borders
                if r.x0 - 1 <= rule.x0 and r.x1 + 1 >= rule.x1 and r.y0 > rule.y0
            ]
            if not tops or not bottoms:
                continue
            top = max(tops, key=lambda r: r.y1)
            bottom = min(bottoms, key=lambda r: r.y0)
            segments += 1
            header_spans = [
                s for s in spans
                if top.y1 - 0.5 < s["origin"][1] < rule.y0 + 0.5
                and s["bbox"][0] >= rule.x0 - 2 and s["bbox"][2] <= rule.x1 + 2
            ]
            body_spans = [
                s for s in spans
                if rule.y0 < s["origin"][1] < bottom.y0 + 0.5
                and s["bbox"][0] >= rule.x0 - 2 and s["bbox"][2] <= rule.x1 + 2
            ]
            if not header_spans or not any("Bold" in s["font"] for s in header_spans):
                missing_bold_header.append(
                    (pno, [s["text"] for s in header_spans[:3]])
                )
            for span in header_spans:
                if "NotoSerif" in span["font"] and "Bold" not in span["font"]:
                    regular_header.append((pno, span["font"], span["text"][:40]))
            for span in body_spans:
                if "NotoSerif" in span["font"] and "Bold" in span["font"]:
                    bold_body.append((pno, span["font"], span["text"][:40]))
    return {
        "segments": segments,
        "missing_bold_header": missing_bold_header,
        "regular_header": regular_header,
        "bold_body": bold_body,
    }


def main() -> int:
    for p in (SOURCE, SCREEN, PRINT, COVER, BODY_TYP, SCREEN_TYP, PRINT_TYP, BOOK_TYP):
        check(p.exists(), f"exists: {p.relative_to(ROOT)}")
    if errors:
        return 1

    src = SOURCE.read_text(encoding="utf-8")
    body_typ = BODY_TYP.read_text(encoding="utf-8")
    screen_typ = SCREEN_TYP.read_text(encoding="utf-8")
    print_typ = PRINT_TYP.read_text(encoding="utf-8")
    book_typ = BOOK_TYP.read_text(encoding="utf-8")
    geometry = parse_layout_geometry(book_typ)

    # 1. Source markup (all counts derived from the current Markdown source)
    headings, unprefixed = parse_headings(src)
    check(not unprefixed, f"all source headings have IDs ({len(unprefixed)} without ID)")
    check(len(headings) > 0, f"source headings found ({len(headings)})")
    ids = [h[2] for h in headings]
    id_set = set(ids)
    check(len(ids) == len(id_set), "heading IDs are unique")
    check(
        re.search(r"^##\s+Содержание\b", src, re.M) is None,
        "manual «Содержание» section removed from source",
    )
    refs = re.findall(r"\(см\. ([^)]*)\)", src)
    check(all("](" in r for r in refs), f"every (см. ...) reference contains a link ({len(refs)} refs)")
    source_links = re.findall(r"\]\(#([A-Za-z0-9_-]+)\)", src)
    check(len(source_links) > 0, f"internal Markdown links found ({len(source_links)})")
    check(all(target in id_set for target in source_links), "every source internal link target heading exists")
    check("@pcspeoplestoo" not in src.replace(r"\@pcspeoplestoo", ""), "author @handle escaped")

    table_delimiters = re.findall(r"^\s*\|[\s:|-]+\|\s*$", src, re.M)
    n_tables = len(table_delimiters)
    check(n_tables > 0, f"source tables found ({n_tables})")

    body_start = None
    for i, h in enumerate(headings):
        if h[2] == "predislovie":
            body_start = i
            break
    if body_start is None:
        fail("could not find Предисловие heading in source")
        return 1
    front_headings = headings[:body_start]
    body_headings = headings[body_start:]
    body_h2 = [h for h in body_headings if h[0] == 2]
    body_h3 = [h for h in body_headings if h[0] == 3]
    check(len(front_headings) == 2, f"front matter has title + subtitle headings ({len(front_headings)})")
    check(len(body_h2) >= 1, f"body level-2 sections found ({len(body_h2)})")

    # 2. Generated Typst markup
    label_lines = re.findall(r"^<([^<>]+)>$", screen_typ, re.M)
    check(len(label_lines) == len(headings), f"all {len(headings)} heading labels present in Typst")
    check(set(label_lines) == id_set, "Typst heading labels match source IDs")
    link_ids = re.findall(r"#link\(<([^<>]+)>", body_typ)
    ref_ids = re.findall(r"#ref\(<([^<>]+)>", body_typ)
    check(len(link_ids) == len(source_links), f"{len(source_links)} internal Typst links emitted")
    check(len(ref_ids) == len(source_links), f"{len(source_links)} page references emitted")
    check(link_ids == source_links, "Typst link order/targets match the Markdown source")
    check(ref_ids == link_ids, "every internal link is followed by its page reference")
    check(set(link_ids) <= id_set, "all link/ref targets exist")
    check("#cite(" not in screen_typ and "#cite(" not in print_typ, "no accidental citation nodes")
    check("#fnf-toc()" in screen_typ, "automatic TOC is included")
    check(
        "#set page(numbering: \"1\"" in print_typ and "#counter(page).update(1)" in print_typ,
        "body page numbering restarts at 1 after front matter",
    )
    check("#columns(" not in body_typ and "#columns(" not in screen_typ, "single-column layout (no column wrappers)")
    check(body_typ.count("#table(") == n_tables, f"{n_tables} tables rendered")
    check(body_typ.count("table.header(") == n_tables, "all tables keep repeating headers")
    check(body_typ.count("#fnf-table[") == n_tables, "all tables go through fnf-table wrapper")
    table_widths = []
    for m in re.finditer(r"columns:\s*\(([^)]+)\)", body_typ):
        cols = [float(x.strip().rstrip("%")) for x in m.group(1).split(",") if x.strip()]
        table_widths.append(sum(cols))
    compact_widths = [w for w in table_widths if w < 99.5]
    full_widths = [w for w in table_widths if w >= 99.5]
    check(
        len(table_widths) == n_tables,
        f"table column widths found for all {n_tables} tables",
    )
    check(
        len(compact_widths) > 0 and len(full_widths) > 0,
        f"both table width categories present (compact {len(compact_widths)}, full {len(full_widths)})",
    )
    check(
        all(41.5 <= w <= 75.5 for w in compact_widths),
        f"compact tables stay within 42-75% of the type area "
        f"(min {min(compact_widths, default=0):.1f}%, max {max(compact_widths, default=0):.1f}%)",
    )
    check(
        all(99.5 <= w <= 100.5 for w in full_widths),
        f"full-width tables keep the type area width (max {max(full_widths, default=0):.1f}%)",
    )
    check("#figure(" not in body_typ, "tables are not wrapped in unbreakable figure blocks")
    check("#fnf-keep[" not in body_typ, "legacy fnf-keep grouping removed")
    check(
        'show table.cell.where(y: 0): set text(weight: "bold")' in print_typ
        and 'show table.cell.where(y: 0): set text(weight: "bold")' in screen_typ,
        "table header rows are styled bold at the cell level (effective Typst rule)",
    )
    check("block(sticky: true" in print_typ, "headings/lead-ins use sticky keep-with-next")
    check(
        "show table.cell: set block(breakable: false)" in print_typ,
        "table rows are unbreakable across pages",
    )
    check("<br>" not in body_typ and (
        "<br>" not in src or "#linebreak()" in body_typ
    ), "HTML <br> converted to Typst linebreak")
    meta_src = len(re.findall(r"^- \*\*Способ обучения:\*\*", src, re.M))
    check(
        body_typ.count("#fnf-meta[") == meta_src,
        f"education metadata lists wrapped ({body_typ.count('#fnf-meta[')}/{meta_src})",
    )
    check(body_typ.count("#fnf-stat[") > 0, f"stat blocks wrapped ({body_typ.count('#fnf-stat[')})")
    check(body_typ.count("#fnf-keepnext[") > 0, f"table lead-ins kept with tables ({body_typ.count('#fnf-keepnext[')})")

    # Every body level-2 heading starts a new page.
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
    check(
        h2_seen == len(body_h2) and not bad_h2,
        f"all {len(body_h2)} level-2 sections start on a new page (found {h2_seen}) {bad_h2[:3]}",
    )

    break_pages = re.findall(r"#fnf-break-page\(([^)]*)\)", body_typ)
    check(len(break_pages) == 0, f"no illustrations inserted into the book (found {len(break_pages)})")
    ill_funcs = ["fnf-break-page", "fnf-break-wide", "fnf-illustration-column"]
    check(all(f"#let {f}" in book_typ for f in ill_funcs), "illustration placement functions preserved")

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

    # Table headers must render in a bold face, table body cells in regular.
    for name, doc in (("screen", screen), ("print", printer)):
        table_fonts = collect_table_font_issues(doc)
        segments = table_fonts["segments"]
        check(
            segments >= n_tables,
            f"{name}: table segments checked for header typography ({segments})",
        )
        check(
            not table_fonts["missing_bold_header"],
            f"{name}: every table header segment uses a bold face "
            f"({len(table_fonts['missing_bold_header'])} missing) "
            f"{table_fonts['missing_bold_header'][:3]}",
        )
        check(
            not table_fonts["regular_header"],
            f"{name}: no table header cell falls back to regular Noto Serif "
            f"({len(table_fonts['regular_header'])} bad) "
            f"{table_fonts['regular_header'][:3]}",
        )
        check(
            not table_fonts["bold_body"],
            f"{name}: table body cells remain regular weight "
            f"({len(table_fonts['bold_body'])} bold) "
            f"{table_fonts['bold_body'][:3]}",
        )
    check(screen.page_count == printer.page_count + 1, "screen has cover page, print has none")
    check(len(screen[0].get_images(full=True)) == 1, "screen page 1 is the cover image")
    check(len(printer[0].get_images(full=True)) == 0, "print page 1 is the title page")
    check("FAME & FORTUNE" in printer[0].get_text(), "title page carries the book title")
    check("Авторский текст книги" in printer[1].get_text(), "publication/license page present")
    toc_page_index = None
    for i, page in enumerate(printer[:8]):
        if "Содержание" in page.get_text():
            toc_page_index = i
            break
    check(toc_page_index is not None, "TOC page present in front matter")

    # 7. Headings visible in both PDFs
    screen_text = normalize("\n".join(p.get_text() for p in screen))
    print_text = normalize("\n".join(p.get_text() for p in printer))
    missing_screen = [h for h in headings if normalize(h[1]) not in screen_text]
    missing_print = [h for h in headings if normalize(h[1]) not in print_text]
    check(not missing_screen, f"all heading texts present in screen PDF ({len(missing_screen)} missing)")
    check(not missing_print, f"all heading texts present in print PDF ({len(missing_print)} missing)")
    for h in missing_screen[:10]:
        print("       missing:", h)

    # 4. Bookmarks and navigation
    toc_print = printer.get_toc()
    toc_screen = screen.get_toc()
    check(
        len(toc_print) == len(body_headings) and len(toc_screen) == len(body_headings),
        f"PDF bookmarks cover all {len(body_headings)} body headings "
        f"(print {len(toc_print)}, screen {len(toc_screen)})",
    )
    if len(toc_print) == len(body_headings):
        title_mismatch = [
            (h[1], entry[1])
            for h, entry in zip(body_headings, toc_print)
            if normalize(h[1]) != normalize(entry[1])
        ]
        check(not title_mismatch, f"bookmark titles/order match source headings ({len(title_mismatch)} mismatches)")
    if len(toc_screen) == len(body_headings) and len(toc_print) == len(body_headings):
        shift_bad = [
            (id_, tp[2], ts[2])
            for id_, tp, ts in zip(ids[body_start:], toc_print, toc_screen)
            if ts[2] != tp[2] + 1
        ]
        check(not shift_bad, "screen bookmarks are shifted exactly by the cover page")

    page_of_id_print = {}
    page_of_id_screen = {}
    if len(toc_print) == len(body_headings):
        page_of_id_print = {h[2]: entry[2] for h, entry in zip(body_headings, toc_print)}
    if len(toc_screen) == len(body_headings):
        page_of_id_screen = {h[2]: entry[2] for h, entry in zip(body_headings, toc_screen)}

    first_body_print = toc_print[0][2] if toc_print else None
    first_body_screen = toc_screen[0][2] if toc_screen else None
    check(
        first_body_print is not None
        and toc_page_index is not None
        and first_body_print > toc_page_index + 1,
        f"body begins after title/imprint/TOC (print page {first_body_print})",
    )

    # 5. Page numbering and internal links in both PDFs
    def footer_words(page: fitz.Page) -> list[str]:
        limit = (297.0 - geometry["bottom"] + 1.0) * MM
        return [w[4] for w in page.get_text("words") if w[1] > limit]

    for doc_name, doc, first_body, page_of_id in (
        ("print", printer, first_body_print, page_of_id_print),
        ("screen", screen, first_body_screen, page_of_id_screen),
    ):
        if not first_body or not page_of_id:
            continue
        offset = first_body - 1
        bad_folios = []
        for pno, page in enumerate(doc, start=1):
            foot = footer_words(page)
            if pno >= first_body:
                expected = str(pno - offset)
                if foot != [expected]:
                    bad_folios.append((pno, foot, expected))
            else:
                if foot:
                    bad_folios.append((pno, foot, "none"))
        check(not bad_folios, f"{doc_name}: folios correct (front matter unnumbered, body starts at 1) {bad_folios[:3]}")

        internal = []
        bad_named = []
        bad_dest = []
        for pno, page in enumerate(doc, start=1):
            for link in page.get_links():
                nd = link.get("nameddest")
                if not nd:
                    continue
                internal.append((pno, page, nd))
                if nd not in id_set:
                    bad_named.append((pno, nd))
                elif page_of_id and link.get("page") is not None:
                    if link["page"] + 1 != page_of_id[nd]:
                        bad_dest.append((pno, nd, link["page"] + 1, page_of_id[nd]))
        min_internal = len(source_links) + len(body_h2) + len(body_h3)
        check(len(internal) >= min_internal, f"{doc_name}: clickable internal links present ({len(internal)})")
        check(not bad_named, f"{doc_name}: all internal link targets resolve ({len(bad_named)} bad)")
        check(not bad_dest, f"{doc_name}: all internal links point to their heading pages ({len(bad_dest)} bad)")

        # Check displayed page references: every internal link on a body page
        # must have the corresponding ", с. N" number on that page.
        ref_bad = []
        if page_of_id:
            for pno, page, nd in internal:
                if pno < first_body:
                    continue
                expected_ref = page_of_id[nd] - offset
                text = normalize(page.get_text())
                refs_on_page = {int(n) for n in re.findall(r"с\.\s*(\d+)", text)}
                if expected_ref not in refs_on_page:
                    ref_bad.append((pno, nd, expected_ref))
        check(not ref_bad, f"{doc_name}: displayed page references match link destinations ({len(ref_bad)} bad)")

    # 9. Fonts
    for path in (SCREEN, PRINT):
        out = subprocess.check_output(["pdffonts", str(path)], text=True)
        lines = [l for l in out.splitlines()[2:] if l.strip()]
        not_embedded = []
        wrong_fonts = []
        for line in lines:
            parts = line.split()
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

    # 10. Special glyphs from the source are present in the PDF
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

    # 11. No blank pages
    blank = []
    for name, doc in (("screen", screen), ("print", printer)):
        for i, page in enumerate(doc):
            if not page.get_text().strip() and not page.get_images(full=True):
                blank.append((name, i + 1))
    check(not blank, f"no blank pages ({blank[:5]})")

    # 8. Horizontal type area
    max_dev = 0.0
    worst = None
    for name, doc in (("screen", screen), ("print", printer)):
        for i, page in enumerate(doc):
            if page.get_images(full=True) and not page.get_text().strip():
                continue
            pno = i + 1
            if pno % 2 == 1:
                left = geometry["inside"]
                right = 210.0 - geometry["outside"]
            else:
                left = geometry["outside"]
                right = 210.0 - geometry["inside"]
            for word in page.get_text("words"):
                x0, x1 = word[0] / MM, word[2] / MM
                dev = max(left - x0, x1 - right)
                if dev > max_dev:
                    max_dev = dev
                    worst = (name, pno, round(x0, 2), round(x1, 2), left, right, word[4])
    check(max_dev <= TOL_MM, f"no text outside horizontal type area (max deviation {max_dev:.2f} mm)")
    if worst and max_dev > TOL_MM:
        print("       worst:", worst)

    # 12. Images and resolution warnings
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
