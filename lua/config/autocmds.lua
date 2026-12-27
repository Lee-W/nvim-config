local group = vim.api.nvim_create_augroup("user_config", { clear = true })
local function autocmd(events, opts)
  opts.group = group
  vim.api.nvim_create_autocmd(events, opts)
end

----disable expandtab when editing makefile
autocmd("FileType", {
  pattern = { "make" },
  callback = function() vim.opt_local.expandtab = false end,
})

----file type specific setting

autocmd("FileType", {
  pattern = { "gitcommit" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = true
    vim.opt_local.textwidth = 88
  end,
})

-- 2-space indent for web/template filetypes
autocmd("FileType", {
  pattern = {
    "html",
    "htmldjango",
    "jinja",
    "handlebars",
    "handlebars.html",
    "javascript",
    "javascriptreact",
    "typescript",
    "typescriptreact",
    "css",
  },
  callback = function()
    vim.opt_local.tabstop = 2
    vim.opt_local.softtabstop = 2
    vim.opt_local.shiftwidth = 2
  end,
})

autocmd("FileType", {
  pattern = { "text" },
  callback = function() vim.opt_local.textwidth = 78 end,
})

-- DVC files are YAML
vim.filetype.add({
  filename = { ["Dvcfile"] = "yaml", ["dvc.lock"] = "yaml" },
  extension = { dvc = "yaml" },
})

---- keep split boundaries visible
-- catppuccin paints both separator groups crust, which is darker than the editor
-- background, so splits have no visible edge. custom_highlights does not help:
-- the colorscheme is applied before catppuccin's setup() runs.
local function brighten_win_separator()
  local ok, palettes = pcall(require, "catppuccin.palettes")
  local fg = ok and palettes.get_palette("mocha").overlay0 or "#6c7086"
  -- WinSeparator links to VertSplit at runtime, so both need setting
  vim.api.nvim_set_hl(0, "VertSplit", { fg = fg })
  vim.api.nvim_set_hl(0, "WinSeparator", { fg = fg })
end

autocmd("ColorScheme", { callback = brighten_win_separator })
brighten_win_separator()

---- make diffs actually readable
-- catppuccin's diff groups are ~18% blends of its pastel accents over base,
-- which desaturates them to grey: DiffChange (#25293c) is near-invisible
-- against Normal (#1e1e2e), and DiffText (#3e4b6b) barely marks the characters
-- that actually changed. Hue-true darks at a higher saturation instead. Same
-- setup() ordering problem as above, so this goes through ColorScheme too.
--
-- These four drive Diffview as well: with enhanced_diff_hl it derives
-- DiffviewDiffAddAsDelete from DiffDelete and links the rest straight through.
local function strengthen_diff_hl()
  -- whole lines with no counterpart on the other side
  vim.api.nvim_set_hl(0, "DiffAdd", { bg = "#1f3d2b" })
  -- bg only: Diffview copies DiffDelete's fg onto real removed-side code, so a
  -- fg here would flatten that side's syntax colours
  vim.api.nvim_set_hl(0, "DiffDelete", { bg = "#46212f" })
  -- paired lines that differ: kept quiet so DiffText owns the attention
  vim.api.nvim_set_hl(0, "DiffChange", { bg = "#2b3044" })
  -- the changed characters themselves; one group serves both sides of the
  -- split, so a third hue rather than green or red
  vim.api.nvim_set_hl(0, "DiffText", { bg = "#4c63a0", bold = true })
end

autocmd("ColorScheme", { callback = strengthen_diff_hl })
strengthen_diff_hl()

---- no format-on-save, no diagnostics for maigo working files
-- .maigo/ holds generated boards, plans and review notes. Saving them used to
-- hang in a synchronous format step (vim.wait), and bufferline's self-
-- rescheduling redrawtabline kept that wait spinning at 100% CPU.
-- Their compact layout (list right under a heading) also trips rumdl
-- MD022/MD032, which is noise for files we only read.
autocmd({ "BufReadPost", "BufNewFile" }, {
  pattern = "*/.maigo/*",
  callback = function(ev)
    vim.b[ev.buf].autoformat = false
    vim.diagnostic.enable(false, { bufnr = ev.buf })
  end,
})

---- `nvim <dir>` makes that directory the cwd
-- Otherwise cwd stays where the shell was, so cwd-based pickers (<C-P>) search
-- the whole repo instead of the directory that was opened -- and for a
-- globally-gitignored dir like .maigo they never list its files at all.
autocmd("VimEnter", {
  callback = function()
    if vim.fn.argc() == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1 then
      vim.cmd.cd(vim.fn.fnameescape(vim.fn.argv(0)))
    end
  end,
})

-- Large markdown (e.g. .maigo review rubrics, ~160KB) makes wrap+spell+render-markdown crawl
autocmd("BufWinEnter", {
  pattern = { "*.md", "*.markdown", "*.json", "*.jsonl", "*.jsonc", "*.yaml", "*.yml", "*.log" },
  callback = function(ev)
    local ok, stat = pcall(vim.uv.fs_stat, vim.api.nvim_buf_get_name(ev.buf))
    if not (ok and stat and stat.size > 100 * 1024) then
      return
    end
    vim.opt_local.spell = false
    vim.opt_local.wrap = false
    vim.opt_local.cursorline = false
    if vim.bo[ev.buf].filetype ~= "markdown" then
      return
    end
    local rm_ok, rm = pcall(require, "render-markdown")
    if rm_ok then
      rm.buf_disable()
    end
  end,
})

-- markdown: wrapped continuation lines keep the indent of their list item, so a
-- long list line does not fall back to column 0 (list:-1 aligns with the text
-- after the bullet / number)
autocmd("FileType", {
  pattern = { "markdown" },
  callback = function()
    vim.opt_local.breakindent = true
    vim.opt_local.breakindentopt = "list:-1"
  end,
})

-- markdown: copy the contents of the outermost fenced code block under the cursor
autocmd("FileType", {
  pattern = { "markdown" },
  callback = function(ev)
    vim.keymap.set("n", "<leader>cy", function() require("config.markdown_yank").yank() end, {
      buffer = ev.buf,
      desc = "Copy Fenced Code Block Contents",
    })
    vim.keymap.set(
      "n",
      "<leader>cY",
      function() require("config.markdown_yank").yank({ include_fences = true }) end,
      { buffer = ev.buf, desc = "Copy Code Block With Fences" }
    )
  end,
})

-- Pick up files rewritten by external programs while the window stays in the
-- foreground (LazyVim only runs checktime on FocusGained / TermClose / TermLeave)
local last_scan = -math.huge
autocmd("CursorHold", {
  callback = function()
    if vim.bo.buftype ~= "" or vim.fn.getcmdwintype() ~= "" or vim.fn.mode():sub(1, 1) == "c" then
      return
    end
    -- Keep the visible file fresh even when throttling scans of hidden buffers.
    local now = vim.uv.now()
    if now - last_scan >= 2000 then
      last_scan = now
      vim.cmd("silent! checktime")
    else
      vim.cmd("silent! checktime " .. vim.api.nvim_get_current_buf())
    end
  end,
})
