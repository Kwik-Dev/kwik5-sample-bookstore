-- The library's filter: All / Downloaded / Not purchased.
--
-- The store's state machine already carries a `filter` argument —
-- `showThumbnail(filter)` → `createThumbnail(filter)` → `view.thumbnail:create(filter)`
-- — but that view belongs to the plugin and ships as bytecode, and its `create()`
-- never reads the argument (it walks `model.books` and builds every thumbnail). So the
-- filter cannot be passed *into* the store from here; it is applied on top of it, to
-- the page's own book layers, using the same status calls the store's FSM makes
-- (see App/bookstoreStatus.lua for how `statusOf` mirrors them).
--
-- Two consequences worth knowing:
--
--   * the layers are the page's, not the store's thumbnails: `bookFreeIcon` and
--     `bookOneIcon` are declared in library.lua, and the store's thumbnail view finds
--     them by name and points their `.fill` at the downloaded cover. Hiding the layer
--     hides the store's thumbnail with it.
--   * the filter is per page instance, so it is re-applied in the page's `didShow`,
--     not only on tap.
--
--   local filter = require("App.bookstoreFilter")
--   filter.init(project.model, lang)
--   filter.attach(UI.sceneGroup)      -- in didShow, after the layers exist
--   filter.mode                       -- "all" | "downloaded" | "notpurchased"

local M = {}

local status = require("App.bookstoreStatus")

-- layer names per state; the accent plate is moved under the active label
local BUTTONS = {
  { mode = "all",          layer = "filterAll" },
  { mode = "downloaded",   layer = "filterDownloaded" },
  { mode = "notpurchased", layer = "filterNotPurchased" },
}

local INACTIVE_ALPHA = 0.45

local state = { mode = "all", model = nil, lang = "", attached = false }

function M.init(model, lang)
  state.model, state.lang = model, lang or ""
end

-- keep(book) -> true when the book belongs in the current filter
function M.keep(book)
  if state.mode == "all" then return true end
  local kind = status.statusOf(book, "")
  if state.mode == "downloaded" then
    -- "update" is a downloaded book with a newer version on the server: still downloaded
    return kind == "saved" or kind == "update"
  end
  -- "notpurchased": only a book that still has to be bought; "get" is bought already
  return kind == "buy"
end

-- the layers a book owns on the library page: its icon, and its caption if it has one
local function bookLayers(sceneGroup, book)
  local out = {}
  local icon = sceneGroup[book.name .. "Icon"]
  if icon then out[#out + 1] = icon end
  local label = sceneGroup[book.name .. "Label"]
  if label then out[#out + 1] = label end
  return out
end

-- apply() — show or hide each book's layers and move the accent plate
function M.apply(sceneGroup)
  if not sceneGroup or not state.model then return end
  for _, book in pairs(state.model.books) do
    local keep = M.keep(book)
    for _, obj in ipairs(bookLayers(sceneGroup, book)) do
      obj.isVisible = keep
    end
  end
  for _, button in ipairs(BUTTONS) do
    local label = sceneGroup[button.layer]
    if label then
      label.alpha = (button.mode == state.mode) and 1 or INACTIVE_ALPHA
      if button.mode == state.mode then
        local plate = sceneGroup.filterOn
        if plate then
          plate.x = label.x
          plate.width = label.width
        end
      end
    end
  end
end

function M.set(sceneGroup, mode)
  for _, button in ipairs(BUTTONS) do
    if button.mode == mode then state.mode = mode end
  end
  M.apply(sceneGroup)
  print("bookstoreFilter: " .. state.mode)
end

-- attach(sceneGroup) — one tap listener per filter label, then apply the current mode
function M.attach(sceneGroup)
  if not sceneGroup then return end
  for _, button in ipairs(BUTTONS) do
    local label = sceneGroup[button.layer]
    if label and not label.bookstoreFilterBound then
      label.bookstoreFilterBound = true
      label.isHitTestable = true
      label:addEventListener("tap", function()
        M.set(sceneGroup, button.mode)
        return true
      end)
    end
  end
  state.attached = true
  M.apply(sceneGroup)
end

return M
