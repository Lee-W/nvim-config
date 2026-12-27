-- Headless checks for lua/config/markdown_yank.lua (pure function, no clipboard).
-- Run: nvim --clean --headless -l scripts/check_markdown_yank.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
package.path = vim.fn.getcwd() .. "/lua/?.lua;" .. package.path
local yank = require("config.markdown_yank")

local function assert_equal(actual, expected, label)
  assert(
    vim.deep_equal(actual, expected),
    ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual))
  )
end

local nested = {
  "intro", -- 1
  "````", -- 2
  "text before", -- 3
  "```suggestion", -- 4
  "new line", -- 5
  "```", -- 6
  "text after", -- 7
  "````", -- 8
  "outside", -- 9
}
local nested_content = { "text before", "```suggestion", "new line", "```", "text after" }
for _, row in ipairs({ 2, 3, 4, 5, 6, 7, 8 }) do
  assert_equal(yank.find_block(nested, row), nested_content, "nested 4-backtick, row " .. row)
end
assert_equal(yank.find_block(nested, 1), nil, "nested: before block")
assert_equal(yank.find_block(nested, 9), nil, "nested: after block")

-- Same, with an info string on the outer fence (treesitter would inject here).
local info = vim.deepcopy(nested)
info[2] = "````markdown"
for _, row in ipairs({ 2, 4, 5, 6, 8 }) do
  assert_equal(yank.find_block(info, row), nested_content, "info string markdown, row " .. row)
end

-- Plain 3-backtick block; fence rows included, neighbours excluded.
local plain = { "a", "```lua", "x = 1", "```", "b" }
assert_equal(yank.find_block(plain, 2), { "x = 1" }, "plain: opening fence row")
assert_equal(yank.find_block(plain, 3), { "x = 1" }, "plain: content row")
assert_equal(yank.find_block(plain, 4), { "x = 1" }, "plain: closing fence row")
assert_equal(yank.find_block(plain, 1), nil, "plain: above")
assert_equal(yank.find_block(plain, 5), nil, "plain: below")

-- A shorter or info-carrying fence does not close a longer one.
local short = { "````", "a", "```", "```lua", "b", "````" }
assert_equal(yank.find_block(short, 3), { "a", "```", "```lua", "b" }, "closing fence must be >= opening length")
-- A tilde fence is not closed by backticks, and vice versa.
assert_equal(
  yank.find_block({ "~~~", "a", "```", "b", "~~~" }, 2),
  { "a", "```", "b" },
  "tilde not closed by backticks"
)
assert_equal(
  yank.find_block({ "```", "a", "~~~", "b", "```" }, 2),
  { "a", "~~~", "b" },
  "backtick not closed by tildes"
)
-- Closing fence longer than opening is fine.
assert_equal(yank.find_block({ "```", "a", "`````", "b" }, 2), { "a" }, "longer closing fence closes")

-- Tilde fence.
assert_equal(yank.find_block({ "~~~py", "x", "~~~" }, 2), { "x" }, "tilde fence")

-- Verbatim: blank lines, trailing whitespace, indentation, tabs.
local verbatim = { "```", "", "  indented  ", "\ttab\t", "", "trailing   ", "", "```" }
assert_equal(yank.find_block(verbatim, 3), { "", "  indented  ", "\ttab\t", "", "trailing   ", "" }, "verbatim lines")

-- Empty block.
assert_equal(yank.find_block({ "```", "```" }, 1), {}, "empty block")

-- Unclosed fence runs to the end of the buffer (CommonMark).
local unclosed = { "x", "```", "a", "", "b" }
assert_equal(yank.find_block(unclosed, 5), { "a", "", "b" }, "unclosed fence")
assert_equal(yank.find_block(unclosed, 1), nil, "unclosed: above")

-- Several blocks in one file: the one containing the cursor.
local multi = { "```", "one", "```", "gap", "~~~", "two", "~~~", "````", "three", "````" }
assert_equal(yank.find_block(multi, 2), { "one" }, "multi: first")
assert_equal(yank.find_block(multi, 4), nil, "multi: gap")
assert_equal(yank.find_block(multi, 6), { "two" }, "multi: second")
assert_equal(yank.find_block(multi, 9), { "three" }, "multi: third")

-- Indented fence (<= 3 spaces): indent of the opening fence is removed from content.
local indented = { "  ```", "  a", "    b", " c", "  ```" }
assert_equal(yank.find_block(indented, 2), { "a", "  b", "c" }, "indented fence strips opening indent")
-- 4 spaces is an indented code block, not a fence.
assert_equal(yank.find_block({ "    ```", "    a", "    ```" }, 2), nil, "4-space indent is not a fence")
-- Backtick fence with a backtick in the info string is inline code, not a fence.
assert_equal(yank.find_block({ "``` a`b", "x" }, 2), nil, "backtick in info string")

-- List and quote delimiters must not consume prose or the next real block.
for _, lines in ipairs({
  { "- ```lua", "  print(1)", "  ```", "", "prose", "```sh", "echo hi", "```" },
  { "1. ~~~js", "   foo()", "   ~~~", "", "prose", "```sh", "echo hi", "```" },
  { "> ```lua", "> print(1)", "> ```", "", "prose", "```sh", "echo hi", "```" },
}) do
  for row = 1, 5 do
    assert_equal(yank.find_block(lines, row), nil, "container row " .. row)
  end
  assert_equal(yank.find_block(lines, 7), { "echo hi" }, "block after container")
end
assert_equal(yank.find_block(verbatim, 2), { "", "  indented  ", "\ttab\t", "", "trailing   ", "" }, "blank line")

-- Buffer API plus yank to a named register (never the system clipboard).
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, nested)
assert_equal(yank.get(buf, 5), nested_content, "get from buffer")
assert_equal(yank.yank({ buf = buf, row = 4, reg = "a" }), nested_content, "yank return value")
assert_equal(vim.fn.getreg("a"), table.concat(nested_content, "\n"), "yank register content")
vim.api.nvim_buf_set_lines(buf, 0, -1, false, info)
yank.yank({ buf = buf, row = 5, reg = "a", include_fences = true })
assert_equal(vim.fn.getreg("a"), table.concat(info, "\n", 2, 8), "preserve outer fences and language")
vim.api.nvim_buf_set_lines(buf, 0, -1, false, unclosed)
assert_equal(yank.get(buf, 3, true), vim.list_slice(unclosed, 2), "do not invent closing fence")
vim.fn.setreg("b", "keep")
local original_notify = vim.notify
local notified
vim.notify = function(msg) notified = msg end
assert_equal(yank.yank({ buf = buf, row = 1, reg = "b" }), nil, "yank outside block")
vim.notify = original_notify
assert_equal(vim.fn.getreg("b"), "keep", "register untouched outside a block")
assert(notified and notified:find("No fenced code block"), "outside block should notify")

print("markdown_yank checks: ok")
