-- Convert the raw HTML breaks that remain in Markdown table cells into Typst line breaks.
function RawInline(el)
  if el.format == "html" then
    if el.text:match("^<%s*br%s*/?%s*>$") then
      return pandoc.RawInline("typst", "#linebreak()")
    end
    io.stderr:write("WARNING: unhandled raw HTML inline: " .. el.text .. "\n")
  end
  return nil
end
