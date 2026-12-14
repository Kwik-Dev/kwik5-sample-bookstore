-- Opening a book from the store, through the cut-scene page.
--
-- The storefront switches books with a runtime event — `changeThisMug` with the
-- book's app name — which `controller/index.lua` turns into a fresh bootstrap of
-- that book's app. That event is the documented way in, so this module sets the
-- target, shows `page_custscene` while it happens, and the cut-scene page fires the
-- event after its short hold:
--
--   local nav = require("App.bookstoreNav")
--   nav.open("bookOne")        -- cut-scene page, then bookOne
--
-- `nav.pending` is what the cut-scene page reads to put the right name plate up.
local M = {}

M.pending = nil

function M.open(bookName)
  if not bookName or bookName == "" then return false end
  M.pending = bookName
  local ok, app = pcall(function() return require("controller.Application").get() end)
  if not ok or not app then return false end
  app:showView("cutscene", { effect = "fade", time = 200 })
  return true
end

-- openPending() — called by the cut-scene page once its hold is over.
function M.openPending()
  local bookName = M.pending
  M.pending = nil
  if not bookName then return false end
  -- the switch needs the page to land on as well: without `gotoPage` the store ends
  -- up asking the *current* app for a view named after the book
  Runtime:dispatchEvent({ name = "changeThisMug", appName = bookName, gotoPage = "page1" })
  return true
end

return M
