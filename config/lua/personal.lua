-- Loads the personal config from /work/.nvim/. It runs after the core options and before the
-- requirements check, so personal settings and search directories apply to the checks.
local M = {}

local root = "/work/.nvim"

function M.load()
  if vim.fn.isdirectory(root) == 0 then
    return
  end
  -- Personal plugins in /work/.nvim/pack/*/start load after the core plugins, because root is appended last.
  vim.opt.packpath:append(root)
  vim.opt.runtimepath:append(root)
  local init = root .. "/init.lua"
  if vim.fn.filereadable(init) == 1 then
    -- pcall keeps a broken personal config from stopping Neovim; the error is shown instead.
    local ok, err = pcall(dofile, init)
    if not ok then
      vim.notify("personal config failed: " .. err, vim.log.levels.ERROR)
    end
  end
end

return M
