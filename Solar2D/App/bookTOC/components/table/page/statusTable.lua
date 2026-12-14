-- The table view: one row per book, the four store states as columns, plus
-- Restore and Download all — the design the `table.psd` mock describes.
--
-- Everything is an **image**, never a text object: in the editor preview a
-- `display.newText()` is created with the right string, position and alpha and
-- still does not draw, while image fills do (the store draws its own thumbnails
-- that way). The words are pre-rendered into
-- `App/bookTOC/assets/images/table/<key>.png|@2x|@4x`, and each cell is a rect whose
-- `.fill` is pointed at the image for its value:
--
--   header cells   hdrName, hdrFree, hdrPurchased, hdrDownloadable, hdrDownloaded, hdrUpdate
--   values         valTrue, valFalse, valUnknown ("?" — the store's inventory is not up)
--
-- The page model keeps a `bg` layer only.
local _M = {}

local status  = require("App.bookstoreStatus")
local project = require("App.bookstore")
local IAP     = require("components.bookstore.controller.IAP")

local COLUMNS = { "Name", "Free", "Purchased", "Downloadable", "Downloaded", "Update" }
local HEADERS = {
  Name = "hdrName", Free = "hdrFree", Purchased = "hdrPurchased",
  Downloadable = "hdrDownloadable", Downloaded = "hdrDownloaded", Update = "hdrUpdate",
}
-- design space: the page is 480x320, and a layer's PSD pixels are those numbers
-- times the 0.25 scale (1920x1280 PSD -> 480x320 content). Column widths are the
-- header images' own widths (4x PNGs, so /4), laid out left to right with a gap.
local COLUMN_W = { 64, 44, 82, 104, 93, 61 }
local GAP      = 6
local ROW_FIRST, ROW_PITCH = 105, 30
-- the list may grow past the page: everything between LIST_TOP and LIST_BOTTOM is the
-- scroll view's window, and rows outside it are hidden (there is no stencil here — the
-- preview draws these as plain scene-group children, so clipping is by visibility)
local LIST_TOP, LIST_BOTTOM = 90, 300
local TITLE_Y, HEAD_Y, BUTTON_Y = 26, 74, 14

local function columnX()
  local xs, x = {}, 2
  for i, w in ipairs(COLUMN_W) do
    xs[i] = x + w / 2
    x = x + w + GAP
  end
  return xs
end

local function imgDir()
  local ok, app = pcall(function() return require("controller.Application").get() end)
  if ok and app and app.props and app.props.imgDir then
    return app.props.imgDir .. "table/"
  end
  return "App/bookTOC/assets/images/table/"
end

-- put(key, x, y) — one rect with an image fill, sized to the image it shows
local function put(group, key, x, y)
  local dir = imgDir()
  -- measure through a throw-away image: imageSuffix picks @2x/@4x and reports the
  -- size in content px, which is the size the rect must be
  local probe = display.newImage(dir .. key .. ".png", system.ResourceDirectory)
  if not probe then
    print("statusTable: cannot load " .. dir .. key .. ".png")
    return nil
  end
  local w, h = probe.width, probe.height
  display.remove(probe)
  -- a real ImageRect, not a rect with a fill: the store's own thumbnails are
  -- ImageRects and those are what the editor preview draws
  local obj = display.newImageRect(group, dir .. key .. ".png", system.ResourceDirectory, w, h)
  if obj then
    obj.x, obj.y = x, y
    obj.isHitTestable = false
    obj.name = key
    group[key] = obj          -- so `kwik interact send <key>` and the page can find it
  end
  return obj
end

local function boolKey(value)
  if value == nil then return "valUnknown" end
  return value and "valTrue" or "valFalse"
end

