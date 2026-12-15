-- Prepare tables for the single-column A4 layout:
-- assign content-aware column widths. Pandoc otherwise infers widths from the
-- Draft separator dashes, which produces absurd 2%-wide columns.

local function text_len(s)
  if utf8 and utf8.len then
    return utf8.len(s) or #s
  end
  return #s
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
    end
  end
end

function Table(el)
  local ncols = #el.colspecs
  local state = {
    ncols = ncols,
    col_max = {},
  }
  for j = 1, ncols do
    state.col_max[j] = 1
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

  -- Content-aware widths, compressed with sqrt so a long description column
  -- does not crush the short label/price columns.
  local weights, total = {}, 0
  for j = 1, ncols do
    weights[j] = math.sqrt(math.max(1, state.col_max[j]))
    total = total + weights[j]
  end
  for j = 1, ncols do
    el.colspecs[j][2] = weights[j] / total
  end

  return el
end
