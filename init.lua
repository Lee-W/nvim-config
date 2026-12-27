if vim.env.NVIM_WAIT_TRACE == "1" then
  require("config.wait_trace")
end
-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")
