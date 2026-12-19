-- Migrated explicit zellij bindings and verified Herdr bindings.
-- Rex defaults remain unless a migrated binding replaces one.
rex.action{
  name  = "then_normal",
  title = "Run an action and return to normal mode",
  args  = { action = "string", args = "object?" },
  run   = function(ctx, args)
    rex.client.queue(args.action, args.args or {})
    rex.client.queue("client.mode.exit_all")
  end,
}

rex.action{
  name  = "session_goto",
  title = "Go to Session by Index",
  args  = { index = "integer" },
  run   = function(ctx, args)
    local sessions = assert(rex.call("session.list"))
    local target = (sessions.sessions or {})[args.index]
    if target then
      rex.client.queue("session.select", { session_id = target.session_id })
    end
  end,
}

rex.action{
  name  = "tab_goto",
  title = "Go to Tab in Current Session",
  args  = { index = "integer" },
  run   = function(ctx, args)
    local view = assert(rex.call("session.view", { session_id = ctx.session_id }))
    local target = (view.windows or {})[args.index]
    if target then
      rex.client.queue("session.select", {
        session_id = ctx.session_id, window_id = target.window_id,
      })
    end
    rex.client.queue("client.mode.exit_all")
  end,
}

-- Compare server RFC 3339 timestamps, including fractional seconds and offsets.
local function status_time(value)
  local year, month, day, hour, min, sec, rest = value:match(
    "^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)(.*)$")
  local fraction = tonumber(rest:match("^(%.%d+)") or "0") or 0
  local sign, offset_hour, offset_min = rest:match("([+-])(%d%d):(%d%d)$")
  local offset = sign and (tonumber(offset_hour) * 3600 + tonumber(offset_min) * 60) or 0
  if sign == "-" then offset = -offset end
  -- A fixed local standard-time offset cancels out when comparing timestamps.
  return os.time{ year = tonumber(year), month = tonumber(month), day = tonumber(day),
    hour = tonumber(hour), min = tonumber(min), sec = tonumber(sec), isdst = false }
    - offset + fraction
end

