-- Model C glue for this sample: turn a verified store transaction into a token the gated bookshop
-- accepts (kwik5-document, advanced/bookstore/paid_iap).
--
-- OFF BY DEFAULT. Nothing here runs unless `model.entitlementURL` is set in App/bookstore.lua, so the
-- sample keeps working against `python3 -m http.server --directory BookServer` with no server at all.
--
--   model.entitlementURL = "http://127.0.0.1:8788"       -- cloudflare/entitlement, debug mode
--   model.books.bookOne.auth = function(book) return entitlement.authHeader(book) end
--
-- Identity (A2): this sample has no login, so it makes a per-install id at first launch and says so
-- plainly — it is what the server keys the grant to. It is weaker than a real account: the binding
-- that stops a replayed receipt is the store's own userId, which the entitlement service also records
-- when the store gives one (Apple appAccountToken, Google obfuscatedExternalAccountId).

local M = {}

local json = require("json")

local state = {
  model = nil,
  url = nil,
  user = nil,
  token = nil,
  expiresAt = 0,
  pending = false,
}

local REFRESH_MARGIN = 600 -- seconds before expiry at which the timer refreshes

local function readInstallId()
  local path = system.pathForFile("install_id.txt", system.ApplicationSupportDirectory)
  local fh = path and io.open(path, "r")
  if fh then
    local value = fh:read("*a")
    io.close(fh)
    if value and #value > 8 then
      return (value:gsub("%s+$", ""))
    end
  end
  -- first launch: an id, not a login. See the header.
  local id = ("u_%d_%d"):format(os.time(), math.random(100000, 999999))
  local out = path and io.open(path, "w")
  if out then
    out:write(id)
    io.close(out)
  end
  return id
end

local function storeToken(body)
  if type(body) ~= "table" or type(body.token) ~= "string" then
    return false
  end
  state.token = body.token
  state.expiresAt = tonumber(body.expiresAt) or (os.time() + 3600)
  return true
end

local function post(path, payload, onDone)
  local params = { progress = false, headers = { ["Content-Type"] = "application/json" } }
  network.request(state.url .. path, "POST", function(event)
    if event.isError then
      print("entitlement: network error", path)
      if onDone then onDone(false, nil) end
      return
    end
    local ok, body = pcall(json.decode, event.response or "")
    if onDone then onDone(event.status == 200 and ok and storeToken(body), event.status) end
  end, params, json.encode(payload))
end

-- Ask the service what this install already owns; 403 means nothing yet, which is not an error.
function M.refresh(onDone)
  if not state.url then
    if onDone then onDone(false, nil) end
    return
  end
  -- no &book=: the service answers with a token for what this user owns, scoped to one book
  local url = ("%s/entitlement?user=%s"):format(state.url, state.user)
  network.request(url, "GET", function(event)
    local ok, body = pcall(json.decode, event.response or "")
    local granted = event.status == 200 and ok and storeToken(body)
    if onDone then onDone(granted, event.status) end
  end, { progress = false })
end

-- The token a gated book needs, or nil. The plugin treats nil as a plain GET (401, book unreachable),
-- and calls this again before its single retry on 403 — so a refresh that landed in between makes the
-- retry succeed, and one that did not leaves the book unreachable with the dialog message. Both are
-- the designed behaviour; there is no synchronous network call here on purpose.
function M.authHeader(book)
  if not state.url or not state.token then
    return nil
  end
  return { Authorization = "Bearer " .. state.token }
end

function M.expiresAt()
  return state.expiresAt
end

function M.user()
  return state.user
end

-- A purchase or a restore: send the store's transaction once, keep the token.
function M.onPurchaseCompleted(event)
  if not state.url or type(event.transaction) ~= "table" then
    return
  end
  local txn = event.transaction
  if state.pending then
    return
  end
  state.pending = true
  local payload = {
    user = state.user,
    platform = system.getInfo("platform") == "android" and "google" or "apple",
    productId = event.product,
    receipt = txn.receipt or "",
    identifier = txn.identifier or txn.transactionIdentifier or "",
  }
  post("/entitlement", payload, function(granted, status)
    state.pending = false
    print("entitlement: purchase -> " .. tostring(status) .. (granted and " (token cached)" or ""))
  end)
end

function M.init(model)
  state.model = model
  state.url = model.entitlementURL
  if not state.url then
    return
  end
  state.user = readInstallId()
  Runtime:addEventListener("command:purchaseCompleted", M.onPurchaseCompleted)
  M.refresh()
  timer.performWithDelay(60000, function()
    if os.time() > (state.expiresAt - REFRESH_MARGIN) then
      M.refresh()
    end
  end, 0)  -- repeating
  print("entitlement: on, user " .. state.user .. ", service " .. state.url)
end

return M
