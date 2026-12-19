-- Run from the repository root: nvim --headless -u NONE -l tests/rex_floating_terminals.lua
local real_rex = rex
local actions, bindings, calls = {}, {}, {}
local blocks, process, failure
rex = {
  action = function(action) actions[action.name] = action end,
  bind = function(key, action) bindings[key] = action end,
  mode = function() end,
  bindings = function() return {} end, -- Lock forwarding is covered in rex_locked.lua.
  block = { call = function(creator, method, args)
    assert(creator == "com.superlogical.terminal" and method == "process")
    assert(args.session_id == "session" and args.block_id == "source")
    return process
  end },
  call = function(method, args)
    calls[#calls + 1] = { method = method, args = args }
    if method == "session.list_blocks" then return { blocks = blocks } end
    assert(method == "session.new_layer")
    if failure then return nil, failure end
    return { layer_id = "floating" }
  end,
}
dofile("private_dot_config/rex/init.lua")
assert(bindings["ctrl+b>f"] == "scratch_terminal")
assert(bindings["herdr_help/f"] == "scratch_terminal")
assert(bindings["ctrl+b>alt+g"] == "floating_lazygit")
assert(bindings["herdr_help/alt+g"] == "floating_lazygit")
assert(bindings["ctrl+b>alt+h"] == "floating_hunk")
assert(bindings["herdr_help/alt+h"] == "floating_hunk")
blocks = {
  { block_id = "other", window_id = "other-window" },
  { block_id = "source", window_id = "source-window", creator_name = "com.superlogical.terminal" },
}
process = { foreground = { cwd = "/project with spaces" }, child = { cwd = "/fallback" } }
local function run(name, ctx)
  calls = {}
  return actions[name].run(ctx or { session_id = "session", block_id = "source" })
end
for _, name in ipairs({ "scratch_terminal", "floating_lazygit", "floating_hunk" }) do
  assert(run(name).layer_id == "floating")
  local layer = calls[2].args
  assert(layer.session_id == "session" and layer.window_id == "source-window" and layer.focus)
  local block = layer.layout.block
  assert(block.flavor == "com.superlogical.terminal.shell")
  assert(block.options.cwd == "/project with spaces")
  if name == "scratch_terminal" then
    assert(block.label == "Scratch" and block.options.command == nil)
    assert(layer.bounds[1] == 0.1 and layer.bounds[2] == 0.1)
    assert(layer.bounds[3] == 0.8 and layer.bounds[4] == 0.8)
  else
    if name == "floating_hunk" then
      assert(block.label == "Hunk Diff")
      assert(#block.options.command == 2)
      assert(block.options.command[1] == "hunk" and block.options.command[2] == "diff")
    else
      assert(block.label == "Lazygit" and block.options.command[1] == "lazygit")
    end
    assert(layer.bounds[1] == 0.025 and layer.bounds[2] == 0.025)
    assert(layer.bounds[3] == 0.95 and layer.bounds[4] == 0.95)
  end
  assert(not pcall(run, name, {}))
  assert(#calls == 0)
end
process.foreground = nil
run("scratch_terminal")
assert(calls[2].args.layout.block.options.cwd == "/fallback")
process = {}
assert(not pcall(run, "floating_lazygit"))
assert(#calls == 1)
process = { child = { cwd = "/project" } }
blocks[2].creator_name = "not-a-terminal"
assert(not pcall(run, "scratch_terminal"))
assert(#calls == 1)
blocks[2].creator_name = "com.superlogical.terminal"
blocks[2].window_id = nil
assert(not pcall(run, "scratch_terminal"))
assert(#calls == 1)
blocks[2].window_id = "source-window"
failure = "Layer creation failed"
local ok, err = pcall(run, "floating_lazygit")
assert(not ok and tostring(err):find(failure, 1, true))
rex = real_rex
print("PASS: scratch, Lazygit, and Hunk bindings, floating layouts, source cwd, invalid panes, API errors")
