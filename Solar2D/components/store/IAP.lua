-- The store layer — the thin wrapper over iap_badger that the plugin talks to.
--
-- kwik4 shipped this file per project and told you to edit `salt` and `debug` for device
-- builds; that is still true. Everything it reads comes from components/store/model.lua, so
-- the catalogue (product names + store IDs) lives in exactly one place.
--
-- iap_badger is required lazily: `require("iap_badger")` builds a CoronaLibrary, which the
-- Solar2D editor cannot do at module load time, and this module is reached from button and page
-- code that also runs inside the editor.
--
-- API, all nil-safe (a project without iap_badger gets a printed diagnosis, not a crash):
--
--   IAP:init()                  idempotent; loads the catalogue and the saved inventory
--   IAP:canMakePurchases()      whether the store can be reached on this build
--   IAP:buy(product)            purchase one catalogue key  (alias buyProduct)
--   IAP:restore()               restore earlier purchases    (alias restorePurchases)
--   IAP:isUnlocked(product)     true when the product is in the inventory, either spelling
--   IAP:getInventoryValue(name) raw inventory value, or nil
--   IAP:setInventoryValue(n, v) / IAP:removeInventoryValue(n)

local M = {}

local model = require("components.store.model")
local view = nil

local badger = nil
local initialized = false
local failed = false

local function log(msg)
  print("[store] " .. tostring(msg))
end

-- lazy require of the view (alerts + spinner) so a headless run never touches display groups
local function ui()
  if view == nil then
    local ok, mod = pcall(require, "components.store.view")
    if ok and type(mod) == "table" and mod.new then
      view = mod.new()
    else
      log("components/store/view.lua is missing; alerts are printed instead")
      view = false
    end
  end
  return view or nil
end

local function alert(messages, fallback)
  local language = (kwikGlobal and kwikGlobal.language) or "en"
  local text = (type(messages) == "table" and (messages[language] or messages.en)) or fallback
  local v = ui()
  if v then
    v:alert(text)
  else
    log(text)
  end
end

-- catalogue() — iap_badger's shape, derived from model.products so the two cannot drift.
-- iap_badger wants `products` (store ids) and `inventoryItems` (behaviour) to agree.
local function catalogue()
  local out = { products = {}, inventoryItems = {} }
  for name, product in pairs(model.products or {}) do
    local productType = product.type or "non-consumable"
    out.products[name] = {
      productType = productType,
      productNames = {
        apple = product.apple,
        google = product.google,
        amazon = product.amazon,
      },
    }
    out.inventoryItems[name] = { productType = productType }
  end
  return out
end

local function failedListener()
  local v = ui()
  if v then v:remove() end
  log("purchase failed or was cancelled")
end

-- purchaseListener — iap_badger calls this with the catalogue key once a purchase completes.
local function purchaseListener(product)
  local v = ui()
  if v then v:remove() end
  if product then
    -- iap_badger delegates the inventory write to the project: it has no addToInventory call of
    -- its own (only a public helper), so a purchase that only dispatches an event leaves the
    -- inventory empty and the page locked. kwik4's page guard and its Buy button also disagreed
    -- about the key — the guard read `unlock_<product>`, the store wrote `<product>` — so write
    -- both and either spelling works.
    M:setInventoryValue(product, true)
    M:setInventoryValue("unlock_" .. product, true)
    M:saveInventory()
    local function dispatch()
      Runtime:dispatchEvent({ name = "command:purchaseCompleted", product = product, actionType = "purchase" })
    end
    if pcall(dispatch) == false then
      log("no Runtime to dispatch command:purchaseCompleted (editor?)")
    end
  end
  alert(model.purchaseAlertMessages, "Your purchase was successful")
end

local function restoreListener(productName, event)
  if event and event.firstRestoreCallback then
    local v = ui()
    if v then v:remove() end
    alert(model.restoreAlertMessages, "Your purchases are being restored")
  end
  if productName then
    M:setInventoryValue(productName, true)
    M:setInventoryValue("unlock_" .. productName, true)
    M:saveInventory()
    local function dispatch()
      Runtime:dispatchEvent({ name = "command:purchaseCompleted", product = productName, actionType = "restore" })
    end
    pcall(dispatch)
  end
end

