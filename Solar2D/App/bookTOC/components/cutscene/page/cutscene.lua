-- The cut-scene page: the screen the store shows while it swaps books.
--
-- Built from `Photoshop/bookTOC/page_custscene.psd` (scrim, spinner, loading text)
-- plus the book's name plate from `Photoshop/bookTOC/textLabels.psd`. Both are cut
-- into `App/bookTOC/assets/images/{page_custscene,textLabels}/<layer>.png|@2x|@4x`;
-- they are drawn as images because a text object created from a page component does
-- not render in the editor preview.
--
-- The page model keeps a `bg` layer (the scrim). Everything else is added here, on
-- show, then the pending book is opened with the store's own switch event:
--
--   App/bookstoreNav.open("bookOne")         -- sets the target and shows this page
--     -> cutscene (this file), 900 ms
--     -> Runtime "changeThisMug" appName="bookOne"
local _M = {}

local HOLD_MS = 900

local function imgDir()
  local ok, app = pcall(function() return require("controller.Application").get() end)
  if ok and app and app.props and app.props.imgDir then return app.props.imgDir end
  return "App/bookTOC/assets/images/"
end

local function plate(group, path, x, y, w, h)
  local obj = display.newImageRect(group, path, system.ResourceDirectory, w, h)
  if obj then obj.x, obj.y = x, y end
  return obj
end

function _M:init(UI)
end

function _M:create(UI)
end

function _M:didShow(UI)
  local group = UI.sceneGroup
  local dir = imgDir()
  local bg = group.bg
  local cx = bg and bg.x or (display.contentWidth / 2)
  local cy = bg and bg.y or (display.contentHeight / 2)

  -- scrim, spinner and "Loading…" from page_custscene.psd (design px = PSD/4)
  plate(group, dir .. "page_custscene/spinner.png", cx, cy - 15, 50, 50)
  plate(group, dir .. "page_custscene/loadingTxt.png", cx, cy + 30, 225, 30)

  local nav = require("App.bookstoreNav")
  local book = nav.pending
  if book then
    local key = (book == "bookOne") and "nameBookOne" or "nameBookFree"
    -- `nameBookFree` / `nameBookOne` are dark on white (they were authored for the light
    -- library page), so on this near-black scrim they need a light chip behind them
    local chip = display.newRoundedRect(group, cx, cy - 60, 84, 24, 6)
    chip:setFillColor(0.96, 0.94, 0.90, 0.95)
    plate(group, dir .. "textLabels/" .. key .. ".png", cx, cy - 60, 70, 14)
  end

  timer.performWithDelay(HOLD_MS, function()
    nav.openPending()
  end)
end

function _M:destroy(UI)
end

return _M
