local cmd = require("cmd")
local strings = require("strings")

local function is_windows()
  return package.config:sub(1, 1) == "\\"
end

local function shell_quote(value)
  local str = tostring(value)
  if is_windows() then
    str = str:gsub('"', '\\"')
    return '"' .. str .. '"'
  end
  str = str:gsub("'", "'\"'\"'")
  return "'" .. str .. "'"
end

local function chomp(value)
  if value == nil then
    return ""
  end
  return (value:gsub("\r?\n$", ""))
end

local function command_prefix(options)
  local bao = shell_quote(options.bao_bin or "bao")
  if options.addr ~= nil and options.addr ~= "" then
    return "BAO_ADDR=" .. shell_quote(options.addr) .. " " .. bao
  end
  return bao
end

local function token_valid(prefix)
  local ok = pcall(function()
    cmd.exec(prefix .. " token lookup >/dev/null 2>&1")
  end)
  return ok
end

local function login(prefix, options)
  local method = options.login_method or "oidc"
  local role = options.login_role
  if role == nil or role == "" then
    return false
  end

  local command = prefix
    .. " login -method="
    .. shell_quote(method)
  if options.login_path ~= nil and options.login_path ~= "" then
    command = command .. " -path=" .. shell_quote(options.login_path)
  end
  command = command .. " role=" .. shell_quote(role)
  local status
  if cmd.stream then
    -- mise captures stdout while evaluating shell hooks; keep the interactive
    -- login output on stderr so it cannot be interpreted as shell code.
    status = cmd.stream(command .. " 1>&2")
  else
    cmd.exec(command .. " 2>&1")
    status = 0
  end
  if status ~= 0 then
    error("OpenBao login failed with status " .. tostring(status))
  end
  return true
end

local function parse_ref(value, default_mount)
  if type(value) == "table" then
    if value.path == nil or value.field == nil then
      error("OpenBao environment reference table requires 'path' and 'field'")
    end
    return {
      mount = value.mount or default_mount,
      path = tostring(value.path),
      field = tostring(value.field),
    }
  end

  if type(value) == "string" and strings.has_prefix(value, "bao://") then
    local ref = value:sub(7)
    local hash = ref:find("#", 1, true)
    if hash == nil then
      error("OpenBao reference must look like bao://<path>#<field>: " .. value)
    end
    return {
      mount = default_mount,
      path = ref:sub(1, hash - 1),
      field = ref:sub(hash + 1),
    }
  end

  return nil
end

local function resolve_var(prefix, options, value)
  local ref = parse_ref(value, options.mount or "secret")
  if ref == nil then
    if type(value) == "string" then
      return value
    end
    return tostring(value)
  end

  local command = prefix
    .. " kv get -mount="
    .. shell_quote(ref.mount)
    .. " -field="
    .. shell_quote(ref.field)
    .. " "
    .. shell_quote(ref.path)
  return chomp(cmd.exec(command))
end

function PLUGIN:MiseEnv(ctx)
  local options = ctx.options or {}
  local vars = options.vars
  local has_vars = type(vars) == "table" and next(vars) ~= nil
  local prefix = command_prefix(options)

  if (has_vars or options.login_role ~= nil) and not token_valid(prefix) then
    if not login(prefix, options) then
      if options.optional == true then
        return {}
      end
      error("OpenBao token is unavailable; run 'bao login' or set login_role")
    end
  end

  local env_entries = {}
  if has_vars then
    for key, value in pairs(vars) do
      env_entries[#env_entries + 1] = {
        key = key,
        value = resolve_var(prefix, options, value),
      }
    end
  end

  if options.cache == nil or options.cache == true then
    return {
      cacheable = true,
      env = env_entries,
    }
  end

  return env_entries
end
