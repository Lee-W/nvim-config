local M = {}

-- Mason adds its bin directory to PATH only after the plugin loads.
local function locate(name)
  local path = vim.fn.exepath(name)
  if path ~= "" then
    return path
  end
  local mason = vim.fn.stdpath("data") .. "/mason/bin/" .. name
  if vim.fn.executable(mason) == 1 then
    return mason
  end
  return ""
end

function M.check()
  vim.health.start("External tools")
  for _, tool in ipairs({
    { "git", "plugin installation and Diffview" },
    { "gh", "GitHub PR comparison" },
    { "rg", "project search" },
    { "fd", "file search and venv-selector", "fdfind" },
    { "uv", "Python debugging" },
    { "ruff", "Python linting and formatting" },
    { "basedpyright-langserver", "Python LSP (uv tool install basedpyright)" },
    { "rumdl", "Markdown formatting" },
    { "node", "Markdown preview" },
    { "yarn", "Markdown preview build" },
    { "prettierd", "web formatting", "prettier" },
    { "ring", "session notifications" },
  }) do
    local path = locate(tool[1])
    if path == "" and tool[3] then
      path = locate(tool[3])
    end
    if path == "" then
      vim.health.warn(("Missing %s for %s"):format(tool[1], tool[2]))
    else
      vim.health.ok(path .. " (" .. tool[2] .. ")")
    end
  end
end

return M
