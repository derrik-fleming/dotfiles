-- Run from the repository root: rex do ./tests/rex_locked.lua
-- Checks configuration wiring; physical keys still require the terminal probe.
local real_rex = rex
local modes, bindings, recorded = {}, {}, {}
rex = {
  action = function() end,
  mode = function(name, options) modes[name] = options end,
  bind = function(key, action, args)
    bindings[key] = { action = action, args = args }
    local mode, chord = key:match("^([a-z0-9_-]+)/(.+)$")
    recorded[#recorded + 1] = { mode = mode, key = chord or key }
  end,
  bindings = function()
    local snapshot = {}
    for i, binding in ipairs(recorded) do snapshot[i] = binding end
    return snapshot
  end,
}
dofile("private_dot_config/rex/init.lua")
assert(modes.locked and modes.locked.exclusive == false,
  "locked must allow ordinary terminal input")
local function forwards(key)
  local binding = bindings["locked/" .. key]
  assert(binding and binding.action == "pane.send_key", "must forward " .. key)
  assert(binding.args.key == key, "must preserve " .. key)
end
local checked = {}
for _, binding in ipairs(recorded) do
  if not binding.mode then
    local key = binding.key:match("^[^>]+")
    if key ~= "ctrl+g" then
      forwards(key)
      checked[key] = true
    end
  end
end
assert(checked["ctrl+s"] and checked["ctrl+b"] and checked["alt+n"])
forwards("escape")
assert(not bindings["locked/ctrl+b>x"], "forward the prefix, not its sequences")
assert(bindings["locked/ctrl+g"].action == "client.mode.exit_all")
assert(bindings["ctrl+g"].args.name == "locked")
assert(bindings["ctrl+s"].args.name == "scroll", "preserve normal-mode shortcuts")
assert(bindings["ctrl+b>x"].action == "pane.close")
rex = real_rex
print("PASS: locked forwards configured global chords, prefixes, and Escape; Ctrl-G unlocks")
