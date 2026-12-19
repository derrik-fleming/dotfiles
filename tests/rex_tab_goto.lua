-- Run from the repository root: rex do ./tests/rex_tab_goto.lua
local real_rex = rex
local actions, bindings, queued = {}, {}, {}
local windows, requested_session
rex = {
  action = function(action) actions[action.name] = action end,
  bind = function(key, action, args) bindings[key] = { action = action, args = args } end,
  mode = function() end,
  bindings = function() return {} end, -- Lock forwarding is covered in rex_locked.lua.
  call = function(method, args)
    assert(method == "session.view")
    requested_session = args.session_id
    return { windows = windows[args.session_id] }
  end,
  client = { queue = function(action, args)
    queued[#queued + 1] = { action = action, args = args }
  end },
}
dofile("private_dot_config/rex/init.lua")
for index = 1, 9 do
  for _, prefix in ipairs({ "ctrl+b>", "herdr_help/", "tab/" }) do
    local binding = bindings[prefix .. index]
    assert(binding.action == "tab_goto" and binding.args.index == index)
  end
end

local function check(session, index, expected)
  queued, requested_session = {}, nil
  actions.tab_goto.run({ session_id = session }, { index = index })
  assert(requested_session == session)
  if expected then
    assert(#queued == 2 and queued[1].action == "session.select")
    assert(queued[1].args.session_id == session and queued[1].args.window_id == expected)
  else
    assert(#queued == 1)
  end
  assert(queued[#queued].action == "client.mode.exit_all")
end

windows = { first = { { window_id = "first-tab" } }, second = {} }
for index = 1, 9 do
  windows.second[index] = { window_id = "second-tab-" .. index }
end
check("first", 1, "first-tab")
for index = 1, 9 do check("second", index, "second-tab-" .. index) end
check("first", 2, nil) -- Never fall through to a tab in another session.
check("second", 10, nil)
windows.second[1], windows.second[2] = windows.second[2], windows.second[1]
check("second", 1, "second-tab-2") -- Respect the session's current tab order.
check("second", 2, "second-tab-1")
windows.second = {}
check("second", 1, nil)
windows.second = nil
check("second", 1, nil)
rex = real_rex
print("PASS: session-local tab indices, all numbered bindings, reordered tabs, missing tabs, mode exit")
