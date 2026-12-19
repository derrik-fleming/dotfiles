-- Run from the repository root: nvim --headless -u NONE -l tests/rex_scrollback.lua
local real_rex = rex
local actions, bindings, calls = {}, {}, {}
local blocks, failure
rex = {
  action = function(action) actions[action.name] = action end,
  bind = function(key, action) bindings[key] = action end,
  mode = function() end,
  bindings = function() return {} end, -- Lock forwarding is covered in rex_locked.lua.
  call = function(method, args)
    calls[#calls + 1] = { method = method, args = args }
    if method == "session.list_blocks" then return { blocks = blocks } end
    assert(method == "session.new_layer")
    if failure then return nil, failure end
    return { layer_id = "viewer", block_ids = { "viewer-block" } }
  end,
}
dofile("private_dot_config/rex/init.lua")
assert(bindings["ctrl+b>/"] == "view_scrollback")
assert(bindings["herdr_help//"] == "view_scrollback")
blocks = {
  { block_id = "other", window_id = "other-window", creator_name = "com.superlogical.terminal" },
  { block_id = "source", window_id = "source-window", creator_name = "com.superlogical.terminal" },
}
local function run(ctx)
  calls = {}
  return actions.view_scrollback.run(ctx or { session_id = "session", block_id = "source" }, {})
end
assert(run().layer_id == "viewer")
assert(calls[1].args.session_id == "session")
local layer = calls[2].args
assert(layer.session_id == "session" and layer.window_id == "source-window")
assert(layer.focus and layer.bounds[1] == 0.05 and layer.bounds[3] == 0.9)
local block = layer.layout.block
assert(block.flavor == "com.superlogical.terminal.shell" and block.label == "Scrollback")
local data = os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")
assert(block.options.path_prepend[1] == data .. "/bob/nvim-bin")
local command = block.options.command
local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
assert(command[1] == "/bin/sh" and command[2] == config .. "/rex/scrollback.sh")
assert(command[3] == "session" and command[4] == "source")
assert(not pcall(run, {}))
assert(#calls == 0)
local function rejected()
  local ok = pcall(run)
  assert(not ok)
  assert(#calls == 1)
end
blocks[2].creator_name = "not-a-terminal"
rejected()
blocks[2].creator_name = "com.superlogical.terminal"
blocks[2].window_id = nil
rejected()
blocks = {}
rejected()
blocks = { { block_id = "source", window_id = "window", creator_name = "com.superlogical.terminal" } }
failure = "Layer creation failed"
local ok, err = pcall(run)
assert(not ok and tostring(err):find(failure, 1, true))
rex = real_rex
print("PASS: scrollback bindings, source targeting, floating layout, invalid panes, API errors")
