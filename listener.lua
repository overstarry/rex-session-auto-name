-- Session Auto Name
-- Renames new Rex sessions to the name of their primary terminal's directory.
--
--   rex do listener.lua --all
--
-- Settings live in ~/.config/rex/session-auto-name.lua and return a table.
-- See session-auto-name.example.lua for every option.

local DEFAULTS = {
  enabled = true,
  prefix = "",
  max_length = 48,
  keep_manual = true,
  only_generated = true,
  debounce_ms = 300,
  ignore = {},
  debug = false,
}

local TERMINAL = "com.superlogical.terminal"

-- Words Rex uses for server-generated session labels. Used to tell a default
-- label apart from one a person passed to `rex new LABEL`.
local GENERATED_WORDS = {}
for word in ("bold calm dawn cove dune mesa moor pine reef isle vale " ..
  "tiled amber brave crisp dusty eager lunar misty solar still tidal wispy " ..
  "atoll basin brook cedar cliff ember fjord glade ridge river shoal spire bluff creek delta marsh oasis " ..
  "cosmic fading floral gentle hidden lively silent sunlit " ..
  "canyon forest hollow lagoon meadow sierra steppe summit tundra valley willow alcove grotto quarry strait " ..
  "humming morning rolling harbour orchard prairie thicket narrows savanna terrace " ..
  "sparkling wandering"):gmatch("%S+") do
  GENERATED_WORDS[word] = true
end

local function is_generated_label(label)
  local a, b = label:match("^([a-z]+)%-([a-z]+)$")
  return a ~= nil and GENERATED_WORDS[a] == true and GENERATED_WORDS[b] == true
end

local function log(cfg, message)
  if cfg and cfg.debug then
    rex.log("info", "[session-auto-name] " .. message)
  end
end

local function load_config()
  local home = os.getenv("HOME")
  if not home or home == "" then return {} end
  local path = home .. "/.config/rex/session-auto-name.lua"
  local file = io.open(path, "r")
  if not file then return {} end
  local source = file:read("*a")
  file:close()

  local chunk, err = loadstring(source, "@" .. path)
  if not chunk then
    rex.log("warn", "[session-auto-name] config error: " .. tostring(err))
    return {}
  end
  local ok, result = pcall(chunk)
  if not ok or type(result) ~= "table" then
    rex.log("warn", "[session-auto-name] config must return a table")
    return {}
  end
  return result
end

local function merge_config(user)
  local cfg = {}
  for key, value in pairs(DEFAULTS) do
    cfg[key] = value
  end
  for key, value in pairs(user or {}) do
    if DEFAULTS[key] ~= nil then
      cfg[key] = value
    end
  end
  if type(cfg.prefix) ~= "string" then cfg.prefix = DEFAULTS.prefix end
  if type(cfg.max_length) ~= "number" or cfg.max_length < 1 then
    cfg.max_length = DEFAULTS.max_length
  end
  if type(cfg.debounce_ms) ~= "number" or cfg.debounce_ms < 0 then
    cfg.debounce_ms = DEFAULTS.debounce_ms
  end
  if type(cfg.ignore) ~= "table" then cfg.ignore = {} end
  return cfg
end

-- Turns file://hostname/Users/me/src into /Users/me/src, and Windows
-- file:///C:/Users/me/src into C:/Users/me/src.
local function decode_pwd(url)
  if type(url) ~= "string" or url == "" then return nil end
  local path = url
  if path:sub(1, 7) == "file://" then
    path = path:sub(8)
    if not path:match("^%a:[/\\]") then
      local slash = path:find("/", 1, true)
      if not slash then return nil end
      path = path:sub(slash)
    end
    path = path:gsub("%%(%x%x)", function(hex)
      return string.char(tonumber(hex, 16))
    end)
    -- file:///C:/dir arrives as /C:/dir.
    if path:match("^/%a:[/\\]") then
      path = path:sub(2)
    end
  end
  return path
end

