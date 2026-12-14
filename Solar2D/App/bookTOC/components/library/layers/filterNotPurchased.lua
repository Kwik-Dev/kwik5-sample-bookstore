-- $weight=19
--
local M = require("components.kwik.layer_image").new()

local layerProps = {
  blendMode = "normal",
  height    =  48,
  width     = 320,
  kind      = text,
  name      = "filterNotPurchased",
  type      = "png",
  x         = 875,
  y         = 62,
  alpha     = 100/100,
}

M.align       = ""
M.randXStart  = nil
M.randXEnd    = nil
M.randYStart  = nil
M.randYEnd    = nil
--
M.xScale     = nil
M.yScale     = nil
M.rotation   = nil
--
M.layerAsBg     = nil
M.isSharedAsset = nil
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
	if not self.isSharedAsset then
    self.imagePath = UI.page ..self.imageName
  end
  local imageObj = self:createImage(UI)
  UI.layers[#UI.layers+1] = imageObj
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
return M
