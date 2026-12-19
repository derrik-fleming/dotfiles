-- Run from the repository root: rex do ./tests/rex_latest_blocked.lua
local real_rex = rex
local actions, bindings = {}, {}
local records, focused, selected
rex = {
  action = function(action) actions[action.name] = action end,
  bind = function(key, action) bindings[key] = action end,
  mode = function() end,
  bindings = function() return {} end, -- Lock forwarding is covered in rex_locked.lua.
  call = function(method, args)
    if method == "session.list" then
      return { sessions = { { session_id = "one" }, { session_id = "two" },
        { session_id = "three" }, { session_id = "four" } } }
    elseif method == "session.attach" then
      return {}
    elseif method == "session.list_blocks" then
      return { blocks = {
        { block_id = args.session_id, window_id = "window-" .. args.session_id,
          creator_name = "com.superlogical.terminal", placement = "placed" },
        { block_id = "detached", creator_name = "com.superlogical.terminal", placement = "detached" },
      } }
    elseif method == "session.focus_block" then
      focused = args
      return {}
    end
    error("Unexpected method: " .. method)
  end,
  block = { call = function(creator, method, args)
    assert(creator == "com.superlogical.terminal" and method == "program_status")
    assert(args.block_id ~= "detached")
    return { records = records[args.block_id] or {} }
  end },
  client = { queue = function(name, args)
    assert(name == "session.select")
    selected = args
  end },
}
dofile("private_dot_config/rex/init.lua")
assert(bindings["ctrl+b>o"] == "jump_latest_blocked")
local function check(first, second, expected)
  records = { one = first, two = second }
  focused, selected = nil, nil
  actions.jump_latest_blocked.run({}, {})
  if expected then
    assert(focused and focused.block_id == expected)
    assert(selected.session_id == expected and selected.window_id == "window-" .. expected)
  else
    assert(focused == nil and selected == nil)
  end
end
local function record(state, time)
  return { state = state, updated_at = time }
end
local older = record("blocked", "2026-11-04T10:00:00.1-05:00")
local newer = record("blocked", "2026-11-04T10:00:00.12-05:00")
check({}, {}, nil)
check({ older }, { newer }, "two")
check({ newer }, { older }, "one")
check({ older }, { record("working", "2026-11-04T11:00:00-05:00") }, "one")
local done = record("done", "2026-11-04T16:00:00Z")
local later_done = record("done", "2026-11-04T17:00:00Z")
check({ done }, {}, "one")
check({ done }, { later_done }, "two")
check({ later_done }, { done }, "one")
check({ older }, { later_done }, "one")
check({ later_done }, { older }, "two")
check({ record("idle", "2026-11-04T11:00:00Z") }, {}, nil)
check({ record("error", "2026-11-04T11:00:00Z") }, {}, nil)
check({ record("working", "2026-11-04T11:00:00Z"), older }, {}, "one")
check({ newer }, { record("blocked", "2026-11-04T15:00:00.2Z") }, "two")
check({ record("blocked", "2026-11-04T11:00:00+01:00") }, { older }, "two")
-- Reproduce repeated key presses using the pane focused by the last press.
records = { one = { older }, two = { newer }, three = { done }, four = { later_done } }
local current
local function advance(expected)
  focused, selected = nil, nil
  actions.jump_latest_blocked.run({ block_id = current, session_id = current }, {})
  assert(focused and focused.block_id == expected,
    "Expected " .. expected .. " after " .. tostring(current))
  assert(selected.session_id == expected)
  current = expected
end
advance("two")
advance("one")
advance("four")
advance("three")
advance("two") -- Wrap across the full list, not just the two newest panes.
records.one = { record("working", "2026-11-04T18:00:00Z") }
advance("four") -- A resumed agent drops out.
records.four = { done, later_done } -- Multiple records must not duplicate a pane.
advance("three")
advance("two")
records.two = {}
advance("four") -- Current pane is no longer eligible: start at the top.
records = { one = { done }, two = { later_done } }
current = nil
advance("two")
advance("one")
advance("two")
records = { one = { done }, two = { done } }
current = nil
advance("one") -- Equal timestamps have deterministic pane-ID ordering.
advance("two")
records = { two = { done } }
advance("two") -- One eligible pane wraps to itself.
rex = real_rex
print("PASS: selection, timestamps, four-pane cycling, wrapping, resumed agents, deduplication, stable ties, done-only cycling")
