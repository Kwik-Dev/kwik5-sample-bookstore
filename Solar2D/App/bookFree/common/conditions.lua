local exports = {}

local expressions = require("expressions")
-- for varOne
function exports.isFruit(UI)
  local fruits = {"apple", "banana", "peach"}
  for i, v in next, fruits do
    if v == UI.varOne then
      return true
    end
  end
  return false
end

-- rendered with
local model = {
  _if = {condition = "conditions.isFruit(UI)"},
    editVars = {_target="varOne", type="local", value="expressions.messageCorrect(UI)"},
 _else = true,
    editVars = {_target="varTwo", type="local", value="UI.varTwo + 1"},
  _if = {condition="UI.varTwo > 5"},
    editVars = {_target="varOne", type="local", value="expressions.messageFailed(UI)"},
  _else = true,
    editVars = {_target="varOne", type="local", value="expressions.messageWrong(UI)"},
  _end = true,
 _end = true
}

--[[
  local oneAction = function(UI)
    if conditions.isFruit (UI) then
      UI.varOne = expressions.messageCorrect(UI)
    else
      UI.varTwo = UI.varTwo + 1
      if UI.varTwo > 5 then
        UI.varOne = expressions.messageFailed(UI)
      else
        UI.varOne = expressions.messageWrong(UI)
      end
    end
  end
--]]

--[[
exports.hasProperties = function(UI, name, key)
  local t = UI[name]
  --
  if type(t) == "table" then
    for k, v in pairs(t) do
      if k ==  key then
        return true
      end
    end
  end
  return false
end

exports.isEualTo = function (UI, name, value)
  if UI[name] then
    return UI[name] == value
  end
  return false
end

exports.isEqualOrGreater = function (UI, name, value)
  if UI[name] then
    return UI[name] >= value
  end
  return false
end

exports.isEqualOrLess = function (UI, name, value)
  if UI[name] then
    return UI[name] <= value
  end
  return false
end
--]]

return exports