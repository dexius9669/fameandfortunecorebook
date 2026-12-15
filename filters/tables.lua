-- Prepare tables for the single-column A4 layout:
-- assign table width category, content-aware column widths and alignment.
--
-- Default alignment is typographic ("smart"): numeric / short code columns
-- and their headers are centred, while descriptive text columns are left
-- aligned so long multi-line rules remain readable. Set the metadata
-- `table-align: center` (or FNF_TABLE_ALIGN=center) to build the old
-- all-centred variant.
--
-- Width policy:
--   compact   - short lookup / numeric tables whose cells are short values.
--               Width is content-based, clipped to 42-75% of the text area,
--               and the table is centred as a whole.
--   full      - tables with long descriptions, substantial prose or wide
--               multi-column headers; keeps the full text width.
-- Classification uses actual cell content, not just column count. A table
-- can override the automatic result with Pandoc table attributes, e.g.
-- `: {.compact}`, `: {.full}` or `: {width=60%}` below the table.
--
-- Column widths respect the longest word in each column (hyphenation is off
-- in table cells) and then distribute remaining space by content.

-- Approximate metrics for the 9 pt table font on the A4 type area.
-- Type area: 210 - 24 (inside) - 20 (outside) = 166 mm = 470.55 pt.
local TABLE_WIDTH_PT = 470.55
local CHAR_WIDTH_PT = 5.0
local CELL_INSET_PT = 8.0 -- 4 pt inset on both sides

local COMPACT_MIN_FRAC = 0.42
local COMPACT_MAX_FRAC = 0.75
local COMPACT_SLACK = 1.04
local COMPACT_MAX_CELL_LEN = 55
local COMPACT_MAX_AVG_LEN = 18
local COMPACT_MAX_LONG_CELLS = 1 -- cells >= COMPACT_LONG_CELL_LEN
local COMPACT_LONG_CELL_LEN = 45
local COMPACT_WIDE_NCOLS = 5
local COMPACT_WIDE_NATURAL_FRAC = 1.05

local ALIGN_MODE = os.getenv("FNF_TABLE_ALIGN") or "smart"

local function text_len(s)
  if utf8 and utf8.len then
    return utf8.len(s) or #s
  end
  return #s
end

local function longest_word_len(s)
  local best = 1
  for token in s:gmatch("%S+") do
    local n = text_len(token)
    if n > best then
      best = n
    end
  end
  return best
end