local function books(model)
  local out = {}
  for _, book in pairs(model.books) do out[#out + 1] = book end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local built

local function build(UI)
  local group = UI.sceneGroup
  if built then return built end
  status.init(project.model, (UI.props and UI.props.lang) or "")

  -- the scene group is scaled and offset by the editor (xScale 2, x = -contentWidth/2):
  -- a child at design (0,0) is only on screen at the page's own top-left, which the
  -- bg layer tells us
  local bg = group.bg
  local ox = bg and (bg.x - bg.width / 2) or 0
  local oy = bg and (bg.y - bg.height / 2) or 0
  local function at(dx, dy) return dx + ox, dy + oy end

  local nodes = {}
  nodes.title = put(group, "title", at(240, TITLE_Y))
  nodes.back = put(group, "back", at(32, BUTTON_Y))
  nodes.restore = put(group, "restore", at(360, BUTTON_Y))
  nodes.downloadAll = put(group, "downloadAll", at(437, BUTTON_Y))

  local COLUMN_X = columnX()
  for i, column in ipairs(COLUMNS) do
    nodes["head" .. column] = put(group, HEADERS[column], at(COLUMN_X[i] or 240, HEAD_Y))
  end

  local list = books(project.model)
  local rows = {}
  for row = 1, #list do
    local book = list[row]
    local y = ROW_FIRST + (row - 1) * ROW_PITCH
    local cells = {}
    nodes["row" .. row .. "Name"] = put(group, book.name == "bookOne" and "nameBookOne" or "nameBookFree", at(COLUMN_X[1], y))
    local s = status.booleans(book, "")
    local values = { s.free, s.purchased, s.downloadable, s.downloaded, s.update }
    for i = 2, 6 do
      nodes["row" .. row .. COLUMNS[i]] = put(group, boolKey(values[i - 1]), at(COLUMN_X[i], y))
    end
    for _, column in ipairs(COLUMNS) do
      local node = nodes["row" .. row .. column]
      if node then cells[#cells + 1] = node end
    end
    rows[#rows + 1] = cells
  end

  -- the two buttons take taps; the images themselves are not hit-testable
  -- a book's name opens that book through the cut-scene page
  local nav = require("App.bookstoreNav")
  for row = 1, #list do
    local book = list[row]
    local node = book and nodes["row" .. row .. "Name"]
    if node then
      node.isHitTestable = true
      node:addEventListener("tap", function()
        nav.open(book.name)
        return true
      end)
    end
  end

  local function tap(obj, fn)
    if not obj then return end
    obj.isHitTestable = true
    obj:addEventListener("tap", function()
      fn()
      return true
    end)
  end
  local app = require("controller.Application").get()
  tap(nodes.back, function() app:showView("library", { effect = "slideRight", time = 200 }) end)
  tap(nodes.restore, function() IAP.restorePurchases() end)
  tap(nodes.downloadAll, function() status.downloadAll() end)

  -- The list scrolls once it is taller than the window between the column headers and
  -- the bottom of the page. Dragging starts on the page's own bg layer, so a tap on a
  -- row's name still takes that row's tap listener.
  local scrolled = {}
  for _, cells in ipairs(rows) do
    for _, cell in ipairs(cells) do scrolled[#scrolled + 1] = cell end
  end
  local scroll = require("App.bookstoreScroll")
  built = { group = group, nodes = nodes }
  built.scroll = scroll.attach{
    sceneGroup    = group,
    driver        = group.bg,
    objects       = scrolled,
    contentTop    = LIST_TOP,
    contentBottom = LIST_BOTTOM,
    contentH      = ROW_FIRST - LIST_TOP + #list * ROW_PITCH,
    clip          = function(obj)
      -- obj.y already carries the scroll offset; `oy` is where the page's bg starts,
      -- so this is the row's design-space y as it is drawn now
      local designY = obj.y - oy
      obj.isVisible = designY + 10 >= LIST_TOP and designY - 10 <= LIST_BOTTOM
    end,
  }
  return built
end

function _M:init(UI)
end

function _M:create(UI)
  -- built on didShow, not here: objects created during a page's create() are in
  -- the group before it is on stage, and the preview does not draw them
end

function _M:didShow(UI)
  build(UI)
end

function _M:destroy(UI)
  built = nil
end

return _M
