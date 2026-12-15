-- Prepare tables for the single-column A4 layout:
-- assign content-aware column widths and centre all cells.
-- Column widths respect the longest word in each column (hyphenation is off
-- in tables) and then distribute remaining space by content length.

-- Approximate metrics for the 9 pt table font on the 170 mm A4 type area.
local TABLE_WIDTH_PT = 482
local CHAR_WIDTH_PT = 5.0
local CELL_INSET_PT = 8.0 -- 4 pt inset on both sides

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

local function scan_rows(rows, state)
  if not rows then
    return
  end
  for _, row in ipairs(rows) do
    for j, cell in ipairs(row.cells) do
      local s = pandoc.utils.stringify(cell.contents or cell)
      local n = text_len(s)
      if j <= state.ncols and n > state.col_max[j] then
        state.col_max[j] = n
      end
      local w = longest_word_len(s)
      if j <= state.ncols and w > state.col_word[j] then
        state.col_word[j] = w
      end
    end
  end
end

function Table(el)
  local ncols = #el.colspecs
  local state = {
    ncols = ncols,
    col_max = {},
    col_word = {},
  }
  for j = 1, ncols do
    state.col_max[j] = 1
    state.col_word[j] = 1
  end
  if el.head then
    scan_rows(el.head.rows, state)
  end
  for _, body in ipairs(el.bodies) do
    scan_rows(body.body, state)
  end
  if el.foot then
    scan_rows(el.foot.rows, state)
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
    weights[j] = math.sqrt(math.max(1, state.col_max[j]))
    total_w = total_w + weights[j]
  end
  local remaining = 1 - total_min
  for j = 1, ncols do
    local frac = min_frac[j] + remaining * weights[j] / total_w
    el.colspecs[j][1] = "AlignCenter"
    el.colspecs[j][2] = frac
  end

  return el
end
