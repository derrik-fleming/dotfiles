-- Run from the repository root: rex do ./tests/rex_session_goto.lua
local real_rex = rex
local actions, bindings, queued = {}, {}, {}
local sessions
rex = {
  action = function(action) actions[action.name] = action end,
  bind = function(key, action, args) bindings[key] = { action = action, args = args } end,
  mode = function() end,
  bindings = function() return {} end, -- Lock forwarding is covered in rex_locked.lua.
  call = function(method)
    assert(method == "session.list")
    return { sessions = sessions }
  end,
  client = { queue = function(action, args)
    queued[#queued + 1] = { action = action, args = args }
  end },
}
dofile("private_dot_config/rex/init.lua")
assert(bindings["ctrl+b>w"] == nil and bindings["herdr_help/w"] == nil)
assert(bindings["ctrl+b>g"].action == "session.switch")
assert(bindings["herdr_help/g"].action == "session.switch")

for index = 1, 9 do
  for _, prefix in ipairs({ "ctrl+b>", "herdr_help/" }) do
    local binding = bindings[prefix .. "shift+" .. index]
    assert(binding.action == "session_goto" and binding.args.index == index)
    local tab = bindings[prefix .. index]
    assert(tab.action == "tab_goto" and tab.args.index == index)
  end
end

local function check(index, expected)
  queued = {}
  actions.session_goto.run({}, { index = index })
  if expected then
    assert(#queued == 1 and queued[1].action == "session.select")
    assert(queued[1].args.session_id == expected)
  else
    assert(#queued == 0)
  end
end

sessions = {}
for index = 1, 9 do
  sessions[index] = { session_id = "session-" .. index }
end
for index = 1, 9 do check(index, "session-" .. index) end
check(10, nil)
check(0, nil)
check(-1, nil)
-- Respect server/sidebar order rather than sorting names or IDs.
sessions = { { session_id = "z" }, { session_id = "a" } }
check(1, "z")
check(2, "a")
sessions[1], sessions[2] = sessions[2], sessions[1]
check(1, "a")
check(2, "z")
check(3, nil)
sessions = {}
check(1, nil)
sessions = nil
check(1, nil)

rex = real_rex
print("PASS: indexed session selection, server ordering, missing sessions, help bindings, preserved tab shortcuts")
