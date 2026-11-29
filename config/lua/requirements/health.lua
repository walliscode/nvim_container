local requirements = require("requirements")

local M = {}

function M.check()
  vim.health.start("requirements")
  for _, result in ipairs(requirements.check()) do
    if result.status == "ok" then
      vim.health.ok(requirements.describe(result))
    else
      vim.health.error(requirements.describe(result))
    end
  end
end

return M
