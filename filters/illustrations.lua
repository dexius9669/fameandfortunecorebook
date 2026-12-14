-- Insert illustrations described in illustrations.yaml at their target headings.
--
-- illustrations.yaml format (keyed by heading ID):
--
--   illustrations:
--     chast-i-osnovy:
--       file: assets/illustrations/IMG_6612.PNG
--       placement: chapter-opening   # chapter-opening | full-page | after-heading | column
--       width: 100%
--       caption: ""
--
-- chapter-opening / full-page : own full-width page immediately before the heading
-- after-heading               : full-width block immediately after the heading
-- column                      : image inside the current column after the heading

local YAML_FILE = "illustrations.yaml"

local function load_illustrations()
  local f = io.open(YAML_FILE, "r")
  if not f then
    return {}
  end
  local yaml = f:read("*a")
  f:close()
  if not yaml:find("%S") then
    return {}
  end
  local mdoc = pandoc.read("---\n" .. yaml .. "\n---\n", "markdown")
  local meta = mdoc.meta or {}
  local raw = meta.illustrations
  if not raw then
    return {}
  end
  local result = {}
  for id, entry in pairs(raw) do
    if type(entry) == "table" then
      local file = entry.file and pandoc.utils.stringify(entry.file) or ""
      if file ~= "" then
        local width = entry.width and pandoc.utils.stringify(entry.width) or "100%"
        if width:match("^%d+%.?%d*$") then
          width = tostring(tonumber(width) * 100) .. "%"
        end
        local caption = entry.caption and pandoc.utils.stringify(entry.caption) or ""
        local placement = entry.placement and pandoc.utils.stringify(entry.placement) or "chapter-opening"
        result[id] = {
          file = file,
          placement = placement,
          width = width,
          caption = caption,
        }
      end
    end
  end
  return result
end

local function typst_string(s)
  s = s:gsub("\\", "\\\\"):gsub('"', '\\"')
  s = s:gsub("\n", "\\n")
  return '"' .. s .. '"'
end

local function caption_arg(caption)
  if caption == "" then
    return "none"
  end
  return "[" .. caption .. "]"
end

local function block_for(cfg, placement)
  if placement == "chapter-opening" or placement == "full-page" then
    return pandoc.RawBlock(
      "typst",
      string.format(
        '#fnf-break-page(%s, width: %s, caption: %s)',
        typst_string(cfg.file), cfg.width, caption_arg(cfg.caption)
      )
    )
  elseif placement == "after-heading" then
    return pandoc.RawBlock(
      "typst",
      string.format(
        '#fnf-break-wide(%s, width: %s, caption: %s)',
        typst_string(cfg.file), cfg.width, caption_arg(cfg.caption)
      )
    )
  else
    return pandoc.RawBlock(
      "typst",
      string.format(
        '#fnf-illustration-column(%s, width: %s, caption: %s)',
        typst_string(cfg.file), cfg.width, caption_arg(cfg.caption)
      )
    )
  end
end

function Pandoc(doc)
  local illustrations = load_illustrations()
  local found = {}
  local out = pandoc.List()

  for _, b in ipairs(doc.blocks) do
    if b.t == "Header" and illustrations[b.identifier] then
      local cfg = illustrations[b.identifier]
      found[b.identifier] = true
      local placement = cfg.placement
      if placement == "chapter-opening" or placement == "full-page" then
        out:insert(block_for(cfg, placement))
        out:insert(b)
      elseif placement == "after-heading" then
        out:insert(b)
        out:insert(block_for(cfg, "after-heading"))
      else
        out:insert(b)
        out:insert(block_for(cfg, "column"))
      end
    else
      out:insert(b)
    end
  end

  for id in pairs(illustrations) do
    if not found[id] then
      io.stderr:write("WARNING: illustrations.yaml target heading not found: " .. id .. "\n")
    end
  end

  doc.blocks = out
  return doc
end
