-- Final Pandoc -> Typst stage: wrap content into the book's page regions.
--
-- Produces:
--   #frontmatter[ title block ]
--   #license[ license paragraph ]
--   TOC (#fnf-toc)
--   #columns(2, gutter: 6mm)[ ... ] chunks between full-width break blocks
--   page breaks before every level-2 heading (parts, appendices, preface)

local function render(blocks)
  if #blocks == 0 then
    return ""
  end
  return pandoc.write(pandoc.Pandoc(blocks), "typst")
end

local function is_break_block(b)
  if b.t == "RawBlock" and b.format == "typst" and b.text:match("^#fnf%-break") then
    return true
  end
  if b.t == "Table" then
    for _, cls in ipairs(b.attr.classes) do
      if cls == "wide" then
        return true
      end
    end
  end
  return false
end

local function render_break(b)
  if b.t == "Table" then
    return "#fnf-wide[\n" .. render({ b }) .. "\n]"
  end
  return b.text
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

  local chunk = pandoc.List()
  local function flush()
    if #chunk > 0 then
      add("#columns(2, gutter: 6mm)[\n" .. render(chunk) .. "\n]\n")
      chunk = pandoc.List()
    end
  end

  for i = body_start, #blocks do
    local b = blocks[i]
    if b.t == "Header" and b.level == 2 then
      flush()
      add("#pagebreak(weak: true)\n")
      -- Part / appendix headings span the full page width above the columns.
      add(render({ b }) .. "\n")
    elseif is_break_block(b) then
      flush()
      add(render_break(b) .. "\n")
    else
      chunk:insert(b)
    end
  end
  flush()

  return pandoc.Pandoc({ pandoc.RawBlock("typst", table.concat(parts)) }, doc.meta)
end