-- M:init(options) — options are optional; the model is the source of truth.
function M:init(options)
  if initialized or failed then
    return initialized
  end
  local ok, lib = pcall(require, "iap_badger")
  if not ok or type(lib) ~= "table" then
    failed = true
    log("iap_badger is missing from lua_modules; purchases are disabled")
    return false
  end
  badger = lib
  local opts = {
    catalogue = catalogue(),
    filename = (options and options.filename) or model.filename,
    salt = (options and options.salt) or model.salt,
    failedListener = failedListener,
    cancelledListener = failedListener,
    debugMode = (options and options.debug) or model.debug,
  }
  local okInit, err = pcall(badger.init, opts)
  if not okInit then
    failed = true
    log("iap_badger.init failed: " .. tostring(err))
    return false
  end
  initialized = true
  log("catalogue: " .. table.concat((function()
    local names = {}
    for name in pairs(model.products or {}) do names[#names + 1] = name end
    table.sort(names)
    return names
  end)(), ", "))
  return true
end

local function ready()
  if not initialized and not failed then
    M:init()
  end
  return initialized and badger or nil
end

function M:canMakePurchases()
  local lib = ready()
  if lib == nil then
    return false
  end
  -- On the Simulator iap_badger never calls store.init (it fakes the store), so `store`'s own
  -- canMakePurchases flag stays false there. Ask iap_badger which store it decided to talk to
  -- instead of guessing from the environment.
  if model.debug then
    return true
  end
  if type(lib.getTargetStore) == "function" then
    local ok, target = pcall(lib.getTargetStore)
    if ok and target == "simulator" then
      return true
    end
  end
  local ok, store = pcall(require, "store")
  return ok and type(store) == "table" and store.canMakePurchases == true
end

-- M:buy(product) — product is a key from model.products.
function M:buy(product)
  local lib = ready()
  if lib == nil then
    return false
  end
  if product == nil or product == "" or (model.products or {})[product] == nil then
    log("no product named " .. tostring(product) .. " in components/store/model.lua")
    return false
  end
  local v = ui()
  if v then v:show(lib.getStoreName and lib.getStoreName() or "store") end
  lib.purchase(product, purchaseListener)
  return true
end
M.buyProduct = M.buy

-- kwik4's bookstore called this with an event carrying event.target.selectedBook.
function M:buyBook(event)
  local target = (event and event.target) or {}
  return M:buy(target.selectedBook or target.selectedPurchase or target.product)
end

function M:restore()
  local lib = ready()
  if lib == nil then
    return false
  end
  local v = ui()
  if v then v:show(lib.getStoreName and lib.getStoreName() or "store") end
  lib.restore(false, restoreListener, failedListener)
  return true
end
M.restorePurchases = M.restore

function M:getInventoryValue(name)
  local lib = ready()
  if lib == nil or name == nil then
    return nil
  end
  return lib.getInventoryValue(name)
end

function M:setInventoryValue(name, value)
  local lib = ready()
  if lib == nil or name == nil then
    return false
  end
  lib.setInventoryValue(name, value)
  return true
end

function M:removeInventoryValue(name)
  local lib = ready()
  if lib == nil or name == nil then
    return false
  end
  lib.removeInventoryValue(name, true)
  return true
end

function M:saveInventory()
  local lib = ready()
  if lib == nil then
    return false
  end
  lib.saveInventory()
  return true
end

-- M:isUnlocked(product) — the one question a page or a button asks. Both spellings accepted:
-- the catalogue key itself (what iap_badger writes), and kwik4's `unlock_<product>`.
function M:isUnlocked(product)
  if product == nil or product == "" then
    return false
  end
  return (self:getInventoryValue(product) or self:getInventoryValue("unlock_" .. product)) and true
    or false
end

-- --------------------------------------------------------------------------------------------
-- Debug helpers. On a device the purchase and restore calls above complete on their own; on the
-- Simulator (and on any build with `debug = true`) iap_badger asks a human which store response
-- to fake. These two functions produce the same end state without the question, so a sample
-- book can be measured headlessly. They are not a shortcut around the store: `grant` writes the
-- inventory entry the purchase listener would have written, and `simulateRestore` runs
-- iap_badger's own restore sweep (`fakeRestoreProducts`).

-- M:grant(product) — put one catalogue product in the inventory, as a successful purchase does.
function M:grant(product)
  if product == nil or product == "" then
    return false
  end
  self:init()
  M:setInventoryValue("unlock_" .. product, true)
  M:setInventoryValue(product, true)
  M:saveInventory()
  return self:isUnlocked(product)
end

-- M:simulateRestore() — the restore callback for every non-consumable product in the
-- catalogue, without asking which debug response to fake. iap_badger's own sweep
-- (`fakeRestoreProducts`) only fires listeners that `restore()` installed, so the inventory write
-- that iap_badger delegates to the project is repeated here — the same two lines the real
-- restoreListener runs.
function M:simulateRestore()
  local lib = ready()
  if lib == nil then
    return false
  end
  if type(lib.fakeRestoreProducts) == "function" then
    pcall(lib.fakeRestoreProducts)
  end
  for name, product in pairs(model.products or {}) do
    if (product.type or "non-consumable") == "non-consumable" then
      M:setInventoryValue(name, true)
      M:setInventoryValue("unlock_" .. name, true)
    end
  end
  M:saveInventory()
  return true
end

-- M:resetInventory() — delete this project's stored inventory, so a run starts from "nothing
-- bought". Debug only: it is the equivalent of deleting the app from a device.
function M:resetInventory()
  local lib = ready()
  if lib ~= nil then
    pcall(lib.emptyInventory, true)
    pcall(lib.saveInventory)
  end
  local path = system.pathForFile(model.filename or "kwik5-store.txt", system.DocumentsDirectory)
  if path then
    os.remove(path)
  end
  return true
end

return M
