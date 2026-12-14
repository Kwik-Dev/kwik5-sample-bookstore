local parent,root, M = newModule(...)
local layerProps = require(M.layerMod).layerProps or {}
--
-- see pageX/layer/layer_text.lua
--
local M = {
  name = "statusTxt", -- statusTxt
  class = "dynamictext",
  properties = {
    
    variable = "",
    type     = "local",
    paddingX = 0,
    paddingY = 4,
    
    color    = { 0, 0, 0, 1 },
    
    fontSize = 24,
    font = "native.systemFont",
    align = "left",
    
  },
}
--
M.layerProps = layerProps
--
return require("components.kwik.layer_dynamictext").new(M)
