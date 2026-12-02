local function is_regular(ws)
  return ws ~= nil and not ws.special and ws.id > 0
end

local function block_of(id, slots)
  return (id - 1) // slots
end

local function slot_of(id, slots)
  return ((id - 1) % slots) + 1
end

local function unbind_all(chords)
  for _, chord in ipairs(chords) do
    hl.unbind(chord)
  end
end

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
unbind_all({ "SUPER + LEFT", "SUPER + RIGHT", "SUPER + UP", "SUPER + DOWN" })
o.bind("SUPER + H", "Focus on left window", hl.dsp.focus({ direction = "l" }))
o.rebind("SUPER + J", "Focus on below window", hl.dsp.focus({ direction = "d" }))
o.rebind("SUPER + K", "Focus on above window", hl.dsp.focus({ direction = "u" }))
o.rebind("SUPER + L", "Focus on right window", hl.dsp.focus({ direction = "r" }))

-- Swap windows in the grid with SUPER + CTRL + H/J/K/L instead of SUPER + SHIFT + arrow keys.
-- Replaces: SUPER+CTRL+H (Hardware menu), SUPER+CTRL+K (Herdr keybindings), SUPER+CTRL+L (Lock system).
unbind_all({ "SUPER + SHIFT + LEFT", "SUPER + SHIFT + RIGHT", "SUPER + SHIFT + UP", "SUPER + SHIFT + DOWN" })
o.rebind("SUPER + CTRL + H", "Swap window to the left", hl.dsp.window.swap({ direction = "l" }))
o.bind("SUPER + CTRL + J", "Swap window down", hl.dsp.window.swap({ direction = "d" }))
o.rebind("SUPER + CTRL + K", "Swap window up", hl.dsp.window.swap({ direction = "u" }))
o.rebind("SUPER + CTRL + L", "Swap window to the right", hl.dsp.window.swap({ direction = "r" }))

-- Move active window to the left or right workspace on the current monitor with SUPER + SHIFT + H/L.
local function move_window_adjacent_workspace(delta)
  return function()
    local workspace = hl.get_active_workspace()
    if not is_regular(workspace) then
      return
    end
    local slots = o.workspaces.slots or 10
    local target = slot_of(workspace.id, slots) + delta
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
    if is_regular(ws) and (ws.windows or 0) > 0 then
      local block = block_of(ws.id, slots)
      local slot = slot_of(ws.id, slots)
      occupied[ws.id] = true
      if slot > max_workspaces then
        overflow[#overflow + 1] = { id = ws.id, block = block, slot = slot }
      end
    end
  end

  table.sort(overflow, function(a, b) return a.id < b.id end)

  local active_ids = {}
  for _, mon in ipairs(hl.get_monitors()) do
    if is_regular(mon.active_workspace) then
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

    local dest = target or (base + max_workspaces)
    if target and not hl.get_workspace(dest) then
      hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(item.id), id = dest }))
    else
      for _, win in ipairs(hl.get_workspace_windows(tostring(item.id))) do
        hl.dispatch(hl.dsp.window.move({
          workspace = tostring(dest),
          follow = false,
          window = "address:" .. win.address,
        }))
      end
    end
    occupied[item.id] = nil
    occupied[dest] = true
    remapped[item.id] = dest
  end

  for _, mon in ipairs(hl.get_monitors()) do
    local prev = active_ids[mon.name]
    local target = prev and remapped[prev] or nil
    if not target and is_regular(mon.active_workspace) then
      local ws_id = mon.active_workspace.id
      if slot_of(ws_id, slots) > max_workspaces then
        target = block_of(ws_id, slots) * slots + 1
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
if o.dictation_installed and o.dictation_installed() then
  o.rebind("ALT + SPACE", "Omarchy menu", { menu = "root" })
else
  o.bind("ALT + SPACE", "Omarchy menu", { menu = "root" })
end

-- Open Apps with SUPER + SPACE instead of SUPER + ALT + SPACE.
hl.unbind("SUPER + ALT + SPACE")
o.rebind("SUPER + SPACE", "Apps", "omarchy-shell omarchy.dock apps")

-- Remove default app, agent, activity, and screenshot launcher bindings
-- (preinstalled app/webapp bindings are disabled via omarchy_preinstalled_bindings = false in hyprland.lua).
unbind_all({
  "SUPER + RETURN",
  "SUPER + SHIFT + RETURN",
  "SUPER + SHIFT + F",
  "SUPER + ALT + SHIFT + F",
  "SUPER + SHIFT + B",
  "SUPER + SHIFT + ALT + B",
  "SUPER + SHIFT + N",
  "SUPER + SHIFT + CTRL + A",
  "SUPER + SHIFT + T",
  "PRINT",
  "SUPER + CTRL + ALT + C",
})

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
