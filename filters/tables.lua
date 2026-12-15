-- Prepare tables for the single-column A4 layout:
-- assign content-aware column widths and alignment.
--
-- Default alignment is typographic ("smart"): numeric / short code columns
-- and their headers are centred, while descriptive text columns are left
-- aligned so long multi-line rules remain readable. Set the metadata
-- `table-align: center` (or FNF_TABLE_ALIGN=center) to build the old
-- all-centred variant.
-- Column widths respect the longest word in each column (hyphenation is off
-- in tables) and then distribute remaining space by content length.

-- Approximate metrics for the 9 pt table font on the A4 type area.
-- Type area: 210 - 24 (inside) - 20 (outside) = 166 mm = 470.55 pt.
local TABLE_WIDTH_PT = 470.55
local CHAR_WIDTH_PT = 5.0
local CELL_INSET_PT = 8.0 -- 4 pt inset on both sides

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

  local min_frac, total_min = {}, 0
  for j = 1, ncols do
    local needed = (state.col_word[j] * CHAR_WIDTH_PT + CELL_INSET_PT) / TABLE_WIDTH_PT
    min_frac[j] = math.min(0.45, needed)
    total_min = total_min + min_frac[j]
  end
  if total_min > 0.92 then
    local scale = 0.92 / total_min
    for j = 1, ncols do
      min_frac[j] = min_frac[j] * scale
    end
    total_min = 0.92
  end

  local weights, total_w = {}, 0
  for j = 1, ncols do
    -- Distribute the free width roughly in proportion to column content,
    -- with a square-root dampening so huge prose columns do not crush names.
    weights[j] = math.sqrt(math.max(1, state.col_total[j])) * math.sqrt(math.max(1, state.col_max[j]))
    total_w = total_w + weights[j]
  end
  local remaining = 1 - total_min
  for j = 1, ncols do
    local frac = min_frac[j] + remaining * weights[j] / total_w
    el.colspecs[j][2] = frac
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
