-- Use the interpreter selected for this buffer before the shell's environment.
return function()
  if vim.bo.filetype ~= "python" then
    return ""
  end
  local client = vim.lsp.get_clients({ bufnr = 0, name = "basedpyright" })[1]
  local python = vim.b.venv_selector_last_python or (client and vim.tbl_get(client.settings, "python", "pythonPath"))
  local env = python and vim.fs.dirname(vim.fs.dirname(python)) or vim.env.VIRTUAL_ENV or vim.env.CONDA_PREFIX
  local parts = {}
  if env then
    local name = vim.fs.basename(env)
    if name == ".venv" then
      name = vim.fs.basename(vim.fs.dirname(env)) .. "/.venv"
    end
    table.insert(parts, "py " .. name)
  end
  if client and client.root_dir then
    table.insert(parts, "bp " .. vim.fs.basename(client.root_dir))
  end
  return (table.concat(parts, "  "):gsub("%%", "%%%%"))
end
