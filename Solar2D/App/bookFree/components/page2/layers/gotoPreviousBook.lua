-- $weight=
--
local app = require "controller.Application"
local M = require("components.kwik.layer_image").new()
local layerProps = {
  blendMode = "normal",
  height    =  71,
  width     = 769 ,
  kind      = "pixel",
  name      = "gotoPreviousBook",
  type      = "png",
  x         = 424,
  y         = 476,
  alpha     = 1,
  xScale = 1,
  yScale = 1,
  anchorX = 0.5,
  anchorY = 0.5,
  rotation = 0,
  shapedWith = "",
  randXStart  = nil,
  randXEnd    = nil,
  randYStart  = nil,
  randYEnd    = nil,
}
M.attachToEdge       = ""
--
M.xScale     = 1
M.yScale     = 1
M.rotation   = 0
--
M.layerAsBg     = false
M.isSharedAsset = false
--
-- The reference/exporter layer files call setProps, which scales width/height
-- and normalises x/y to content coords. setPropsFromDisplayObject does neither
-- (it expects already-normalised props taken off a display object), so an image
-- layer generated from a design-sized --dummy-size rendered 4x too large.
--
M:setProps(layerProps)
--
function M:init(UI)
  --local sceneGroup = UI.sceneGroup
  if not self.isSharedAsset then
    self.imagePath = UI.page ..self.imageName
  end
end
--
function M:create(UI)
  local sceneGroup = UI.sceneGroup
  if not self.isSharedAsset then
    self.imagePath = UI.page ..self.imageName
  end
  local obj = self:createImage(UI)
  obj.xScale = layerProps.xScale
  obj.yScale = layerProps.yScale
  obj.anchorX = layerProps.anchorX or 0.5
  obj.anchorY = layerProps.anchorY or 0.5
  obj.rotation = layerProps.rotation or 0
  obj.shapedWith = layerProps.shapedWith
  obj.layerIndex = #UI.layers+1
  UI.layers[obj.layerIndex] = obj
  sceneGroup[obj.name] = obj
end
--
function M:didShow(UI)
end
--
function M:didHide(UI)
end
--
function  M:destroy(UI)
end
--
function M.getProps ()
  return layerProps
end
--
return M
