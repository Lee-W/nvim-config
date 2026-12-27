local M = {}

-- Read only the outer Markdown tree. Injected languages (including Markdown
-- examples inside a longer fence) must never change which block gets copied.
---@param lines string[]
---@param row integer 1-based, including either fence
function M.find_block(lines, row)
  if row < 1 or row > #lines then
    return
  end
  local source = table.concat(lines, "\n") .. "\n"
  local parser = vim.treesitter.get_string_parser(source, "markdown")
  local root = parser:parse()[1]:root()
  local node = root:named_descendant_for_range(row - 1, 0, row - 1, 0)
  while node and node:type() ~= "fenced_code_block" do
    node = node:parent()
  end
  -- Skip lists and quotes, including their closing fences.
  if not node or node:parent():type() ~= "section" then
    return nil
  end

  local first = node:start() + 1
  local last = select(3, node:range())
  local closed = false
  for child in node:iter_children() do
    if child:type() == "fenced_code_block_delimiter" and child:start() + 1 > first then
      last = child:start() + 1
      closed = true
    end
  end
  if row > last then
    return nil
  end
  local indent = #lines[first]:match("^ *")
  local content = {}
  for i = first + 1, closed and last - 1 or last do
    local strip = math.min(indent, #lines[i]:match("^ *"))
    content[#content + 1] = lines[i]:sub(strip + 1)
  end
  local info = node:field("info_string")[1]
  return content, { first = first, last = last, info = info and vim.treesitter.get_node_text(info, source) or "" }
end

function M.get(buf, row, include_fences)
  local lines = vim.api.nvim_buf_get_lines(buf or 0, 0, -1, false)
  local content, meta = M.find_block(lines, row or vim.api.nvim_win_get_cursor(0)[1])
  if include_fences and meta then
    return vim.list_slice(lines, meta.first, meta.last), meta
  end
  return content, meta
end

---@param opts? { buf?: integer, row?: integer, reg?: string, include_fences?: boolean }
function M.yank(opts)
  opts = opts or {}
  local content = M.get(opts.buf, opts.row, opts.include_fences)
  if not content then
    vim.notify("No fenced code block under cursor", vim.log.levels.WARN)
    return nil
  end
  vim.fn.setreg(opts.reg or "+", table.concat(content, "\n"), "v")
  vim.notify(("Copied code block (%d lines)"):format(#content))
  return content
end

return M
