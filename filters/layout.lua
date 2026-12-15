-- Final Pandoc -> Typst stage: wrap content into the book's page regions.
--
-- The generated book block contains:
--   #fnf-titlepage(...)   title page (no folio)
--   #fnf-imprint[...]     license / publication information (no folio)
--   #fnf-toc()            automatic table of contents (no folio)
--   #pagebreak()
--   body flowing in a single A4 column, folio numbering starting at 1,
--   with every level-2 section opening a new page.

local function unwrap_table_figures(s)
  -- Pandoc wraps every table in #figure(align(center)[#table(...)], kind: table).
  -- Typst figures are not breakable, which clips long tables and leaves huge
  -- blank gaps; expose the inner #align(center)[#table(...)] directly instead.
  local FIG_START = "#figure(\n  align(center)[#table("
  local FIG_END = "\n  )]\n  , kind: table\n  )"
  local PREFIX_LEN = #("#figure(\n  ")
  local KEEP_END = #("\n  )]")
  local out = {}
  local pos = 1
  while true do
    local start_idx, start_end = s:find(FIG_START, pos, true)
    if not start_idx then
      out[#out + 1] = s:sub(pos)
      break
    end
    local end_start, end_finish = s:find(FIG_END, start_end, true)
    if not end_start then
      out[#out + 1] = s:sub(pos)
      break
    end
    out[#out + 1] = s:sub(pos, start_idx - 1)
    local inner_start = start_idx + PREFIX_LEN
    local inner_end = end_start + KEEP_END - 1
    out[#out + 1] = "#fnf-table[\n#" .. s:sub(inner_start, inner_end) .. "\n]"
    pos = end_finish + 1
  end
  return table.concat(out)
end

local function render(blocks)
  if #blocks == 0 then
    return ""
  end
  local typst = pandoc.write(pandoc.Pandoc(blocks), "typst")
  return unwrap_table_figures(typst)
end

local function is_break_block(b)
  return b.t == "RawBlock" and b.format == "typst" and b.text:match("^#fnf%-break") ~= nil
end

local function first_inline_strong(b)
  if b.t ~= "Para" or #b.content == 0 then
    return nil
  end
  local first = b.content[1]
  if first.t == "Strong" then
    return pandoc.utils.stringify(first)
  end
  return nil
end

-- Compact stat line paragraphs in bestiary and magic entries.
local function is_stat_para(b)
  local s = first_inline_strong(b)
  return s == "Ранения" or s == "Напряжение"
end

-- The three-item bullet block with "Способ обучения" in education entries.
local function is_meta_list(b)
  if (b.t ~= "BulletList" and b.t ~= "OrderedList") or #b.content == 0 then
    return false
  end
  local s = pandoc.utils.stringify(b)
  return s:match("^Способ обучения:") ~= nil
end

-- Short lead-in paragraphs immediately before a table stay with that table.
local function is_table_leadin(blocks, i)
  local b = blocks[i]
  if b.t ~= "Para" then
    return false
  end
  local nxt = blocks[i + 1]
  if not nxt or nxt.t ~= "Table" then
    return false
  end
  local s = pandoc.utils.stringify(b)
  return #s <= 90 or s:sub(-1) == ":"
end

function Pandoc(doc)
  if FORMAT ~= "typst" then
    return nil
  end

  local blocks = doc.blocks
  local body_start = nil
  for i, b in ipairs(blocks) do
    if b.t == "Header" and b.level == 2 then
      if b.identifier == "predislovie" or pandoc.utils.stringify(b):match("^Предисловие") then
        body_start = i
        break
      end
    end
  end
  if not body_start then
    body_start = 1
  end

  local front = {}
  for i = 1, body_start - 1 do
    front[#front + 1] = blocks[i]
  end

  -- Split the license paragraph from the title-page material.
  local license_at = nil
  for i, b in ipairs(front) do
    if b.t == "Para" and pandoc.utils.stringify(b):match("^Авторский текст книги") then
      license_at = i
      break
    end
  end

  local title_blocks, license_blocks = {}, {}
  for i, b in ipairs(front) do
    if license_at and i >= license_at then
      license_blocks[#license_blocks + 1] = b
    else
      title_blocks[#title_blocks + 1] = b
    end
  end

  -- Pull the title page pieces apart so it can be composed deliberately
  -- without touching the author's text.
  local title_h1, title_h2, tagline_blocks, credits_blocks = {}, {}, {}, {}
  for _, b in ipairs(title_blocks) do
    if b.t == "Header" and b.level == 1 then
      title_h1[#title_h1 + 1] = b
    elseif b.t == "Header" and b.level == 2 then
      title_h2[#title_h2 + 1] = b
    elseif b.t == "Para" and pandoc.utils.stringify(b):match("^Автор:") then
      credits_blocks[#credits_blocks + 1] = b
    else
      tagline_blocks[#tagline_blocks + 1] = b
    end
  end

  local parts = {}
  local function add(s)
    parts[#parts + 1] = s
  end

  if #title_h1 > 0 or #title_h2 > 0 then
    add("#fnf-titlepage(\n")
    add("[\n" .. render(title_h1) .. "\n],\n")
    add("[\n" .. render(title_h2) .. "\n],\n")
    add("[\n" .. render(tagline_blocks) .. "\n],\n")
    add("[\n" .. render(credits_blocks) .. "\n],\n")
    add(")\n")
    add("#pagebreak(weak: true)\n")
  end
  if #license_blocks > 0 then
    add("#fnf-imprint[\n" .. render(license_blocks) .. "\n]\n")
    add("#pagebreak(weak: true)\n")
  end
  add("#fnf-toc()\n")
  add("#pagebreak(weak: true)\n\n")
  add("#set page(numbering: \"1\", header: fnf-header, footer: fnf-footer)\n")
  add("#counter(page).update(1)\n\n")

  local chunk = pandoc.List()
  local function flush()
    if #chunk > 0 then
      add(render(chunk) .. "\n\n")
      chunk = pandoc.List()
    end
  end

  for i = body_start, #blocks do
    local b = blocks[i]
    if b.t == "Header" and b.level == 2 then
      flush()
      add("#pagebreak(weak: true)\n\n")
      add(render({ b }) .. "\n\n")
    elseif is_break_block(b) then
      flush()
      add(b.text .. "\n\n")
    else
      local open_wrapper = nil
      if i <= #blocks then
        if is_stat_para(b) then
          open_wrapper = "#fnf-stat["
        elseif is_meta_list(b) then
          open_wrapper = "#fnf-meta["
        elseif is_table_leadin(blocks, i) then
          open_wrapper = "#fnf-keepnext["
        end
      end
      if open_wrapper then
        chunk:insert(pandoc.RawBlock("typst", open_wrapper))
        chunk:insert(b)
        chunk:insert(pandoc.RawBlock("typst", "]"))
      else
        chunk:insert(b)
      end
    end
  end
  flush()

  return pandoc.Pandoc({ pandoc.RawBlock("typst", table.concat(parts)) }, doc.meta)
end
