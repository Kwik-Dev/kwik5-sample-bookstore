-- In-App Purchase catalogue — the "Simple Unlock" products kwik4 kept in its Monetization tab.
--
-- This file and its neighbours are *project* glue, not plugin code: kwik4's tutorial told you to
-- edit `components/store/model.lua` (products) and `components/store/IAP.lua` (salt, debug) on
-- every device build, and kwik5 keeps that layout. The plugin only reaches them through
-- `components.store.IAP`:
--
--   a page's lock          → components/kwik/page_unlock.lua (plugin) reads unlock.product
--   Buy Product / Restore  → commands/kwik/purchaseAction.lua (plugin) calls IAP.buy / IAP.restore
--   a Buy button that hides itself after purchase (`buyProductHide` + `product` on a button
--   interaction) → components/kwik/layer_button.lua (plugin) asks IAP.isUnlocked
--
-- Add one entry per thing you sell. `key` is what a page or a Buy Product action names; the
-- per-store strings are the IDs you create in App Store Connect / Play Console / Amazon.

local M = {}

-- Where the inventory lives, inside system.DocumentsDirectory.
M.filename = "kwik5-store.txt"

-- CHANGE THIS PER SHIPPING BUILD. iap_badger hashes the inventory file with it, which is what
-- stops an inventory copied from another device (or from a debug build) from granting content.
M.salt = "change-me-per-shipping-build"

-- Debug mode. On the Simulator iap_badger always runs in debug mode, so purchases complete
-- without a store; on a device, `debug = true` does the same and shows a warning alert at boot.
M.debug = false

-- Simple Unlock products.
--
--   type      "non-consumable" (default: buy once, stays in the inventory) or "consumable"
--   apple     the App Store product identifier
--   google    the Play Console product identifier
--   amazon    the Amazon IAP SKU
--
-- A page lock and a Buy button name the key, never the store id:
--   unlock = { product = "page03", redirect = "page02" }
M.products = {
  page03 = {
    type = "non-consumable",
    apple = "com.kwiksher.sample.page03",
    google = "com.kwiksher.sample.page03",
    amazon = "com.kwiksher.sample.page03",
  },
}

-- Alerts, per language. A project with `language = ""` (single language) uses the "en" entry.
M.purchaseAlertMessages = { en = "Your purchase was successful" }
M.restoreAlertMessages = { en = "Your purchases are being restored" }
M.unavailableMessage = "Store purchases are not available, please try again later"

return M
