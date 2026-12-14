-- Add a Typst page reference (", с. N") after every internal link.
-- Internal links are the explicit (см. ...) references in the source.
-- Fails the build if a link points to a heading ID that does not exist.

local function collect_ids(doc)
  local ids = {}
  doc:walk({
    Header = function(h)
      if h.identifier ~= "" then
        ids[h.identifier] = true
      end
      return nil
    end,
  })
  return ids
end

function Pandoc(doc)
  if FORMAT ~= "typst" then
    return nil
  end

  local ids = collect_ids(doc)
  local missing = {}

  doc = doc:walk({
    Link = function(el)
      local id = el.target:match("^#(.+)$")
      if not id then
        return nil
      end
      if not ids[id] then
        missing[#missing + 1] = id
        return nil
      end
      return {
        el,
        pandoc.Str(","),
        pandoc.Space(),
        pandoc.RawInline("typst", '#ref(<' .. id .. '>, form: "page")'),
      }
    end,
  })

  if #missing > 0 then
    error("Broken internal link target(s): " .. table.concat(missing, ", "))
  end

  return doc
end
