-- Keep the AeroSpace appearance shortcuts without tying them to the window manager.
local appearance = os.getenv("HOME") .. "/.local/bin/appearance"

for key, mode in pairs({ d = "dark", l = "light", a = "ambient" }) do
  hs.hotkey.bind({ "ctrl", "alt" }, key, function()
    local task = hs.task.new(appearance, function(code, _, stderr)
      if code ~= 0 then
        hs.printf("appearance %s failed (%d): %s", mode, code, stderr)
      end
    end, { mode })
    if not task or not task:start() then
      hs.printf("Could not start appearance %s", mode)
    end
  end)
end
