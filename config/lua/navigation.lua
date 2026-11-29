-- Telescope and gitsigns setup. Gitsigns is only switched on when git passed the requirements check.
local requirements = require("requirements")

local M = {}

function M.setup()
  -- The vendored plugin/gitsigns.lua calls setup() on its own when Neovim starts.
  -- That file loads after init.lua, so replacing setup here stops gitsigns while git is missing.
  if not requirements.available("git") then
    require("gitsigns").setup = function() end
  end

  -- A function wrapper keeps the keymap from loading Telescope until the key is pressed.
  vim.keymap.set("n", "<leader>ff", function()
    require("telescope.builtin").find_files()
  end, { desc = "Find files" })
end

return M
