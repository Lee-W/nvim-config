-- Copy the contents of the outermost fenced code block under the cursor.
--
-- Fences are scanned by hand following CommonMark instead of using treesitter:
-- with an info string such as `markdown`, treesitter re-parses the content as an
-- injection, so an inner ```suggestion fence would look like the block itself.
-- Scanning from the top of the buffer, the opening fence decides what can close
-- it, so inner fences are plain content by construction.
--
-- Supported: backtick and tilde fences, up to 3 spaces of indent, unclosed fences
-- (run to the end of the buffer). Not supported: fences inside list items or
-- block quotes (those are skipped, not mis-parsed as top-level blocks).
local M = {}

---@param line string
---@return { char: string, len: integer, indent: integer, info: string }?
local function open_fence(line)
  local char = "`"
  local spaces, fence, rest = line:match("^( ? ? ?)(```+)(.*)$")
  if not spaces then
    char = "~"
    spaces, fence, rest = line:match("^( ? ? ?)(~~~+)(.*)$")
  end
  if not spaces then
    return nil
  end
  -- A backtick fence cannot have backticks in its info string (it would be inline code).
  if char == "`" and rest:find("`", 1, true) then
    return nil
  end
  return { char = char, len = #fence, indent = #spaces, info = vim.trim(rest) }
end

---@param line string
---@param open { char: string, len: integer }
local function closes(line, open)
  local fence = line:match("^ ? ? ?(" .. vim.pesc(open.char) .. "+)[ \t]*$")
  return fence ~= nil and #fence >= open.len
end

---Find the outermost fenced block containing `row`.
---@param lines string[]
---@param row integer 1-based line number (the fence lines count as inside)
---@return string[]? content lines without fences, indent of the opening fence removed
---@return { first: integer, last: integer, info: string }? meta fence line numbers (last may be #lines when unclosed)
function M.find_block(lines, row)
  local i, n = 1, #lines
  while i <= n do
    local open = open_fence(lines[i])
    if not open then
      i = i + 1
    else
      local close = n + 1
      for j = i + 1, n do
        if closes(lines[j], open) then
          close = j
          break
        end
      end
      local last = math.min(close, n)
      if row >= i and row <= last then
        local content = {}
        for j = i + 1, close - 1 do
          local line = lines[j]
          local strip = math.min(open.indent, #(line:match("^ *")))
          content[#content + 1] = line:sub(strip + 1)
        end
        return content, { first = i, last = last, info = open.info }
      end
      i = close + 1
    end
  end
  return nil
end

---@param buf? integer
---@param row? integer 1-based; defaults to the cursor line
function M.get(buf, row)
  buf = buf or 0
  row = row or vim.api.nvim_win_get_cursor(0)[1]
  return M.find_block(vim.api.nvim_buf_get_lines(buf, 0, -1, false), row)
end

---Copy the block's contents to the `+` register and notify.
---@param opts? { buf?: integer, row?: integer, reg?: string }
function M.yank(opts)
  opts = opts or {}
  local content = M.get(opts.buf, opts.row)
  if not content then
    vim.notify("No fenced code block under cursor", vim.log.levels.WARN)
    return nil
  end
  -- Charwise, joined with "\n": no trailing newline is added to the text.
  vim.fn.setreg(opts.reg or "+", table.concat(content, "\n"), "v")
  vim.notify(("Copied code block (%d lines)"):format(#content))
  return content
end

return M
