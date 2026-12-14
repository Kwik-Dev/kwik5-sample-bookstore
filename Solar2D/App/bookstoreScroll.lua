-- A vertical scroll view for the bookstore pages, in project code.
--
-- The plugin does ship a `scroll` layer class (components/kwik/layer_scroll.lua, a
-- `widget.newScrollView` plus a mask), but it is bytecode and takes its content from
-- the PSD group it was exported from; the table page's rows are created at runtime, so
-- they cannot go in it. This module scrolls a *list of existing objects* instead:
--
--   local scroll = require("App.bookstoreScroll")
--   scroll.attach{
--     sceneGroup = UI.sceneGroup,
--     driver     = UI.sceneGroup.bg,      -- what the finger drags on
--     objects    = { row1, row2, … },     -- each must be created and positioned first
--     contentTop = 90,                    -- design px, where the list starts
--     contentH   = 40 * #rows,            -- design px, how tall the list is
--     contentBottom = 300,                -- design px, where the visible area ends
--   }
--
-- Nothing is reparented and no names change, so the store keeps finding its own layers
-- (`sceneGroup.bookFreeIcon`) and every tap listener still belongs to the object it was
-- put on. Dragging starts on the driver — a tap on a row or a cover image still taps,
-- because that touch never reaches the driver.
--
-- Coordinates: a page layer's own position is in design px (480x320) *inside* a scene
-- group the editor has scaled and offset, so a finger movement in content px is worth
-- `1 / sceneGroup.xScale` design px. The scale is read at attach time.

local M = {}

local function scaleOf(sceneGroup)
  local sx = sceneGroup and sceneGroup.xScale
  if type(sx) ~= "number" or sx == 0 then return 1 end
  return sx
end

function M.attach(opts)
  local sceneGroup = opts.sceneGroup
  local driver     = opts.driver
  local objects    = opts.objects or {}
  local scale      = scaleOf(sceneGroup)
  if not driver or #objects == 0 then return nil end

  local contentTop    = opts.contentTop or 0
  local contentH      = opts.contentH or 0
  local contentBottom = opts.contentBottom or 0
  -- the most negative offset that still keeps the end of the list inside the view
  local viewH = contentBottom - contentTop
  local min   = math.min(0, viewH - contentH)

  local state = { y = 0, startY = nil, base = {} }
  for i, obj in ipairs(objects) do state.base[i] = obj.y end

  local function apply()
    for i, obj in ipairs(objects) do obj.y = state.base[i] + state.y end
    if opts.clip then
      for _, obj in ipairs(objects) do opts.clip(obj, state.y) end
    end
  end

  driver.isHitTestable = true

  -- scrollBy(dyContent) — dy in content px, the same units a finger drag arrives in.
  -- Clamped at both ends; the touch listener below and a page (or a test probe) both
  -- go through here, so what a probe exercises is what a finger does.
  local function scrollBy(dyContent)
    local nextY = state.y + dyContent / scale
    if nextY > 0 then nextY = 0 end
    if nextY < min then nextY = min end
    if nextY == state.y then return false end
    state.y = nextY
    apply()
    return true
  end

  driver:addEventListener("touch", function(event)
    local phase = event.phase
    if phase == "began" then
      state.startY = event.y
      return true
    elseif phase == "moved" and state.startY then
      local dy = event.y - state.startY
      state.startY = event.y
      scrollBy(dy)
      return true
    elseif phase == "ended" or phase == "cancelled" then
      state.startY = nil
      return true
    end
    return false
  end)

  state.apply = apply
  state.scrollBy = scrollBy
  state.min, state.max, state.scale, state.viewH = min, 0, scale, viewH
  if opts.onChange then state.onChange = opts.onChange end
  apply()
  print(string.format(
    "bookstoreScroll: %.0f design px of content in %.0f px of view (min %.0f, scale %.2f)",
    contentH, viewH, min, scale))
  return state
end

return M
