-- Start-up checks for required executables and plugins.
-- Lua note: `local M = {}` makes a table to hold this module's public functions.
-- Everything written as `M.something` is available to other files via require().
local M = {}

-- The requirements table. Each entry is a Lua table ({ key = value, ... }).
-- kind decides how the entry is checked: "executable" runs a binary, "plugin" loads a Lua module.
M.entries = {
  {
    kind = "executable",
    name = "git",
    fix = "Bundle git in the Dockerfile, or set GIT_BINARY_PATH to a full path of a runnable git.",
    needed_by = { "gitsigns.nvim" },
  },
  {
    kind = "executable",
    name = "clangd",
    fix = "Mount clangd into the container and set CLANGD_BINARY_PATH to its full path, or put it in a search directory.",
    needed_by = { "nvim-lspconfig" },
  },
  { kind = "plugin", name = "plenary.nvim", module = "plenary.path", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "nvim-lspconfig", module = "lspconfig", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "nvim-cmp", module = "cmp", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "nvim-treesitter", module = "nvim-treesitter", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "telescope.nvim", module = "telescope", fix = "Rebuild the image with the vendored plugins." },
  { kind = "plugin", name = "gitsigns.nvim", module = "gitsigns", fix = "Rebuild the image with the vendored plugins." },
}

-- `local function` is private to this file. This turns "rg" into "RG_BINARY_PATH".
-- `name:upper()` is a method call: it passes name in as the first argument.
-- The extra brackets around the gsub result keep only its first return value.
local function override_var(name)
  return (name:upper():gsub("-", "_")) .. "_BINARY_PATH"
end

-- Turns a list of directories and a file name into a list of full paths.
-- vim.tbl_map runs the function on every item and returns a new list.
local function join(dirs, name)
  return vim.tbl_map(function(dir) return dir .. "/" .. name end, dirs)
end

-- Finds one executable. Returns a table with path (nil if missing), source, and searched.
-- The search order is: the override variable, then search directories, then PATH.
function M.find(name)
  local var = override_var(name)
  -- vim.env reads an environment variable. It is nil when the variable is not set.
  local override = vim.env[var]
  -- `and` and `~=` check that the variable is set and not empty.
  if override and override ~= "" then
    -- The override is the only source. If it is not runnable, the result is missing, with no fallback.
    -- `cond and x or y` is Lua's ternary: it gives x when cond is true, otherwise y.
    return {
      path = vim.fn.executable(override) == 1 and override or nil,
      source = "override",
      searched = { var .. "=" .. override },
    }
  end

  -- Tables with [1], [2], ... are lists. ipairs walks them in order.
  local searched = {}
  local groups = {
    { source = "search", paths = join(vim.g.executable_search_dirs or {}, name) },
    -- vim.split cuts PATH at each ":" into a list of directories.
    { source = "path", paths = join(vim.split(vim.env.PATH or "", ":", { plain = true, trimempty = true }), name) },
  }
  for _, group in ipairs(groups) do
    for _, path in ipairs(group.paths) do
      -- Record every path tried, so a missing result can say where it looked.
      table.insert(searched, path)
      -- vim.fn.executable returns 1 when the file exists and can be run.
      if vim.fn.executable(path) == 1 then
        return { path = path, source = group.source, searched = searched }
      end
    end
  end
  return { path = nil, source = nil, searched = searched }
end

-- Runs "<path> --version" and returns its first line. On failure, returns nil and an error message.
local function version(path)
  -- pcall ("protected call") runs the function and returns ok, result, rather than crashing on an error.
  local ok, res = pcall(function()
    -- vim.system starts a process. :wait() blocks until it finishes and returns code, stdout, stderr.
    return vim.system({ path, "--version" }, { text = true }):wait()
  end)
  if not ok then
    -- tostring turns the error value into text.
    return nil, tostring(res)
  end
  if res.code ~= 0 then
    -- `..` joins strings. Lua converts the number res.code to text for us.
    return nil, "exited with code " .. res.code
  end
  -- vim.split(..)[1] takes the first line of the output.
  return vim.split(res.stdout, "\n")[1]
end

-- Checks one executable entry. Status is "missing", "broken" (found but will not run), or "ok".
local function check_executable(entry)
  local found = M.find(entry.name)
  local result = { entry = entry, name = entry.name, path = found.path, source = found.source, searched = found.searched }
  if not found.path then
    result.status = "missing"
    return result
  end
  local ver, err = version(found.path)
  -- `local a, b = f()` takes the two values a function returns.
  if ver then
    result.status = "ok"
    result.version = ver
  else
    result.status = "broken"
    result.error = err
  end
  return result
end

-- Checks one plugin by loading its Lua module. pcall stops a failed require from crashing start-up.
local function check_plugin(entry)
  local ok, err = pcall(require, entry.module)
  return { entry = entry, name = entry.name, status = ok and "ok" or "missing", error = not ok and tostring(err) or nil }
end

-- Checks every entry in the table and returns a list of results.
function M.check()
  local results = {}
  for _, entry in ipairs(M.entries) do
    -- This is the ternary idiom again. It picks which kind of check to run.
    table.insert(results, entry.kind == "plugin" and check_plugin(entry) or check_executable(entry))
  end
  return results
end

-- Builds the "Needed by ... Fix ..." text. The check on needed_by is needed because plugin entries do not have it.
local function hint(result)
  local parts = {}
  if result.entry.needed_by then
    table.insert(parts, "Needed by " .. table.concat(result.entry.needed_by, ", ") .. ".")
  end
  table.insert(parts, result.entry.fix)
  -- table.concat joins a list of strings with a separator. Here the separator is a space.
  return table.concat(parts, " ")
end

-- Says where a found executable came from, for the health report.
local function source_label(result)
  if result.source == "override" then
    return override_var(result.name)
  end
  return result.source == "search" and "search directory" or "PATH"
end

-- Turns a result into the message shown in the notice and in :checkhealth.
-- ("%s"):format(...) fills each %s with the next value, like printf.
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

-- Called from init.lua at start-up. Adds found executables to PATH, and warns about everything else.
function M.startup()
  M.results = M.check()
  for _, result in ipairs(M.results) do
    if result.entry.kind == "executable" and result.status == "ok" then
      -- fnamemodify(path, ":h") gives the directory part of a path. ".." joins it onto PATH.
      vim.env.PATH = vim.fn.fnamemodify(result.path, ":h") .. ":" .. vim.env.PATH
    elseif result.status ~= "ok" then
      -- vim.log.levels.WARN sets the notice's severity.
      vim.notify(M.describe(result), vim.log.levels.WARN)
    end
  end
end

-- True when the named requirement passed at start-up. Features call this to decide whether to run.
-- `M.results or {}` means "use M.results, or an empty list if it is nil". Before startup, nothing is available.
function M.available(name)
  for _, result in ipairs(M.results or {}) do
    if result.name == name then
      return result.status == "ok"
    end
  end
  return false
end

return M
