-- :checkhealth requirements. Neovim finds this file because it sits in lua/requirements/.
-- The module is named "requirements.health" by that path, which is why :checkhealth uses the name "requirements".
local requirements = require("requirements")

local M = {}

function M.check()
  -- vim.health.start opens a section heading in the :checkhealth window.
  vim.health.start("requirements")
  for _, result in ipairs(requirements.check()) do
    -- ok shows a green tick, error shows a red cross. Both carry the same text from describe().
    if result.status == "ok" then
      vim.health.ok(requirements.describe(result))
    else
      vim.health.error(requirements.describe(result))
    end
  end
end

return M
