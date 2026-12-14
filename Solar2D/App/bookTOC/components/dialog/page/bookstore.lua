local _M = {}

local bookstore = require("components.bookstore.index").new()
--
function _M:init(UI)
end
--
function _M:create(UI)
  local sceneGroup = UI.sceneGroup
  local layers = UI.layers
  -- for dialog
  bookstore:initDialog(sceneGroup) -- isDialog
end
--
function _M:didShow(UI)
end
--
--
-- The page lifecycle calls `destroy` (componentLocalHandler:_destroy); `toDispose` is the
-- kwik4 name and is kept only so an older runtime still tears the store down.
function _M:destroy(UI)
  bookstore:destroy()
end
_M.toDispose = _M.destroy
--
return _M