local M = {}

M.entries = {
  {
    name = "git",
    fix = "Bundle git in the Dockerfile, or set GIT_BINARY_PATH to a full path of a runnable git.",
    needed_by = { "gitsigns.nvim" },
  },
}

local function override_var(name)
  return (name:upper():gsub("-", "_")) .. "_BINARY_PATH"
end

function M.find(name)
  local var = override_var(name)
  local override = vim.env[var]
  if override and override ~= "" then
    if vim.fn.executable(override) == 1 then
      return override, var
    end
    return nil, var
  end

  for _, dir in ipairs(vim.g.executable_search_dirs or {}) do
    local path = dir .. "/" .. name
    if vim.fn.executable(path) == 1 then
      return path, "search directory"
    end
  end

  local path = vim.fn.exepath(name)
  if path ~= "" then
    return path, "PATH"
  end
  return nil, var
end

local function version(path)
  local ok, res = pcall(function()
    return vim.system({ path, "--version" }, { text = true }):wait()
  end)
  if not ok then
    return nil, tostring(res)
  end
  if res.code ~= 0 then
    return nil, "exited with code " .. res.code
  end
  return vim.split(res.stdout, "\n")[1]
end

function M.check(entries)
  local results = {}
  for _, entry in ipairs(entries or M.entries) do
    local path, source = M.find(entry.name)
    local result = { entry = entry, name = entry.name, path = path, source = source }
    if not path then
      result.status = "missing"
    else
      local ver, err = version(path)
      if ver then
        result.status = "ok"
        result.version = ver
      else
        result.status = "broken"
        result.error = err
      end
    end
    table.insert(results, result)
  end
  return results
end

function M.describe(result)
  local needed = table.concat(result.entry.needed_by, ", ")
  if result.status == "ok" then
    return ("%s at %s (from %s)"):format(result.version, result.path, result.source)
  elseif result.status == "broken" then
    return ("%s found at %s but will not run (%s). Needed by %s. %s"):format(result.name, result.path, result.error, needed, result.entry.fix)
  end
  return ("%s not found (checked %s, search directories, PATH). Needed by %s. %s"):format(result.name, override_var(result.name), needed, result.entry.fix)
end

function M.startup()
  for _, result in ipairs(M.check()) do
    if result.status == "ok" then
      vim.env.PATH = vim.fn.fnamemodify(result.path, ":h") .. ":" .. vim.env.PATH
    else
      vim.notify(M.describe(result), vim.log.levels.WARN)
    end
  end
end

return M
