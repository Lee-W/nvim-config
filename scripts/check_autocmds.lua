-- Use --clean so plugin-specific large-file thresholds do not mask our own.
dofile("lua/config/autocmds.lua")
local function count() return #vim.api.nvim_get_autocmds({ group = "user_config" }) end
local initial = count()
dofile("lua/config/autocmds.lua")
assert(count() == initial, "reloading duplicated autocmds")

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
for _, extension in ipairs({ "md", "json", "yaml", "yml", "log" }) do
  for _, size in ipairs({ 100 * 1024, 100 * 1024 + 1 }) do
    local path = ("%s/%d.%s"):format(dir, size, extension)
    vim.fn.writefile({ string.rep("x", size) }, path, "b")
    vim.cmd.edit(vim.fn.fnameescape(path))
    vim.wo.spell, vim.wo.wrap, vim.wo.cursorline = true, true, true
    vim.api.nvim_exec_autocmds("BufWinEnter", { group = "user_config", buffer = 0 })
    for _, name in ipairs({ "spell", "wrap", "cursorline" }) do
      assert(vim.wo[name] == (size <= 100 * 1024), path .. " " .. name)
    end
  end
end
local calls = {}
local cmd = vim.cmd
vim.cmd = function(command) calls[#calls + 1] = command end
for _ = 1, 2 do
  vim.api.nvim_exec_autocmds("CursorHold", { group = "user_config" })
end
vim.cmd = cmd
assert(
  vim.deep_equal(calls, { "silent! checktime", "silent! checktime " .. vim.api.nvim_get_current_buf() }),
  vim.inspect(calls)
)
print("Autocmd checks: ok")
