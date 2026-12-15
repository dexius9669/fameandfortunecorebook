-- Final Pandoc -> Typst stage: wrap content into the book's page regions.
--
-- Single-column A4 layout produces:
--   #frontmatter[ title block ]
--   #license[ license paragraph ]
--   TOC (#fnf-toc)
--   continuous body flow (no forced pages before parts; tables may split)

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

local function starts_with(s, prefix)
  return s:sub(1, #prefix) == prefix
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

  -- Split the license paragraph from the centred title block.
  local license_at = nil
  for i, b in ipairs(front) do
    if b.t == "Para" and starts_with(pandoc.utils.stringify(b), "Авторский текст книги") then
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

  local parts = {}
  local function add(s)
    parts[#parts + 1] = s
  end

  if #title_blocks > 0 then
    add("#frontmatter[\n" .. render(title_blocks) .. "\n]\n")
  end
  if #license_blocks > 0 then
    add("#license[\n" .. render(license_blocks) .. "\n]\n")
  end
  if #title_blocks > 0 or #license_blocks > 0 then
    add("#pagebreak(weak: true)\n")
  end
  add("#fnf-toc()\n")
  add("#pagebreak(weak: true)\n")

  -- Keep each heading with everything up to its first table (if any table
  -- follows before the next heading), so a heading never stays on the previous
  -- page while its table moves to the next one.
  local group_open, group_close = {}, {}
  for i = body_start, #blocks do
    local b = blocks[i]
    if b.t == "Header" and b.level >= 3 then
      local j = i + 1
      while j <= #blocks and blocks[j].t ~= "Header" do
        if blocks[j].t == "Table" then
          group_open[i] = true
          group_close[j] = true
          break
        end
        j = j + 1
      end
    end
  end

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
      if group_open[i] then
        chunk:insert(pandoc.RawBlock("typst", "#fnf-keep["))
      end
      chunk:insert(b)
      if group_close[i] then
        chunk:insert(pandoc.RawBlock("typst", "]"))
      end
    end
  end
  flush()

  return pandoc.Pandoc({ pandoc.RawBlock("typst", table.concat(parts)) }, doc.meta)
end
