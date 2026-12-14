-- Book status and "Download all" for the library page.
--
-- The store itself (components/bookstore/**) belongs to the plugin and ships as
-- Lua bytecode in lua_modules/, so its view helpers cannot be edited in a
-- project. This module is project glue, built from the same three calls its
-- state machine makes (components/bookstore/smc/bookstoreFSM.lua:87-127 and
-- view/thumbnailUtil.lua:70-82):
--
--   purchased  IAP.getInventoryValue("unlock_" .. book.name)  (isFree counts)
--   downloaded downloadManager.hasDownloaded(book, version)   -- <book><ver>/copyright.txt
--   update     downloadManager.isUpdateAvailable(book, version)
--
-- It draws nothing: the library page owns its look. `statusLine()` fills a text
-- layer of the page (this sample's `statusTxt`), `pending()` answers "what still has
-- to be fetched", and `downloadAll()` fetches them one at a time through the store's
-- own state machine (see the comment above it).
--
-- Wiring used by this sample (components/library/page/bookstore.lua):
--
--   status.init(project.model, props.lang)
--   UI.sceneGroup.statusTxt.text = status.statusLine()    -- a page layer, so it renders
--   restoreBtn:addEventListener("longTap", …)             -- tap already restores

local M = {}

local downloadManager = require("components.bookstore.controller.downloadManager")
local IAP             = require("components.bookstore.controller.IAP")

local WORDS = {
  saved  = { en = "saved",  jp = "保存済" },
  update = { en = "update", jp = "更新" },
  get    = { en = "get",    jp = "取得" },
  buy    = { en = "buy",    jp = "購入" },
}

local state = { model = nil, lang = "", busy = false, reconciled = {} }

local function pick(tbl, lang)
  return (tbl and (tbl[lang] or tbl.en or tbl[""])) or ""
end

-- statusOf(book, version) -> "saved" | "update" | "get" | "buy"
function M.statusOf(book, version)
  local purchased = book.isFree or IAP.getInventoryValue("unlock_" .. book.name) == true
  local downloaded = (book.isDownloadable == false) or downloadManager.hasDownloaded(book, version)
  if downloaded then
    local update = downloadManager.isUpdateAvailable(book, version)
    if update and not state.reconciled[book.name] then
      -- the asset record a download leaves behind has no sizes, which reads as
      -- "update" forever; repair it once, then ask again (see reconcile below)
      state.reconciled[book.name] = true
      if M.reconcile(book) then
        update = downloadManager.isUpdateAvailable(book, version)
      end
    end
    return update and "update" or "saved"
  end
  return purchased and "get" or "buy"
end

-- targets() -> { {book, version, label}, … }, one per book (or per version)
local function targets(model)
  local out = {}
  for _, book in pairs(model.books) do
    if book.versions and #book.versions > 0 then
      for _, version in ipairs(book.versions) do
        out[#out + 1] = { book = book, version = version, label = book.name .. " " .. version }
      end
    else
      out[#out + 1] = { book = book, version = "", label = book.name }
    end
  end
  table.sort(out, function(a, b) return a.label < b.label end)
  return out
end

function M.init(model, lang)
  state.model, state.lang = model, lang or ""
end

-- statusLine() -> "bookFree: saved   bookOne: buy"
function M.statusLine()
  if not state.model then return "" end
  local parts = {}
  for _, target in ipairs(targets(state.model)) do
    local kind = M.statusOf(target.book, target.version)
    parts[#parts + 1] = target.label .. ": " .. pick(WORDS[kind], state.lang)
  end
  return table.concat(parts, "   ")
end

-- booleans(book, version) -> the four states the table view shows, plus "update"
function M.booleans(book, version)
  -- the iap_badger inventory exists only after the store page has initialised IAP;
  -- off that page (this table view) the lookup raises, so "purchased" is then nil,
  -- which the table prints as "?" rather than claiming the book is not bought
  local okIap, inventory = pcall(IAP.getInventoryValue, "unlock_" .. book.name)
  local purchased = book.isFree and true or ((okIap and inventory == true) or nil)
  local downloadable = book.isDownloadable ~= false
  local downloaded = (not downloadable) or downloadManager.hasDownloaded(book, version)
  -- isUpdateAvailable() walks the store's model through an upvalue that only exists
  -- after the store page has initialised the download manager; off the store page
  -- (this table view) it raises, so a failure simply means "no update known"
  local ok, update = pcall(downloadManager.isUpdateAvailable, book, version)
  return {
    free = book.isFree == true,
    purchased = purchased,   -- nil = the store's inventory is not up
    downloadable = downloadable,
    downloaded = downloaded,
    update = (ok and downloaded) and update == true or false,
  }
end

-- pending() -> the books that are paid for, downloadable and not on the device yet
function M.pending()
  local out = {}
  if not state.model then return out end
  for _, target in ipairs(targets(state.model)) do
    local book, version = target.book, target.version
    local purchased = book.isFree or IAP.getInventoryValue("unlock_" .. book.name) == true
    if purchased and book.isDownloadable and not downloadManager.hasDownloaded(book, version) then
      out[#out + 1] = { book = book, version = version }
    end
  end
  return out
end

-- reconcile(book) — make the installed asset record agree with the server's list.
--
-- `downloadManager.isUpdateAvailable` compares `Application Support/<book>_assets.json`
-- (`{ date, size }` per asset) against the server's `assets.json`. A download started
-- through the state machine — which is how `downloadAll` goes, and the dialog too —
-- leaves that record with `date` but **no** `size`, so the library reports "update" for
-- a book that was just fetched and stays that way: `pending()` only lists books that are
-- *not* downloaded, so "Download all" never revisits it. Filling the sizes in from the
-- copy the download manager fetched into tmp/ settles the state, and the status line
-- then says "saved".
--
-- (NetworkMap.Downloading makes this look worse than it is: it calls
-- `ctxt:startDownload()` with no book, logs "Error smc:startDownload id is null" plus a
-- traceback, and the download it meant to start has already started — a plugin bug.)
local function jsonModule()
  local ok, mod = pcall(require, "pretty.json")
  if ok and mod and mod.parse and mod.stringify then return mod end
  return nil
end

local function readJson(path)
  if not path then return nil end
  local fh = io.open(path, "r")
  if not fh then return nil end
  local body = fh:read("*a")
  fh:close()
  local json = jsonModule()
  if not json or not body or body == "" then return nil end
  local ok, value = pcall(json.parse, body)
  return ok and value or nil
end

-- The plugin keeps its own two copies of the server's list: the record of what is
-- installed in `Application Support/`, and the fetched server copy in the sandbox's
-- `tmp/`. `system.TemporaryDirectory` is the OS temp dir, not that folder, so the path
-- is built from the Application Support path the plugin did give us.
-- Solar2D 3.0 hands these back as path objects, not strings
local function appSupportDir()
  local dir = system.ApplicationSupportDirectory
  if not dir then return nil end
  return tostring(dir)
end

local function sandboxPath(...)
  local app = appSupportDir()
  if not app then return nil end
  return app .. "/../" .. table.concat({ ... }, "/")
end

function M.reconcile(book)
  local json = jsonModule()
  if not json then return false end
  local app = appSupportDir()
  if not app then return false end
  local installed = readJson(app .. "/" .. book.name .. "_assets.json")
  local served = readJson(sandboxPath("tmp", book.name .. ".json"))
  if type(installed) ~= "table" or type(served) ~= "table" then return false end

  local changed = false
  for _, kind in ipairs{ "images", "audios" } do
    local have, list = installed[kind], served[kind]
    if type(have) == "table" and type(list) == "table" then
      for _, entry in ipairs(list) do
        for name, meta in pairs(entry) do
          local slot = have[name]
          if type(slot) == "table" and type(meta) == "table" then
            -- fill the missing size only: copying `date` as well would erase a real
            -- "a newer version is on the server" signal, which is what the update
            -- marker on the thumbnail is for
            if slot.size ~= meta.size then slot.size = meta.size; changed = true end
          end
        end
      end
    end
  end
  if not changed then return false end

  local fh = io.open(app .. "/" .. book.name .. "_assets.json", "w")
  if not fh then return false end
  fh:write(json.stringify(installed))
  fh:close()
  print("bookstoreStatus: reconciled " .. book.name .. " (sizes filled in, so it reads as saved)")
  return true
end

-- downloadAll(onDone) — fetch every book that is paid for but not on the device,
-- one at a time, through the transitions the store's state machine defines:
--
--   library   smc:clickImage(book)       ThumbnailDisplayed -> DisplayingDialog
--   dialog    smc:startDownload(book)    BookPurchased      -> NetworkMap.Downloading
--   shelf     smc:backThumbnail()        Downloaded         -> ThumbnailDisplayed
--
-- downloadManager.startDownload() is never called directly: when it finishes,
-- onDownloadComplete fires `onSuccess`, which exists only on NetworkMap.Downloading,
-- and the store's _default raises "Undefined Transition" from any other state.
--
-- The state lives on the storeContext (`fsm.smc`), not on the instance — reading
-- `fsm:getState()` is nil and every wait then looks like a timeout.
--
-- Books whose dialog cannot download (a paid book with no purchase, a versioned one
-- where the version is chosen in the dialog) end the run instead of being forced.
local POLL_MS    = 250
local TIMEOUT_MS = 60000

local function fsm_instance()
  local ok, mod = pcall(require, "components.bookstore.smc.bookstoreFSM")
  if not ok or not mod then return nil end
  local ok2, fsm = pcall(mod.getInstance)
  return ok2 and fsm or nil
end

local function state_name(fsm)
  local ok, st = pcall(function() return fsm.smc:getState().name end)
  return ok and st or ""
end

local function waitFor(predicate, onHit, giveUp)
  local waited = 0
  local function step()
    if predicate() then onHit() return end
    waited = waited + POLL_MS
    if waited >= TIMEOUT_MS then
      if giveUp then giveUp() end
      return
    end
    timer.performWithDelay(POLL_MS, step)
  end
  timer.performWithDelay(POLL_MS, step)
end

function M.downloadAll(onDone)
  local fsm = fsm_instance()
  if not fsm or state.busy then return false end
  local work = M.pending()
  if #work == 0 then
    if onDone then onDone() end
    return false
  end
  state.busy = true
  print("bookstoreStatus: fetching " .. #work .. " book(s)")

  local function finish()
    state.busy = false
    if onDone then onDone() end
  end

  local function nextBook()
    local item = table.remove(work, 1)
    if not item then finish() return end
    local book, version = item.book, item.version
    print("bookstoreStatus: " .. book.name .. " " .. tostring(version))

    if state_name(fsm) ~= "MainMap.ThumbnailDisplayed" then
      pcall(function() fsm.smc:backThumbnail() end)
    end
    pcall(function() fsm.smc:clickImage(book) end)

    -- the dialog is created by the state machine; wait until it may download
    waitFor(function()
      local name = state_name(fsm)
      return name == "DialogMap.BookPurchased" or name == "DialogMap.IAPBadger"
    end, function()
      pcall(function() fsm.smc:startDownload(book, (version ~= "" and version) or nil) end)
      waitFor(function() return downloadManager.hasDownloaded(book, version) end, function()
        print("bookstoreStatus: " .. book.name .. " done")
        -- the record a state-machine download leaves behind has no sizes; without them
        -- the book reads as "update" forever (see reconcile above)
        pcall(M.reconcile, book)
        pcall(function() fsm.smc:backThumbnail() end)
        nextBook()
      end, function()
        print("bookstoreStatus: " .. book.name .. " timed out")
        pcall(function() fsm.smc:backThumbnail() end)
        finish()
      end)
    end, function()
      print("bookstoreStatus: " .. book.name .. " cannot download from its dialog; stopping")
      pcall(function() fsm.smc:backThumbnail() end)
      finish()
    end)
  end

  nextBook()
  return true
end

return M
