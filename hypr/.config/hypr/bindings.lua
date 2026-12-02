-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })

-- Switch workspaces with ALT + 1..4; disable SUPER + 1..9, 0, SUPER + SHIFT + 1..9, 0, and SUPER + SHIFT + ALT + 5..9, 0.
local max_workspaces = 4
local move_to_slot = {}
for workspace = 1, 10 do
  local key = "code:" .. tostring(workspace + 9)
  hl.unbind("SUPER + " .. key)
  hl.unbind("SUPER + SHIFT + " .. key)
  if workspace <= max_workspaces then
    o.bind("ALT + " .. key, "Switch to workspace " .. workspace, o.workspaces.focus(workspace))
    move_to_slot[workspace] = o.workspaces.move_window(workspace)
  else
    hl.unbind("SUPER + SHIFT + ALT + " .. key)
  end
end

-- Focus windows with SUPER + H/J/K/L instead of SUPER + arrow keys.
-- Replaces: SUPER+J (Toggle window split), SUPER+K (Keybindings), SUPER+L (Cycle workspace layout).
hl.unbind("SUPER + LEFT")
hl.unbind("SUPER + RIGHT")
hl.unbind("SUPER + UP")
hl.unbind("SUPER + DOWN")
o.bind("SUPER + H", "Focus on left window", hl.dsp.focus({ direction = "l" }))
o.rebind("SUPER + J", "Focus on below window", hl.dsp.focus({ direction = "d" }))
o.rebind("SUPER + K", "Focus on above window", hl.dsp.focus({ direction = "u" }))
o.rebind("SUPER + L", "Focus on right window", hl.dsp.focus({ direction = "r" }))

-- Swap windows in the grid with SUPER + CTRL + H/J/K/L instead of SUPER + SHIFT + arrow keys.
-- Replaces: SUPER+CTRL+H (Hardware menu), SUPER+CTRL+K (Herdr keybindings), SUPER+CTRL+L (Lock system).
hl.unbind("SUPER + SHIFT + LEFT")
hl.unbind("SUPER + SHIFT + RIGHT")
hl.unbind("SUPER + SHIFT + UP")
hl.unbind("SUPER + SHIFT + DOWN")
o.rebind("SUPER + CTRL + H", "Swap window to the left", hl.dsp.window.swap({ direction = "l" }))
o.bind("SUPER + CTRL + J", "Swap window down", hl.dsp.window.swap({ direction = "d" }))
o.rebind("SUPER + CTRL + K", "Swap window up", hl.dsp.window.swap({ direction = "u" }))
o.rebind("SUPER + CTRL + L", "Swap window to the right", hl.dsp.window.swap({ direction = "r" }))

-- Move active window to the left or right workspace on the current monitor with SUPER + SHIFT + H/L.
local function move_window_adjacent_workspace(delta)
  return function()
    local workspace = hl.get_active_workspace()
    if not workspace or workspace.special or workspace.id < 1 then
      return
    end
    local slots = o.workspaces.slots or 10
    local slot = ((workspace.id - 1) % slots) + 1
    local target = slot + delta
    if target >= 1 and target <= max_workspaces then
      move_to_slot[target]()
    end
  end
end

o.bind("SUPER + SHIFT + H", "Move window to left workspace", move_window_adjacent_workspace(-1))
o.bind("SUPER + SHIFT + L", "Move window to right workspace", move_window_adjacent_workspace(1))

