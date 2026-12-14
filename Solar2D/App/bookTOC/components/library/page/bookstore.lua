local _M = {}

local bookstore = require("components.bookstore.index").new()
local status = require("App.bookstoreStatus")
local filter = require("App.bookstoreFilter")
local scroll = require("App.bookstoreScroll")
local project = require("App.bookstore")
--
function _M:init(UI)
end
--
function _M:create(UI)
  local sceneGroup = UI.sceneGroup
  local layers = UI.layers
  --
  --for k, v in pairs(UI.props) do print(k, v) end
  bookstore:init(sceneGroup, UI.props)
  -- book status for the page's own UI (project glue; see App/bookstoreStatus.lua)
  status.init(project.model, UI.props and UI.props.lang or "")
  -- All / Downloaded / Not purchased — also project glue, for the reason spelled out
  -- in App/bookstoreFilter.lua (the store's own filter argument is never read)
  filter.init(project.model, UI.props and UI.props.lang or "")

  -- the status line is a page layer (statusTxt, dynamictext), so the store's own
  -- layer machinery draws it — a display.newText() created here does not render
  local statusTxt = UI.sceneGroup and UI.sceneGroup.statusTxt
  if statusTxt then
    statusTxt.text = status.statusLine()
    -- tapping the line opens the table view of the same numbers
    statusTxt.isHitTestable = true
    statusTxt:addEventListener("tap", function()
      local app = require("controller.Application").get()
      app:showView("table", { effect = "slideLeft", time = 200 })
      return true
    end)
  end

end
--
function _M:didShow(UI)
  bookstore:setSceneGroup(UI.sceneGroup)
  local statusTxt = UI.sceneGroup and UI.sceneGroup.statusTxt
  if statusTxt then statusTxt.text = status.statusLine() end
  -- the filter labels are page layers, so they exist by now; the store has also
  -- pointed each book icon at its cover, which is what the filter shows or hides
  filter.attach(UI.sceneGroup)
  -- the grid is the layer block between the filter bar and the status line; with the
  -- twelve cells this page model declares it fits exactly, so the offset clamps at 0
  -- and nothing moves. Wire it here so a model with more rows would scroll, and leave
  -- the filter's visibility alone: the clip only runs when the offset actually changes.
  local grid = {}
  local group = UI.sceneGroup
  for _, name in ipairs{
    "rect3", "rect4", "rect5", "rect6", "rect7", "rect8",
    "rect9", "rect10", "rect11", "rect12",
    "bookFreeIcon", "bookOneIcon", "bookOneLabel",
  } do
    local obj = group and group[name]
    if obj then grid[#grid + 1] = obj end
  end
  scroll.attach{
    sceneGroup    = group,
    driver        = group and group.bg,
    objects       = grid,
    contentTop    = 40,
    contentBottom = 303,
    contentH      = 263,
  }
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