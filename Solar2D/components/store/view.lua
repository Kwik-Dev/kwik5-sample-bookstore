-- Alerts and a blocking spinner for the store.
--
-- kwik4 kept this file per project next to model.lua and IAP.lua. It is deliberately free of
-- MaterialUI and of the bookstore's spinner: a page-lock project has no bookstore, and dragging
-- that module in is what made the old `components.store.view` require fail in a stock project.
--
--   local view = require("components.store.view").new()
--   view:show("App Store")   -- spinner + scrim, blocks taps
--   view:remove()
--   view:alert("Your purchase was successful")

local M = {}

local model = require("components.store.model")

function M.new()
  local self = setmetatable({}, { __index = M })
  return self
end

function M:init(sceneGroup)
  self.sceneGroup = sceneGroup
  return self
end

-- A scrim plus one label. `widget` is not used so this works in a project with no widget theme.
function M:show(message)
  if self.group then
    return
  end
  local group = display.newGroup()
  local scrim = display.newRect(group, display.contentCenterX, display.contentCenterY,
    display.actualContentWidth, display.actualContentHeight)
  scrim:setFillColor(0, 0, 0, 0.55)
  scrim.isHitTestable = true

  local plate = display.newRoundedRect(group, display.contentCenterX, display.contentCenterY, 260, 90, 12)
  plate:setFillColor(0.12, 0.12, 0.14, 0.95)

  local label = display.newText({
    parent = group,
    text = "Contacting " .. tostring(message or "the store") .. "…",
    x = display.contentCenterX,
    y = display.contentCenterY,
    width = 240,
    fontSize = 16,
    align = "center",
  })
  label:setFillColor(1, 1, 1)

  self.group = group
  self.scrim = scrim
  return self
end

function M:remove()
  if self.group then
    self.group:removeSelf()
    self.group = nil
    self.scrim = nil
  end
  return self
end

-- The user has to be told the purchase finished; there is no page change to show it.
function M:alert(text)
  local message = text or model.unavailableMessage or "Done"
  self:remove()
  native.showAlert("In-App Purchase", message, { "OK" })
  return self
end

return M