rex.action{
  name  = "jump_latest_blocked",
  title = "Cycle Waiting and Completed Agents",
  run   = function(ctx, args)
    local candidates = {}
    local sessions = assert(rex.call("session.list"))
    for _, session in ipairs(sessions.sessions or {}) do
      local session_id = session.session_id
      local attached = rex.call("session.attach", { session_id = session_id })
      local blocks = attached and rex.call("session.list_blocks", { session_id = session_id })
      for _, block in ipairs(blocks and blocks.blocks or {}) do
        if block.creator_name == "com.superlogical.terminal" and block.placement == "placed" then
          local status = rex.block.call("com.superlogical.terminal", "program_status", {
            session_id = session_id, block_id = block.block_id, args = {},
          })
          local candidate
          for _, record in ipairs(status and status.records or {}) do
            if record.state == "blocked" or record.state == "done" then
              local priority = record.state == "blocked" and 2 or 1
              local updated = status_time(record.updated_at)
              if not candidate or priority > candidate.priority
                or (priority == candidate.priority and updated > candidate.updated) then
                candidate = { session_id = session_id, block_id = block.block_id,
                  window_id = block.window_id, priority = priority, updated = updated }
              end
            end
          end
          if candidate then candidates[#candidates + 1] = candidate end
        end
      end
    end
    if #candidates == 0 then return end
    table.sort(candidates, function(a, b)
      if a.priority ~= b.priority then return a.priority > b.priority end
      if a.updated ~= b.updated then return a.updated > b.updated end
      return a.block_id < b.block_id
    end)
    -- Advance from the focused pane; start at the top when it isn't eligible.
    local target = candidates[1]
    for index, candidate in ipairs(candidates) do
      if candidate.session_id == ctx.session_id and candidate.block_id == ctx.block_id then
        target = candidates[index % #candidates + 1]
        break
      end
    end
    assert(rex.call("session.focus_block", {
      session_id = target.session_id, block_id = target.block_id,
    }))
    rex.client.queue("session.select", {
      session_id = target.session_id, window_id = target.window_id,
    })
  end,
}

rex.action{
  name  = "view_scrollback",
  title = "Search and Copy Scrollback in Neovim",
  run   = function(ctx)
    assert(ctx.session_id and ctx.block_id, "Select a terminal pane first")
    local blocks = assert(rex.call("session.list_blocks", { session_id = ctx.session_id }))
    local source
    for _, block in ipairs(blocks.blocks or {}) do
      if block.block_id == ctx.block_id then source = block; break end
    end
    assert(source and source.creator_name == "com.superlogical.terminal"
      and source.window_id, "Select a placed terminal pane first")
    local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
    return assert(rex.call("session.new_layer", {
      session_id = ctx.session_id, window_id = source.window_id,
      bounds = { 0.05, 0.05, 0.9, 0.9 }, focus = true,
      layout = { block = {
        flavor = "com.superlogical.terminal.shell", label = "Scrollback",
        options = {
          -- Bob's Neovim path is normally added only by interactive .zshrc.
          path_prepend = { (os.getenv("XDG_DATA_HOME") or
            (os.getenv("HOME") .. "/.local/share")) .. "/bob/nvim-bin" },
          command = {
            "/bin/sh", config .. "/rex/scrollback.sh", ctx.session_id, ctx.block_id,
          },
        },
      } },
    }))
  end,
}

local function open_floating_terminal(ctx, label, bounds, command)
  assert(ctx.session_id and ctx.block_id, "Select a terminal pane first")
  local blocks = assert(rex.call("session.list_blocks", { session_id = ctx.session_id }))
  local source
  for _, block in ipairs(blocks.blocks or {}) do
    if block.block_id == ctx.block_id then source = block; break end
  end
  assert(source and source.creator_name == "com.superlogical.terminal"
    and source.window_id, "Select a placed terminal pane first")
  local process = assert(rex.block.call("com.superlogical.terminal", "process", {
    session_id = ctx.session_id, block_id = ctx.block_id, args = {},
  }))
  local cwd = (process.foreground and process.foreground.cwd)
    or (process.child and process.child.cwd)
  assert(cwd and cwd ~= "", "Could not determine the terminal's working directory")
  return assert(rex.call("session.new_layer", {
    session_id = ctx.session_id, window_id = source.window_id,
    bounds = bounds, focus = true,
    layout = { block = {
      flavor = "com.superlogical.terminal.shell", label = label,
      options = { cwd = cwd, command = command },
    } },
  }))
end

rex.action{
  name  = "scratch_terminal",
  title = "Open Scratch Shell",
  run   = function(ctx)
    return open_floating_terminal(ctx, "Scratch", { 0.1, 0.1, 0.8, 0.8 })
  end,
}

rex.action{
  name  = "floating_lazygit",
  title = "Open Floating Lazygit",
  run   = function(ctx)
    return open_floating_terminal(ctx, "Lazygit", { 0.025, 0.025, 0.95, 0.95 }, { "lazygit" })
  end,
}

rex.action{
  name  = "floating_hunk",
  title = "Open Floating Hunk Branch Review",
  run   = function(ctx)
    local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
    return open_floating_terminal(ctx, "Hunk Branch Review", { 0.025, 0.025, 0.95, 0.95 },
      { "/bin/sh", config .. "/rex/hunk-review.sh" })
  end,
}

rex.mode("resize", { exclusive = true })
rex.bind("resize/enter", "client.mode.exit")
rex.bind("resize/escape", "client.mode.exit")
rex.mode("locked", { exclusive = false })
rex.mode("pane", { exclusive = true })
rex.mode("move", { exclusive = true })
rex.mode("tab", { exclusive = true })
rex.mode("scroll", { exclusive = true })
rex.mode("search", { exclusive = true })
rex.mode("entersearch", { exclusive = true })
rex.mode("renametab", { exclusive = true })
rex.mode("renamepane", { exclusive = true })
rex.mode("session", { exclusive = true })
rex.mode("tmux", { exclusive = true })

-- zellij (shared bindings expanded; last source binding for each key wins).
-- ~/.config/zellij/config.kdl:15
rex.bind("locked/ctrl+g", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:18
rex.bind("resize/ctrl+n", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:19
rex.bind("resize/h", "pane.resize", { direction = "left" })
-- ~/.config/zellij/config.kdl:20
rex.bind("resize/j", "pane.resize", { direction = "down" })
-- ~/.config/zellij/config.kdl:21
rex.bind("resize/k", "pane.resize", { direction = "up" })
-- ~/.config/zellij/config.kdl:22
rex.bind("resize/l", "pane.resize", { direction = "right" })
-- ~/.config/zellij/config.kdl:23
rex.bind("resize/shift+h", "pane.resize", { direction = "left", amount = -1 })
-- ~/.config/zellij/config.kdl:24
rex.bind("resize/shift+j", "pane.resize", { direction = "down", amount = -1 })
-- ~/.config/zellij/config.kdl:25
rex.bind("resize/shift+k", "pane.resize", { direction = "up", amount = -1 })
-- ~/.config/zellij/config.kdl:26
rex.bind("resize/shift+l", "pane.resize", { direction = "right", amount = -1 })
-- ~/.config/zellij/config.kdl:31
rex.bind("pane/ctrl+p", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:32
rex.bind("pane/h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:32
rex.bind("pane/left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:33
rex.bind("pane/l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:33
rex.bind("pane/right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:34
rex.bind("pane/j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:34
rex.bind("pane/down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:35
rex.bind("pane/k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:35
rex.bind("pane/up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:38
rex.bind("pane/n", "then_normal", { action = "pane.split", args = { direction = "auto" } })
-- ~/.config/zellij/config.kdl:39
rex.bind("pane/d", "then_normal", { action = "pane.split", args = { direction = "down" } })
-- ~/.config/zellij/config.kdl:40
rex.bind("pane/r", "then_normal", { action = "pane.split", args = { direction = "right" } })
-- ~/.config/zellij/config.kdl:42
rex.bind("pane/x", "then_normal", { action = "pane.close" })
-- ~/.config/zellij/config.kdl:43
rex.bind("pane/f", "then_normal", { action = "pane.zoom" })
-- ~/.config/zellij/config.kdl:52
rex.bind("move/ctrl+h", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:55
rex.bind("move/h", "pane.move", { direction = "left" })
-- ~/.config/zellij/config.kdl:55
rex.bind("move/left", "pane.move", { direction = "left" })
-- ~/.config/zellij/config.kdl:56
rex.bind("move/j", "pane.move", { direction = "down" })
-- ~/.config/zellij/config.kdl:56
rex.bind("move/down", "pane.move", { direction = "down" })
-- ~/.config/zellij/config.kdl:57
rex.bind("move/k", "pane.move", { direction = "up" })
-- ~/.config/zellij/config.kdl:57
rex.bind("move/up", "pane.move", { direction = "up" })
-- ~/.config/zellij/config.kdl:58
rex.bind("move/l", "pane.move", { direction = "right" })
-- ~/.config/zellij/config.kdl:58
rex.bind("move/right", "pane.move", { direction = "right" })
-- ~/.config/zellij/config.kdl:61
rex.bind("tab/ctrl+t", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:63
rex.bind("tab/h", "client.tab.previous")
-- ~/.config/zellij/config.kdl:63
rex.bind("tab/left", "client.tab.previous")
-- ~/.config/zellij/config.kdl:63
rex.bind("tab/up", "client.tab.previous")
-- ~/.config/zellij/config.kdl:63
rex.bind("tab/k", "client.tab.previous")
-- ~/.config/zellij/config.kdl:64
rex.bind("tab/l", "client.tab.next")
-- ~/.config/zellij/config.kdl:64
rex.bind("tab/right", "client.tab.next")
-- ~/.config/zellij/config.kdl:64
rex.bind("tab/down", "client.tab.next")
-- ~/.config/zellij/config.kdl:64
rex.bind("tab/j", "client.tab.next")
-- ~/.config/zellij/config.kdl:65
rex.bind("tab/n", "then_normal", { action = "client.tab.new" })
-- ~/.config/zellij/config.kdl:66
rex.bind("tab/x", "then_normal", { action = "client.tab.close" })
-- ~/.config/zellij/config.kdl:68
rex.bind("tab/b", "then_normal", { action = "pane.move_to_new_tab" })
-- ~/.config/zellij/config.kdl:71
rex.bind("tab/1", "tab_goto", { index = 1 })
-- ~/.config/zellij/config.kdl:72
rex.bind("tab/2", "tab_goto", { index = 2 })
-- ~/.config/zellij/config.kdl:73
rex.bind("tab/3", "tab_goto", { index = 3 })
-- ~/.config/zellij/config.kdl:74
rex.bind("tab/4", "tab_goto", { index = 4 })
-- ~/.config/zellij/config.kdl:75
rex.bind("tab/5", "tab_goto", { index = 5 })
-- ~/.config/zellij/config.kdl:76
rex.bind("tab/6", "tab_goto", { index = 6 })
-- ~/.config/zellij/config.kdl:77
rex.bind("tab/7", "tab_goto", { index = 7 })
-- ~/.config/zellij/config.kdl:78
rex.bind("tab/8", "tab_goto", { index = 8 })
-- ~/.config/zellij/config.kdl:79
rex.bind("tab/9", "tab_goto", { index = 9 })
-- ~/.config/zellij/config.kdl:83
rex.bind("scroll/ctrl+s", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:93
rex.bind("scroll/[", "client.prompt.previous")
-- ~/.config/zellij/config.kdl:94
rex.bind("scroll/]", "client.prompt.next")
-- ~/.config/zellij/config.kdl:231
rex.bind("search/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:109
rex.bind("search/[", "client.prompt.previous")
-- ~/.config/zellij/config.kdl:110
rex.bind("search/]", "client.prompt.next")
-- ~/.config/zellij/config.kdl:112
rex.bind("search/n", "client.find.next")
-- ~/.config/zellij/config.kdl:113
rex.bind("search/p", "client.find.previous")
-- ~/.config/zellij/config.kdl:119
rex.bind("entersearch/ctrl+c", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:222
rex.bind("entersearch/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("entersearch/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:123
rex.bind("renametab/ctrl+c", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("renametab/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:127
rex.bind("renamepane/ctrl+c", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("renamepane/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:131
rex.bind("session/ctrl+o", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:231
rex.bind("session/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:136
rex.bind("session/f", "then_normal", { action = "client.window.fullscreen.toggle" })
-- ~/.config/zellij/config.kdl:181
rex.bind("tmux/[", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:182
rex.bind("tmux/ctrl+b", "then_normal", { action = "pane.send_key", args = { key = "ctrl+b" } })
-- ~/.config/zellij/config.kdl:183
rex.bind("tmux/shift+'", "then_normal", { action = "pane.split", args = { direction = "down" } })
-- ~/.config/zellij/config.kdl:184
rex.bind("tmux/shift+5", "then_normal", { action = "pane.split", args = { direction = "right" } })
-- ~/.config/zellij/config.kdl:185
rex.bind("tmux/z", "then_normal", { action = "pane.zoom" })
-- ~/.config/zellij/config.kdl:186
rex.bind("tmux/c", "then_normal", { action = "client.tab.new" })
-- ~/.config/zellij/config.kdl:187
rex.bind("tmux/,", "client.mode.enter", { name = "renametab" })
-- ~/.config/zellij/config.kdl:188
rex.bind("tmux/p", "then_normal", { action = "client.tab.previous" })
-- ~/.config/zellij/config.kdl:189
rex.bind("tmux/n", "then_normal", { action = "client.tab.next" })
-- ~/.config/zellij/config.kdl:190
rex.bind("tmux/left", "then_normal", { action = "pane.focus", args = { direction = "left" } })
-- ~/.config/zellij/config.kdl:191
rex.bind("tmux/right", "then_normal", { action = "pane.focus", args = { direction = "right" } })
-- ~/.config/zellij/config.kdl:192
rex.bind("tmux/down", "then_normal", { action = "pane.focus", args = { direction = "down" } })
-- ~/.config/zellij/config.kdl:193
rex.bind("tmux/up", "then_normal", { action = "pane.focus", args = { direction = "up" } })
-- ~/.config/zellij/config.kdl:194
rex.bind("tmux/h", "then_normal", { action = "pane.focus", args = { direction = "left" } })
-- ~/.config/zellij/config.kdl:195
rex.bind("tmux/l", "then_normal", { action = "pane.focus", args = { direction = "right" } })
-- ~/.config/zellij/config.kdl:196
rex.bind("tmux/j", "then_normal", { action = "pane.focus", args = { direction = "down" } })
-- ~/.config/zellij/config.kdl:197
rex.bind("tmux/k", "then_normal", { action = "pane.focus", args = { direction = "up" } })
-- ~/.config/zellij/config.kdl:198
rex.bind("tmux/o", "pane.focus_next")
-- ~/.config/zellij/config.kdl:201
rex.bind("tmux/x", "then_normal", { action = "pane.close" })
-- ~/.config/zellij/config.kdl:204
rex.bind("ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("resize/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("pane/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("move/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("tab/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("scroll/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("search/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("entersearch/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("renametab/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("renamepane/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("session/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:204
rex.bind("tmux/ctrl+g", "client.mode.enter", { name = "locked" })
-- ~/.config/zellij/config.kdl:207
rex.bind("alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("resize/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("pane/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("move/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("tab/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("scroll/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("search/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("entersearch/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("renametab/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("renamepane/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("session/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:207
rex.bind("tmux/alt+n", "pane.split", { direction = "auto" })
-- ~/.config/zellij/config.kdl:208
rex.bind("alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("resize/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("pane/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("move/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("tab/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("scroll/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("search/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("entersearch/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("renametab/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("renamepane/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("session/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:208
rex.bind("tmux/alt+i", "client.tab.move", { direction = "backward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("resize/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("pane/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("move/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("tab/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("scroll/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("search/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("entersearch/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("renametab/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("renamepane/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("session/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:209
rex.bind("tmux/alt+o", "client.tab.move", { direction = "forward" })
-- ~/.config/zellij/config.kdl:210
rex.bind("alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("resize/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("resize/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("pane/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("pane/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("move/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("move/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("tab/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("tab/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("scroll/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("scroll/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("search/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("search/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("entersearch/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("entersearch/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("renametab/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("renametab/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("renamepane/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("renamepane/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("session/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("session/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("tmux/alt+h", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:210
rex.bind("tmux/alt+left", "pane.focus", { direction = "left" })
-- ~/.config/zellij/config.kdl:211
rex.bind("alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("resize/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("resize/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("pane/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("pane/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("move/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("move/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("tab/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("tab/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("scroll/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("scroll/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("search/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("search/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("entersearch/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("entersearch/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("renametab/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("renametab/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("renamepane/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("renamepane/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("session/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("session/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("tmux/alt+l", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:211
rex.bind("tmux/alt+right", "pane.focus", { direction = "right" })
-- ~/.config/zellij/config.kdl:212
rex.bind("alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("resize/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("resize/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("pane/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("pane/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("move/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("move/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("tab/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("tab/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("scroll/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("scroll/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("search/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("search/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("entersearch/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("entersearch/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("renametab/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("renametab/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("renamepane/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("renamepane/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("session/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("session/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("tmux/alt+j", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:212
rex.bind("tmux/alt+down", "pane.focus", { direction = "down" })
-- ~/.config/zellij/config.kdl:213
rex.bind("alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("resize/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("resize/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("pane/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("pane/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("move/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("move/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("tab/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("tab/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("scroll/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("scroll/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("search/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("search/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("entersearch/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("entersearch/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("renametab/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("renametab/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("renamepane/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("renamepane/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("session/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("session/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("tmux/alt+k", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:213
rex.bind("tmux/alt+up", "pane.focus", { direction = "up" })
-- ~/.config/zellij/config.kdl:222
rex.bind("pane/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("pane/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("move/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("move/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("tab/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("tab/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("scroll/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("scroll/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("search/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("search/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("renametab/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("renamepane/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("session/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("session/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("tmux/enter", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:222
rex.bind("tmux/esc", "client.mode.exit_all")
-- ~/.config/zellij/config.kdl:225
rex.bind("ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("resize/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("move/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("tab/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("scroll/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("search/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("entersearch/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("renametab/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("renamepane/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("session/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:225
rex.bind("tmux/ctrl+p", "client.mode.enter", { name = "pane" })
-- ~/.config/zellij/config.kdl:228
rex.bind("ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("pane/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("move/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("tab/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("scroll/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("search/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("entersearch/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("renametab/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("renamepane/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("session/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:228
rex.bind("tmux/ctrl+n", "client.mode.enter", { name = "resize" })
-- ~/.config/zellij/config.kdl:231
rex.bind("ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("resize/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("pane/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("move/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("tab/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("entersearch/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("renametab/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("renamepane/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:231
rex.bind("tmux/ctrl+s", "client.mode.enter", { name = "scroll" })
-- ~/.config/zellij/config.kdl:234
rex.bind("ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("resize/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("pane/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("move/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("tab/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("scroll/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("search/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("entersearch/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("renametab/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("renamepane/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:234
rex.bind("tmux/ctrl+o", "client.mode.enter", { name = "session" })
-- ~/.config/zellij/config.kdl:237
rex.bind("ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("resize/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("pane/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("move/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("scroll/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("search/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("entersearch/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("renametab/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("renamepane/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("session/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:237
rex.bind("tmux/ctrl+t", "client.mode.enter", { name = "tab" })
-- ~/.config/zellij/config.kdl:240
rex.bind("ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("resize/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("pane/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("tab/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("scroll/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("search/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("entersearch/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("renametab/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("renamepane/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("session/ctrl+h", "client.mode.enter", { name = "move" })
-- ~/.config/zellij/config.kdl:240
rex.bind("tmux/ctrl+h", "client.mode.enter", { name = "move" })

-- Herdr (ctrl+b wins over zellij's tmux-mode entry).
rex.bind("ctrl+b>s", "client.settings")
rex.bind("ctrl+b>shift+r", "client.config.reload")
rex.bind("ctrl+b>g", "session.switch")
rex.bind("ctrl+b>o", "jump_latest_blocked")
rex.bind("ctrl+b>/", "view_scrollback")
rex.bind("ctrl+b>shift+n", "session.new")
rex.bind("ctrl+b>up", "session.previous")
rex.bind("ctrl+b>down", "session.next")
-- Match Herdr's indexed workspace shortcuts; plain digits still select tabs.
for index = 1, 9 do
  rex.bind("ctrl+b>shift+" .. index, "session_goto", { index = index })
end
rex.bind("ctrl+b>shift+w", "session.rename")
rex.bind("ctrl+b>shift+d", "session.close")
rex.bind("ctrl+b>t", "client.tab.new")
rex.bind("ctrl+b>shift+t", "client.tab.rename")
rex.bind("ctrl+b>[", "client.tab.previous")
rex.bind("ctrl+b>]", "client.tab.next")
rex.bind("ctrl+b>ctrl+[", "client.tab.move", { direction = "backward" })
rex.bind("ctrl+b>ctrl+]", "client.tab.move", { direction = "forward" })
rex.bind("ctrl+b>1", "tab_goto", { index = 1 })
rex.bind("ctrl+b>2", "tab_goto", { index = 2 })
rex.bind("ctrl+b>3", "tab_goto", { index = 3 })
rex.bind("ctrl+b>4", "tab_goto", { index = 4 })
rex.bind("ctrl+b>5", "tab_goto", { index = 5 })
rex.bind("ctrl+b>6", "tab_goto", { index = 6 })
rex.bind("ctrl+b>7", "tab_goto", { index = 7 })
rex.bind("ctrl+b>8", "tab_goto", { index = 8 })
rex.bind("ctrl+b>9", "tab_goto", { index = 9 })
rex.bind("ctrl+b>shift+x", "client.tab.close")
rex.bind("ctrl+b>m", "pane.focus", { direction = "left" })
rex.bind("ctrl+b>n", "pane.focus", { direction = "down" })
rex.bind("ctrl+b>e", "pane.focus", { direction = "up" })
rex.bind("ctrl+b>i", "pane.focus", { direction = "right" })
rex.bind("ctrl+b>alt+m", "pane.move", { direction = "left" })
rex.bind("ctrl+b>alt+n", "pane.move", { direction = "down" })
rex.bind("ctrl+b>alt+e", "pane.move", { direction = "up" })
rex.bind("ctrl+b>alt+i", "pane.move", { direction = "right" })
rex.bind("ctrl+b>ctrl+m", "pane.resize", { direction = "left" })
rex.bind("ctrl+b>ctrl+n", "pane.resize", { direction = "down" })
rex.bind("ctrl+b>ctrl+e", "pane.resize", { direction = "up" })
rex.bind("ctrl+b>ctrl+i", "pane.resize", { direction = "right" })
rex.bind("ctrl+b>tab", "pane.focus_next")
rex.bind("ctrl+b>shift+tab", "pane.focus_previous")
rex.bind("ctrl+b>f", "scratch_terminal")
rex.bind("ctrl+b>alt+g", "floating_lazygit")
rex.bind("ctrl+b>alt+h", "floating_hunk")
rex.bind("ctrl+b>v", "pane.split", { direction = "right" })
rex.bind("ctrl+b>-", "pane.split", { direction = "down" })
rex.bind("ctrl+b>x", "pane.close")
rex.bind("ctrl+b>z", "pane.zoom")
rex.bind("ctrl+b>r", "client.mode.enter", { name = "resize" })
rex.bind("resize/left", "pane.resize", { direction = "left" })
rex.bind("resize/down", "pane.resize", { direction = "down" })
rex.bind("resize/up", "pane.resize", { direction = "up" })
rex.bind("resize/right", "pane.resize", { direction = "right" })
rex.bind("ctrl+b>b", "client.sidebar.toggle")
rex.bind("ctrl+b>a", "client.sidebar.activity.toggle")
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- ctrl+b then ? opens Herdr command help without changing the prefix sequences.
rex.mode("herdr_help", { exclusive = true })
rex.bind("ctrl+b>shift+/", "client.mode.enter", { name = "herdr_help", once = true })
rex.bind("herdr_help/esc", "client.mode.exit")
rex.bind("herdr_help/s", "client.settings")
rex.bind("herdr_help/shift+r", "client.config.reload")
rex.bind("herdr_help/g", "session.switch")
rex.bind("herdr_help//", "view_scrollback")
rex.bind("herdr_help/shift+n", "session.new")
rex.bind("herdr_help/up", "session.previous")
rex.bind("herdr_help/down", "session.next")
for index = 1, 9 do
  rex.bind("herdr_help/shift+" .. index, "session_goto", { index = index })
end
rex.bind("herdr_help/shift+w", "session.rename")
rex.bind("herdr_help/shift+d", "session.close")
rex.bind("herdr_help/t", "client.tab.new")
rex.bind("herdr_help/shift+t", "client.tab.rename")
rex.bind("herdr_help/[", "client.tab.previous")
rex.bind("herdr_help/]", "client.tab.next")
rex.bind("herdr_help/ctrl+[", "client.tab.move", { direction = "backward" })
rex.bind("herdr_help/ctrl+]", "client.tab.move", { direction = "forward" })
rex.bind("herdr_help/1", "tab_goto", { index = 1 })
rex.bind("herdr_help/2", "tab_goto", { index = 2 })
rex.bind("herdr_help/3", "tab_goto", { index = 3 })
rex.bind("herdr_help/4", "tab_goto", { index = 4 })
rex.bind("herdr_help/5", "tab_goto", { index = 5 })
rex.bind("herdr_help/6", "tab_goto", { index = 6 })
rex.bind("herdr_help/7", "tab_goto", { index = 7 })
rex.bind("herdr_help/8", "tab_goto", { index = 8 })
rex.bind("herdr_help/9", "tab_goto", { index = 9 })
rex.bind("herdr_help/shift+x", "client.tab.close")
rex.bind("herdr_help/m", "pane.focus", { direction = "left" })
rex.bind("herdr_help/n", "pane.focus", { direction = "down" })
rex.bind("herdr_help/e", "pane.focus", { direction = "up" })
rex.bind("herdr_help/i", "pane.focus", { direction = "right" })
rex.bind("herdr_help/alt+m", "pane.move", { direction = "left" })
rex.bind("herdr_help/alt+n", "pane.move", { direction = "down" })
rex.bind("herdr_help/alt+e", "pane.move", { direction = "up" })
rex.bind("herdr_help/alt+i", "pane.move", { direction = "right" })
rex.bind("herdr_help/ctrl+m", "pane.resize", { direction = "left" })
rex.bind("herdr_help/ctrl+n", "pane.resize", { direction = "down" })
rex.bind("herdr_help/ctrl+e", "pane.resize", { direction = "up" })
rex.bind("herdr_help/ctrl+i", "pane.resize", { direction = "right" })
rex.bind("herdr_help/tab", "pane.focus_next")
rex.bind("herdr_help/shift+tab", "pane.focus_previous")
rex.bind("herdr_help/f", "scratch_terminal")
rex.bind("herdr_help/alt+g", "floating_lazygit")
rex.bind("herdr_help/alt+h", "floating_hunk")
rex.bind("herdr_help/v", "pane.split", { direction = "right" })
rex.bind("herdr_help/-", "pane.split", { direction = "down" })
rex.bind("herdr_help/x", "pane.close")
rex.bind("herdr_help/z", "pane.zoom")
rex.bind("herdr_help/r", "client.mode.enter", { name = "resize" })
rex.bind("herdr_help/b", "client.sidebar.toggle")
rex.bind("herdr_help/a", "client.sidebar.activity.toggle")
rex.bind("herdr_help/ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- Emulate a terminal lock: exclusive modes discard input rather than pass it through.
-- Cover this file's global shortcuts; app defaults/settings are not exposed here.
local locked_keys = { ["ctrl+g"] = true }
for _, binding in ipairs(rex.bindings()) do
  if not binding.mode then
    local key = binding.key:match("^[^>]+")
    if not locked_keys[key] then
      rex.bind("locked/" .. key, "pane.send_key", { key = key })
      locked_keys[key] = true
    end
  end
end
-- Escape otherwise leaves a Rex mode instead of reaching the terminal.
rex.bind("locked/escape", "pane.send_key", { key = "escape" })