-- Keep workspaces within 1..max_workspaces after monitor plug/unplug reconciliation.
-- Omarchy's monitor-workspaces.lua appends unplugged-monitor workspaces after the
-- highest occupied slot (e.g. pushing 1..3 to 5..7 if slot 4 is occupied); compact
-- any overflow slots back into free slots 1..4 (or fold into slot 4 if all 4 are full).
local function compact_workspaces()
  local slots = o.workspaces.slots or 10
  local focused_window = hl.get_active_window()
  local active_monitor = hl.get_active_monitor()

  local overflow = {}
  local occupied = {}
  for _, ws in ipairs(hl.get_workspaces()) do
    if ws and not ws.special and ws.id > 0 then
      local block = (ws.id - 1) // slots
      local slot = ((ws.id - 1) % slots) + 1
      if (ws.windows or 0) > 0 then
        occupied[ws.id] = true
        if slot > max_workspaces then
          overflow[#overflow + 1] = { id = ws.id, block = block, slot = slot }
        end
      end
    end
  end

  table.sort(overflow, function(a, b) return a.id < b.id end)

  local active_ids = {}
  for _, mon in ipairs(hl.get_monitors()) do
    if mon.active_workspace and not mon.active_workspace.special and mon.active_workspace.id > 0 then
      active_ids[mon.name] = mon.active_workspace.id
    end
  end

  local remapped = {}
  for _, item in ipairs(overflow) do
    local base = item.block * slots
    local target = nil
    for s = 1, max_workspaces do
      if not occupied[base + s] then
        target = base + s
        break
      end
    end

    if target then
      if not hl.get_workspace(target) then
        hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(item.id), id = target }))
      else
        for _, win in ipairs(hl.get_workspace_windows(tostring(item.id))) do
          hl.dispatch(hl.dsp.window.move({
            workspace = tostring(target),
            follow = false,
            window = "address:" .. win.address,
          }))
        end
      end
      occupied[item.id] = nil
      occupied[target] = true
      remapped[item.id] = target
    else
      local fallback = base + max_workspaces
      for _, win in ipairs(hl.get_workspace_windows(tostring(item.id))) do
        hl.dispatch(hl.dsp.window.move({
          workspace = tostring(fallback),
          follow = false,
          window = "address:" .. win.address,
        }))
      end
      occupied[item.id] = nil
      remapped[item.id] = fallback
    end
  end

  for _, mon in ipairs(hl.get_monitors()) do
    local prev = active_ids[mon.name]
    local target = prev and remapped[prev] or nil
    if not target and mon.active_workspace and not mon.active_workspace.special and mon.active_workspace.id > 0 then
      local ws_id = mon.active_workspace.id
      local slot = ((ws_id - 1) % slots) + 1
      if slot > max_workspaces then
        target = ((ws_id - 1) // slots) * slots + 1
      end
    end
    if target then
      hl.dispatch(hl.dsp.focus({ monitor = mon.name }))
      hl.dispatch(hl.dsp.focus({ workspace = tostring(target) }))
    end
  end

  if focused_window and hl.get_window("address:" .. focused_window.address) then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. focused_window.address }))
  elseif active_monitor and hl.get_monitor(active_monitor.name) then
    hl.dispatch(hl.dsp.focus({ monitor = active_monitor.name }))
  end
end

local function schedule_compact_workspaces()
  hl.timer(compact_workspaces, { type = "oneshot", timeout = 150 })
end

hl.on("monitor.removed", schedule_compact_workspaces)
hl.on("monitor.added", schedule_compact_workspaces)
hl.on("config.reloaded", schedule_compact_workspaces)

-- Open the Omarchy launcher with ALT + SPACE instead of SUPER + SPACE.
-- Replaces: ALT+SPACE (Toggle dictation).
hl.unbind("SUPER + SPACE")
if o.dictation_installed and o.dictation_installed() then
  o.rebind("ALT + SPACE", "Omarchy menu", { menu = "root" })
else
  o.bind("ALT + SPACE", "Omarchy menu", { menu = "root" })
end

-- Open Apps with SUPER + SPACE instead of SUPER + ALT + SPACE.
hl.unbind("SUPER + ALT + SPACE")
o.bind("SUPER + SPACE", "Apps", "omarchy-shell omarchy.dock apps")

-- Remove default app, agent, activity, and screenshot launcher bindings
-- (preinstalled app/webapp bindings are disabled via omarchy_preinstalled_bindings = false in hyprland.lua).
hl.unbind("SUPER + RETURN")
hl.unbind("SUPER + SHIFT + RETURN")
hl.unbind("SUPER + SHIFT + F")
hl.unbind("SUPER + ALT + SHIFT + F")
hl.unbind("SUPER + SHIFT + B")
hl.unbind("SUPER + SHIFT + ALT + B")
hl.unbind("SUPER + SHIFT + N")
hl.unbind("SUPER + SHIFT + CTRL + A")
hl.unbind("SUPER + SHIFT + T")
hl.unbind("PRINT")
hl.unbind("SUPER + CTRL + ALT + C")

-- Launcher mappings (CTRL + ALT + <letter>).
o.bind("CTRL + ALT + T", "Terminal", { launch = 'xdg-terminal-exec --dir="$HOME"' })
o.bind("CTRL + ALT + B", "Browser", { omarchy = "browser" })
o.bind("CTRL + ALT + A", "Agent", "omarchy-agent --pick")
o.bind("CTRL + ALT + M", "Google Maps", { webapp = "https://maps.google.com/", focus = true })
o.bind("CTRL + ALT + S", "Screenshot (region)", "omarchy-capture-screenshot region")

-- Lock system with CTRL + ESCAPE (since SUPER + CTRL + L is used for swapping windows).
o.bind("CTRL + ESCAPE", "Lock system", "omarchy-system-lock")

-- Swap SUPER + F (maximize: keeps top bar & browser tabs) with SUPER + ALT + F (true full screen).
o.rebind("SUPER + F", "Maximize window", hl.dsp.window.fullscreen({ mode = "maximized" }))
o.rebind("SUPER + ALT + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
