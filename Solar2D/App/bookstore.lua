local M = {}

-- The bookstore model: which books the store lists, and which pages of the TOC
-- book are the library and the purchase dialog.
--
-- Copied from the old base-proj draft and adapted to Kwik 5:
--   * LIBRARY_PAGES/DIALOG_PAGES name `components.<page>` page modules, which is
--     what Application:showOverlay() prefixes with "App.<book>." — the draft's
--     "scenes.library" pointed at a folders layout Kwik 5 no longer uses.
--   * the "" key is the single-language lookup (env.lang is empty here), so the
--     tables carry it alongside "en".
--   * components/bookstore/index.lua is the plugin's own example config and
--     merely requiring it writes its URL, TOC and books onto this shared model.
--     It is loaded first, so the values below are the last write.
require("components.bookstore.index")
--
local pageCommand = require("kwiksher.kwik").pageCommand
local model = require("kwiksher.kwik").model
--
model.debug = false
-- <URL><book>/assets.json is fetched at startup by downloadManager.init(), so
-- this must stay a string; BookServer/compress_assets publishes exactly this
-- folder. bookFree and bookOne are both downloadable in this sample: run the
-- server, or expect one "error in fetchAssets" per book in the console.
model.URL = "http://localhost:8080/bookshop/"
----------
model.TOC = "bookTOC"
model.LIBRARY_PAGES = { en = "components.library", [""] = "components.library" }
model.DIALOG_PAGES = { en = "components.dialog", [""] = "components.dialog" }
--
model.name = "catalog01"
--
model.books = {
  bookFree = {
    name = "bookFree",
    versions = {},
    titles = { en = "Book Free", [""] = "Book Free" },
    descriptions = { en = "The free book", [""] = "The free book" },
    isFree = true,
    isOnlineImg = true,
    isDownloadable = true,
    image = "App/bookFree/assets/images/page1/bg.png",
    productNames = { apple = "bookFree", google = "bookFree", amazon = "bookFree" }
  },
  bookOne = {
    name = "bookOne",
    versions = {},
    titles = { en = "Book One", [""] = "Book One" },
    descriptions = { en = "The paid book", [""] = "The paid book" },
    isFree = false,
    isOnlineImg = true,
    isDownloadable = true,
    image = "App/bookOne/assets/images/page1/bg.png",
    productNames = { apple = "bookOne", google = "bookOne", amazon = "bookOne" }
  }
}
--
model.purchaseAlertMessages = { en = "Your purchase was successful", [""] = "Your purchase was successful" }
model.restoreAlertMessages = { en = "Your items are being restored", [""] = "Your items are being restored" }
model.downloadErrorMessages = { en = "Check network alive to download the content", [""] = "Check network alive to download the content" }
model.descriptions = { en = "Kwik 5 bookstore sample", [""] = "Kwik 5 bookstore sample" }
model.titles = { en = "Library", [""] = "Library" }

--
model.gotoSceneEffect = "slideRight"
model.showOverlayEffect = "slideBottom"

-- Model C, off by default (docs/BOOKSTORE.md, and the manual's advanced/bookstore/paid_iap).
-- Set this to the entitlement service and a paid book is fetched with the token it mints; leave it
-- nil and the sample is what it always was — BookServer/ served by python3, books world-readable.
model.entitlementURL = nil        -- e.g. "http://127.0.0.1:8788"
local entitlement = require("App.entitlement")
entitlement.init(model)
if model.entitlementURL then
  model.books.bookOne.auth = function(book)
    return entitlement.authHeader(book)
  end
end

--
M.new = function()
  return pageCommand.newBookstore(model)
end
--
M.model = model
--
return M
