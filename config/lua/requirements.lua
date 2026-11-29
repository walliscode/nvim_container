local M = {}

M.entries = {
  {
    kind = "executable",
    name = "git",
    fix = "Bundle git in the Dockerfile, or set GIT_BINARY_PATH to a full path of a runnable git.",
    needed_by = { "gitsigns.nvim" },
  },
  { kind = "plugin", name = "plenary.nvim", module = "plenary.path", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "nvim-lspconfig", module = "lspconfig", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "nvim-cmp", module = "cmp", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "nvim-treesitter", module = "nvim-treesitter", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "telescope.nvim", module = "telescope", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "gitsigns.nvim", module = "gitsigns", fix = "Rebuild the image with the vendored plugins." },
}

local function override_var(name)
  return (name:upper():gsub("-", "_")) .. "_BINARY_PATH"
end

local function join(dirs, name)
  return vim.tbl_map(function(dir) return dir .. "/" .. name end, dirs)
end

function M.find(name)
  local var = override_var(name)
  local override = vim.env[var]
  if override and override ~= "" then
    return {
      path = vim.fn.executable(override) == 1 and override or nil,
      source = "override",
      searched = { var .. "=" .. override },
    }
  end

  local searched = {}
  local groups = {
    { source = "search", paths = join(vim.g.executable_search_dirs or {}, name) },
    { source = "path", paths = join(vim.split(vim.env.PATH or "", ":", { plain = true, trimempty = true }), name) },
  }
  for _, group in ipairs(groups) do
    for _, path in ipairs(group.paths) do
      table.insert(searched, path)
      if vim.fn.executable(path) == 1 then
        return { path = path, source = group.source, searched = searched }
      end
    end
  end
  return { path = nil, source = nil, searched = searched }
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

local function check_executable(entry)
  local found = M.find(entry.name)
  local result = { entry = entry, name = entry.name, path = found.path, source = found.source, searched = found.searched }
  if not found.path then
    result.status = "missing"
    return result
  end
  local ver, err = version(found.path)
  if ver then
    result.status = "ok"
    result.version = ver
  else
    result.status = "broken"
    result.error = err
  end
  return result
end

local function check_plugin(entry)
  local ok, err = pcall(require, entry.module)
  return { entry = entry, name = entry.name, status = ok and "ok" or "missing", error = not ok and tostring(err) or nil }
end

function M.check()
  local results = {}
  for _, entry in ipairs(M.entries) do
    table.insert(results, entry.kind == "plugin" and check_plugin(entry) or check_executable(entry))
  end
  return results
end

local function hint(result)
  local parts = {}
  if result.entry.needed_by then
    table.insert(parts, "Needed by " .. table.concat(result.entry.needed_by, ", ") .. ".")
  end
  table.insert(parts, result.entry.fix)
  return table.concat(parts, " ")
end

local function source_label(result)
  if result.source == "override" then
    return override_var(result.name)
  end
  return result.source == "search" and "search directory" or "PATH"
end

function M.describe(result)
  if result.entry.kind == "plugin" then
    if result.status == "ok" then
      return result.name .. " loaded"
    end
    return ("%s did not load (%s). %s"):format(result.name, result.error, hint(result))
  end

  if result.status == "ok" then
    return ("%s at %s (from %s)"):format(result.version, result.path, source_label(result))
  elseif result.status == "broken" then
    return ("%s found at %s but will not run (%s). %s"):format(result.name, result.path, result.error, hint(result))
  end
  return ("%s not found; searched: %s. %s"):format(result.name, table.concat(result.searched, ", "), hint(result))
end

function M.startup()
  for _, result in ipairs(M.check()) do
    if result.entry.kind == "executable" and result.status == "ok" then
      vim.env.PATH = vim.fn.fnamemodify(result.path, ":h") .. ":" .. vim.env.PATH
    elseif result.status ~= "ok" then
      vim.notify(M.describe(result), vim.log.levels.WARN)
    end
  end
end

return M