local function norm(s)
  return (s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function collect_column_stats(rows, state, include_header)
  if not rows then
    return
  end
  for _, row in ipairs(rows) do
    for j, cell in ipairs(row.cells) do
      local s = norm(pandoc.utils.stringify(cell.contents or cell))
      local n = text_len(s)
      if j <= state.ncols then
        if include_header then
          if n > state.col_max[j] then state.col_max[j] = n end
          local w = longest_word_len(s)
          if w > state.col_word[j] then state.col_word[j] = w end
        end
        state.col_total[j] = state.col_total[j] + n
        if j <= state.ncols then
          state.body_len_sum[j] = state.body_len_sum[j] + n
          state.body_count[j] = state.body_count[j] + 1
          if n > state.body_max[j] then state.body_max[j] = n end
          if n > 0 then state.nonempty[j] = state.nonempty[j] + 1 end
        end
        if n > 0 then
          state.cell_count = state.cell_count + 1
          state.cell_len_sum = state.cell_len_sum + n
          if n > state.max_cell_len then state.max_cell_len = n end
          if n >= COMPACT_LONG_CELL_LEN then
            state.long_cells = state.long_cells + 1
          end
        end
      end
    end
  end
end

local function centered_column(j, state)
  local n = state.body_count[j]
  if n == 0 then
    return true
  end
  local maxlen = state.body_max[j]
  local avg = state.body_len_sum[j] / math.max(1, state.nonempty[j])
  if j == 1 then
    -- First column is usually a name/label; centre only very short codes
    -- such as dice values or rune signs.
    return maxlen <= 8
  end
  return maxlen <= 16 and avg <= 12
end

local function table_overrides(el)
  local classes = el.attr and el.attr.classes or {}
  local attrs = el.attr and el.attr.attributes or {}
  local layout = nil
  for _, cls in ipairs(classes) do
    if cls == "compact" then
      layout = "compact"
    elseif cls == "full" or cls == "wide" then
      layout = "full"
    end
  end
  local layout_attr = attrs["layout"] or attrs["table-layout"]
  if layout_attr == "compact" or layout_attr == "full" then
    layout = layout_attr
  end
  local width = nil
  local width_attr = attrs["width"] or attrs["table-width"]
  if width_attr then
    local s = tostring(width_attr):gsub("^%s+", ""):gsub("%s+$", "")
    local pct = s:match("^(%d+%.?%d*)%%$")
    if pct then
      width = tonumber(pct) / 100
    else
      local num = tonumber(s)
      if num then
        if num > 1 then
          width = num / 100
        else
          width = num
        end
      end
    end
    if width then
      width = math.max(0.30, math.min(1.0, width))
    end
  end
  return layout, width
end

local function classify_table(state, ncols, natural_frac)
  local avg = state.cell_len_sum / math.max(1, state.cell_count)
  if state.max_cell_len > COMPACT_MAX_CELL_LEN then
    return "full"
  end
  if state.long_cells > COMPACT_MAX_LONG_CELLS then
    return "full"
  end
  if avg > COMPACT_MAX_AVG_LEN then
    return "full"
  end
  if ncols >= COMPACT_WIDE_NCOLS and natural_frac > COMPACT_WIDE_NATURAL_FRAC then
    return "full"
  end
  return "compact"
end

-- Allocate a requested total width proportionally to column content, never
-- squeezing a column below its longest-word minimum unless unavoidable.
local function allocate_compact(desired, minimum, target)
  local n = #desired
  local widths = {}
  local fixed = {}
  local sum_min = 0
  for j = 1, n do
    minimum[j] = math.min(minimum[j], 0.45)
    sum_min = sum_min + minimum[j]
  end
  if sum_min > target then
    -- Explicitly very narrow request: keep the total width within target.
    local scale = target / sum_min
    for j = 1, n do
      widths[j] = minimum[j] * scale
    end
    return widths
  end

  local remaining_target = target
  local remaining_desired = 0
  for j = 1, n do
    remaining_desired = remaining_desired + desired[j]
  end
  local changed = true
  while changed do
    changed = false
    local scale = remaining_target / math.max(1e-9, remaining_desired)
    for j = 1, n do
      if not fixed[j] then
        local w = desired[j] * scale
        if w < minimum[j] then
          fixed[j] = true
          widths[j] = minimum[j]
          remaining_target = remaining_target - minimum[j]
          remaining_desired = remaining_desired - desired[j]
          changed = true
        end
      end
    end
  end
  local scale = remaining_target / math.max(1e-9, remaining_desired)
  for j = 1, n do
    if not fixed[j] then
      widths[j] = desired[j] * scale
    end
  end
  return widths
end

function Table(el)
  local ncols = #el.colspecs
  local state = {
    ncols = ncols,
    col_max = {},
    col_word = {},
    col_total = {},
    body_len_sum = {},
    body_count = {},
    body_max = {},
    nonempty = {},
    cell_count = 0,
    cell_len_sum = 0,
    max_cell_len = 0,
    long_cells = 0,
  }
  for j = 1, ncols do
    state.col_max[j] = 1
    state.col_word[j] = 1
    state.col_total[j] = 0
    state.body_len_sum[j] = 0
    state.body_count[j] = 0
    state.body_max[j] = 0
    state.nonempty[j] = 0
  end
  if el.head then
    collect_column_stats(el.head.rows, state, true)
  end
  for _, body in ipairs(el.bodies) do
    collect_column_stats(body.body, state, true)
  end
  if el.foot then
    collect_column_stats(el.foot.rows, state, true)
  end

  local desired_frac, min_frac, total_min = {}, {}, 0
  local natural_frac = 0
  for j = 1, ncols do
    local needed = (state.col_word[j] * CHAR_WIDTH_PT + CELL_INSET_PT) / TABLE_WIDTH_PT
    min_frac[j] = math.min(0.45, needed)
    total_min = total_min + min_frac[j]
    desired_frac[j] = (state.col_max[j] * CHAR_WIDTH_PT + CELL_INSET_PT) / TABLE_WIDTH_PT
    natural_frac = natural_frac + desired_frac[j]
  end

  local override_layout, override_width = table_overrides(el)
  local effective_layout = override_layout or classify_table(state, ncols, natural_frac)
  local target, compact_alloc
  if override_width then
    target = override_width
    compact_alloc = effective_layout == "compact"
  elseif effective_layout == "compact" then
    target = math.max(
      COMPACT_MIN_FRAC,
      math.min(COMPACT_MAX_FRAC, natural_frac * COMPACT_SLACK)
    )
    compact_alloc = true
  else
    target = 1.0
    compact_alloc = false
  end

  local fracs
  if compact_alloc then
    fracs = allocate_compact(desired_frac, min_frac, target)
  else
    if total_min > target * 0.92 then
      local scale = (target * 0.92) / total_min
      for j = 1, ncols do
        min_frac[j] = min_frac[j] * scale
      end
      total_min = target * 0.92
    end
    local weights, total_w = {}, 0
    for j = 1, ncols do
      -- Distribute the free width roughly in proportion to column content,
      -- with a square-root dampening so huge prose columns do not crush names.
      weights[j] = math.sqrt(math.max(1, state.col_total[j])) * math.sqrt(math.max(1, state.col_max[j]))
      total_w = total_w + weights[j]
    end
    local remaining = target - total_min
    fracs = {}
    for j = 1, ncols do
      fracs[j] = min_frac[j] + remaining * weights[j] / total_w
    end
  end

  for j = 1, ncols do
    el.colspecs[j][2] = fracs[j]
    if ALIGN_MODE == "center" then
      el.colspecs[j][1] = "AlignCenter"
    elseif centered_column(j, state) then
      el.colspecs[j][1] = "AlignCenter"
    else
      el.colspecs[j][1] = "AlignLeft"
    end
  end

  return el
end
