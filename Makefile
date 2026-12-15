SOURCE = Fame_and_Fortune_3.3.20.md
BUILD = build

PANDOC = pandoc "$(SOURCE)" \
	--from=markdown \
	--to=typst \
	--lua-filter=filters/fixes.lua \
	--lua-filter=filters/crossrefs.lua \
	--lua-filter=filters/tables.lua \
	--lua-filter=filters/illustrations.lua \
	--lua-filter=filters/layout.lua

.PHONY: all screen print cover body table-sample check clean

all: screen print cover

$(BUILD):
	mkdir -p "$(BUILD)"

body: .body.typ

.body.typ: $(SOURCE) filters/*.lua illustrations.yaml
	$(PANDOC) -o .body.typ

.screen.typ: .body.typ layout/book.typ layout/screen.typ
	cat layout/book.typ layout/screen.typ .body.typ > .screen.typ

.print.typ: .body.typ layout/book.typ layout/print.typ
	cat layout/book.typ layout/print.typ .body.typ > .print.typ

.cover.typ: layout/cover.typ
	cat layout/cover.typ > .cover.typ

screen: .screen.typ | $(BUILD)
	typst compile .screen.typ "$(BUILD)/fnf-screen.pdf"

print: .print.typ | $(BUILD)
	typst compile .print.typ "$(BUILD)/fnf-print.pdf"

cover: .cover.typ | $(BUILD)
	typst compile .cover.typ "$(BUILD)/fnf-cover.pdf"

# Альтернативный образец: прежнее сплошное центрирование ячеек таблиц
# рядом с основным вариантом (числовые колонки по центру, текстовые влево).
table-sample: | $(BUILD)
	FNF_TABLE_ALIGN=center $(PANDOC) -o .body.centered.typ
	cat layout/book.typ layout/print.typ .body.centered.typ > .centered.typ
	typst compile .centered.typ "$(BUILD)/fnf-tables-centered.pdf"
	python3 scripts/make_table_sample.py "$(BUILD)/fnf-print.pdf" "$(BUILD)/fnf-tables-centered.pdf" "$(BUILD)/fnf-tables-comparison.pdf"
	rm -f .body.centered.typ .centered.typ

check: all
	qpdf --check "$(BUILD)/fnf-screen.pdf"
	qpdf --check "$(BUILD)/fnf-print.pdf"
	qpdf --check "$(BUILD)/fnf-cover.pdf"
	python3 scripts/check_build.py

clean:
	rm -rf "$(BUILD)"
	rm -f .body.typ .screen.typ .print.typ .cover.typ .body.centered.typ .centered.typ