local function dir_name(path)
  if type(path) ~= "string" or path == "" then return nil end
  local trimmed = path:gsub("[\\/]+$", "")
  if trimmed == "" then return nil end
  local name = trimmed:match("([^\\/]+)$")
  if not name or name == "" then return nil end
  name = name:gsub("[%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return nil end
  return name
end

-- Cut s to at most max_bytes without splitting a UTF-8 character.
local function truncate_utf8(s, max_bytes)
  if #s <= max_bytes then return s end
  local cut = max_bytes
  while cut > 0 do
    local b = s:byte(cut + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end
    cut = cut - 1
  end
  return s:sub(1, cut)
end

local function candidate_from_cwd(cfg, path)
  local name = dir_name(path)
  if not name then return nil end
  for _, pattern in ipairs(cfg.ignore) do
    if type(pattern) == "string" and name:match(pattern) then
      return nil
    end
  end
  local room = cfg.max_length - #cfg.prefix
  if room < 1 then room = 1 end
  name = truncate_utf8(name, room)
  if name == "" then return nil end
  return cfg.prefix .. name
end

local function find_primary_block(session_id)
  local view, err = rex.session.view{ session_id = session_id }
  if not view then
    rex.log("warn", "[session-auto-name] session.view failed: " .. tostring(err))
    return nil
  end
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == TERMINAL then
          return block.block_id
        end
      end
    end
  end
  return nil
end

local function cancel_timer(state)
  if state.timer then
    state.timer:cancel()
    state.timer = nil
  end
end

local function main()
  local cfg = merge_config(load_config())
  if not cfg.enabled then
    log(cfg, "disabled by config")
    return
  end

  local sessions = {}

  local function apply(session_id)
    local state = sessions[session_id]
    if not state then return end
    local candidate = state.pending
    state.pending = nil
    if not candidate then return end

    local view, err = rex.session.view{ session_id = session_id }
    if not view then
      log(cfg, "session.view failed: " .. tostring(err))
      return
    end

    local current = view.label or ""
    if cfg.keep_manual and not state.manual then
      if current ~= state.default_label and current ~= state.last_auto_label then
        state.manual = true
        log(cfg, "kept manual label for " .. session_id .. ": " .. current)
        return
      end
    end
    if cfg.keep_manual and state.manual then return end

    if current == candidate then
      state.last_auto_label = candidate
      return
    end

    local result, set_err = rex.session.set_label{
      session_id = session_id,
      label = candidate,
    }
    if not result then
      rex.log("warn", "[session-auto-name] set_label failed: " .. tostring(set_err))
      return
    end
    state.last_auto_label = candidate
    log(cfg, "renamed " .. session_id .. " to " .. candidate)
  end

  local function schedule(session_id, candidate)
    local state = sessions[session_id]
    if not state or not candidate then return end
    if cfg.keep_manual and state.manual then return end
    if state.last_auto_label == candidate then return end
    state.pending = candidate
    cancel_timer(state)
    state.timer = rex.after(cfg.debounce_ms / 1000, function()
      state.timer = nil
      apply(session_id)
    end)
  end

  rex.on("session_created", function(ctx, ev)
    local session = ev.session
    if not session or not session.session_id then return end
    local default_label = session.label or ""
    if cfg.only_generated and not is_generated_label(default_label) then
      log(cfg, "skipping labeled session " .. session.session_id .. ": " .. default_label)
      return
    end
    local state = {
      default_label = default_label,
      last_auto_label = nil,
      manual = false,
      pending = nil,
      timer = nil,
    }
    sessions[session.session_id] = state
    state.primary_block = find_primary_block(session.session_id)
    log(cfg, "tracking " .. session.session_id .. " default " .. state.default_label)
  end)

  rex.on("block_created", function(ctx, ev)
    local state = sessions[ctx.session_id]
    if not state or state.primary_block then return end
    if ev.creator_name == TERMINAL then
      state.primary_block = ctx.block_id
    end
  end)

  rex.on("session_destroyed", function(ctx, ev)
    local session_id = ev.session_id or ctx.session_id
    local state = sessions[session_id]
    if not state then return end
    cancel_timer(state)
    sessions[session_id] = nil
    log(cfg, "stopped tracking " .. tostring(session_id))
  end)

  rex.on("session_label_changed", function(ctx, ev)
    local state = sessions[ctx.session_id]
    if not state or not cfg.keep_manual then return end
    local label = ev.label or ""
    if label == state.default_label then
      state.manual = false
    elseif label ~= state.last_auto_label then
      state.manual = true
      cancel_timer(state)
      state.pending = nil
      log(cfg, "manual label for " .. ctx.session_id .. ": " .. label)
    end
  end)

  rex.on("terminal.pwd_changed", function(ctx, ev)
    local state = sessions[ctx.session_id]
    if not state then return end
    if not state.primary_block then state.primary_block = ctx.block_id end
    if state.primary_block ~= ctx.block_id then return end
    schedule(ctx.session_id, candidate_from_cwd(cfg, decode_pwd(ev.pwd)))
  end)

  -- Shells that do not report OSC 7 still expose the foreground process's
  -- cwd when Rex notices the shell's working directory changed.
  rex.on("terminal.process_changed", function(ctx, ev)
    local state = sessions[ctx.session_id]
    if not state then return end
    if not state.primary_block then state.primary_block = ctx.block_id end
    if state.primary_block ~= ctx.block_id then return end
    local cwd = ev.foreground and ev.foreground.cwd
    schedule(ctx.session_id, candidate_from_cwd(cfg, cwd))
  end)

  log(cfg, "listening")
end

main()
