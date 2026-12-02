-- Attaches clangd to C and C++ buffers, and turns on Neovim's built-in LSP completion for them.
-- Only enabled when clangd passed the start-up requirements check, so a missing clangd is not retried on every buffer.
local requirements = require("requirements")

local M = {}

function M.setup()
  if not requirements.available("clangd") then
    return
  end
  vim.lsp.enable("clangd")
  vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(event)
      vim.lsp.completion.enable(true, event.data.client_id, event.buf, { autotrigger = true })
    end,
  })
end

return M
