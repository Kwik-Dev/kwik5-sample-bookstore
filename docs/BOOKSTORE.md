# How this sample is put together

Three things live side by side in this repository, and it matters which one you are editing:

| where | what | editable? |
| --- | --- | --- |
| `Photoshop/` | the PSDs and the per-page `page.layers.yaml` lists the pipeline reads | yes — with `kwik script run create_layered_psd` or Photoshop |
| `Solar2D/App/` | the emitted app: page models, layer files and **the project glue** (`bookstore.lua`, `bookstoreStatus.lua`, `bookstoreNav.lua`, the page adapters) | yes — this is plain source |
| `Solar2D/lua_modules/kwiksher/` | the Kwik plugin: the bookstore store, its state machine, its views | **no** — compiled Lua 5.1 bytecode, and `/Solar2D/lua_modules` is gitignored, so it is installed by `kwik`, never vendored here |

That third row is the reason the two TODO features in the manual are implemented **around** the
store rather than inside it. `kwik` writes `Solar2D/lua_modules/kwiksher/` from the plugin release in
`.kwik/project.json`; every `.lua` under `components/bookstore/` in that tree is bytecode:

```
controller/{IAP,command,downloadManager,pageCommand}.lua
index.lua
model/base.lua
smc/{bookstoreFSM,bookstore_sm,statemap}.lua
view/{dialog,dialogUtil,index,marker,page_cutscene,spinner,thumbnail,thumbnailUtil}.lua
```

Only two files there are source: `smc/bookstore.sm` (the statechart the FSM was generated from) and
`smc/smc.command` / `smc.bat`. Regenerating the FSM needs `Smc.jar`, which is **not** in this
checkout, so `bookstoreFSM.lua` is effectively read-only here too.

## What lives where

**In the plugin, and therefore not editable from this project:**

- the store itself — `index.lua` writes the example `URL`/`TOC`/`books` onto the shared model when it
  is required, and `newBookstore(model)` wraps `pageCommand`;
- the state machine — `smc:getState().name`, `clickImage`, `startDownload`, `backThumbnail`,
  `showThumbnail(filter)`. Note that `showThumbnail` **does** carry a `filter` argument through
  `createThumbnail(filter)`, but `view/thumbnail.lua`'s `create` never reads it, so the argument is
  inert;
- the thumbnail, dialog and cut-scene views, `IAP`, `downloadManager`;
- the `dynamictext` layer class (`layers/<name>_dynamictext.lua` reads `properties.variable` through
  `UI:getVariable`).

**In this project, and therefore where new behaviour goes:**

- `Solar2D/App/bookstore.lua` — the model: the TOC book, the two books, `LIBRARY_PAGES`,
  `DIALOG_PAGES`. It requires `components.bookstore.index` **first** (which writes its own values)
  and then overwrites them, so this file is the last write.
- `Solar2D/App/bookstoreStatus.lua` — `statusOf(book, version)` → `saved|update|get|buy`,
  `statusLine()`, `booleans(book)`, `pending()`, `downloadAll(onDone)`. `purchased` is `nil` until
  iap_badger has inventory, which is why the table prints `?` for it off the store page.
- `Solar2D/App/bookstoreNav.lua` — `nav.open(book)` shows the cut-scene page, then dispatches the
  store's own switch event with `appName` **and** `gotoPage`; without `gotoPage` the store asks the
  current app for a view named after the book and raises.
- `Solar2D/App/bookTOC/components/{library,dialog,table,cutscene}/page/*.lua` — the page adapters
  (`page = { "<name>" }` in the page model). The lifecycle hook is `destroy`, not `toDispose`.
- `Solar2D/App/bookTOC/components/library/layers/*.lua` etc. — one file per PSD layer, with
  `layerProps` in **PSD pixels** (1920×1280); the content space is those numbers × 0.25 (480×320).
- `BookServer/bookshop/` — what the store fetches: `bookshop/<book>/{assets.json,images/*.zip,
  audios/*.zip,bg.png}`. It is written by the CLI, not by a project script:

  ```bash
  kwik script run pack_assets bookFree bookOne
  python3 -m http.server 8080 --directory BookServer
  ```

  Archives must be rooted at `<page>/`, or the runtime cannot move them into
  `Application Support/<book>/<asset>/`. There is no packer in this project: the template's
  `BookServer/compress_assets` app and the stand-in script that replaced it are both gone, and
  `pack_assets` ships with the CLI instead (D19 — one copy, never two).

## The library filter and the scroll views

Both are project code, for the same reason: the plugin's own versions are bytecode.

**Filter** — `App/bookstoreFilter.lua`. The store's state machine does carry a `filter`
argument (`showThumbnail(filter)` → `createThumbnail(filter)` → `view.thumbnail:create(filter)`),
but that view never reads it, so the filter is applied on top of the store instead: one tap
listener per filter label layer, and each book's own layers (`<book>Icon`, `<book>Label`) are shown
or hidden by `keep(book)`, which asks `bookstoreStatus.statusOf` — the same call the status line
uses. `update` counts as downloaded, `buy` is the only "not purchased" state (`get` is already
bought, just not on the device). The accent plate `filterOn` moves under the active label. The mode
lives in the module, so it survives leaving the library and coming back (`filter.attach` re-applies
it from the page's `didShow`).

**Scroll** — `App/bookstoreScroll.lua`. The plugin does ship a `scroll` layer class, but it is a
`widget.newScrollView` whose content comes from the PSD group it was exported with, and the table's
rows are built at runtime, so they cannot go into it. The module scrolls a *list of existing
objects* instead: nothing is reparented, no names change, and every tap listener stays on the object
it was put on. The finger drags the page's own `bg` layer, so a tap that starts on a row or a cover
still taps; a drag that starts on empty page scrolls. Offsets are clamped at both ends, and the
whole path lives in `scrollBy()`, which the touch listener and a test probe both call.

Coordinates: page layers are positioned in design px inside a scene group the editor has scaled
(`UI.sceneGroup.xScale` is 2 here), so a finger's content-px movement is worth `1/xScale` design px.

There is no stencil in the preview, so a row scrolled out of the window is hidden by visibility
(`clip = function(obj) … end`) rather than masked.

What each page does with it:

| page | driver | content | does it ever scroll? |
| --- | --- | --- | --- |
| library | `bg` | the grid block (`rect3`…`rect12`, the two covers, `bookOneLabel`), 263 design px in a 263 px window | not with this page model — the twelve cells fit exactly; a model with more rows would |
| table | `bg` | the rows, `ROW_FIRST + 30·n` design px in a 90…300 window | yes, past about seven books (verified with a temporary eight-row probe: `docs/img/table-scroll-before.png` / `-after.png`) |

## Editor-preview rules that cost time

These are behaviour of the preview (the Kwik editor inside the Simulator), not of Solar2D:

- **`display.newText` created from a page component does not draw.** Image fills and `ImageRect`s
  do. That is why the table page and the cut scene are pre-rendered images
  (`assets/images/table/*.png`, `assets/images/textLabels/*.png`) and every cell is a
  `display.newImageRect`, never a text object.
- **Build in `didShow`, not `create`.** Objects created during a page's `create()` are in the group
  before it is on stage and are not drawn. `statusTable.lua` builds in `didShow` for exactly this
  reason.
- **The scene group is scaled and offset.** `UI.sceneGroup` carries `xScale` and
  `x = -contentWidth/2`, so a layer's own coordinates are not screen coordinates. Page objects are
  placed relative to the page's own `bg` layer:
  `ox = bg.x - bg.width/2`, then `at(dx, dy) = dx + ox, dy + oy`, with `dx`/`dy` in the 480×320
  design space.
- **A `dynamictext` layer reads its string from a page variable** named in `properties.variable`,
  supplied in the component's `init` (which runs before the layers are created). Assigning `.text`
  on the layer object afterwards works for an ordinary text layer (`statusTxt`) but not for a
  `dynamictext` class.
- **`kwik interact send <name>`** only reaches *layer* objects (`UI.layers`), not objects a page
  built at runtime — which is why the table registers its own nodes on the scene group
  (`group[key] = obj`) and why a temporary `timer.performWithDelay` probe is sometimes the only way
  in.

## Simulator environment

- The installed editor skins are **mislabeled**: `kwikEditorLandscape` declares 590×960 and opens
  as a **960×590 landscape** window (Solar2D rotates it, because `build.settings` asks for
  `landscapeRight`), while `kwikEditorLandscape960x590` declares 960×590 and opens as a 590×960
  **portrait** window that crops the page. Use `kwikEditorLandscape`. The Simulator remembers the
  skin in `defaults read com.coronalabs.Corona_Simulator skin` and ignores `-skin` afterwards, so
  switch it there.
- Those 960×590 windows are 50 px too short for a 480×320 page, and `scale = "adaptive"` fills the
  window, so **25 px are cropped off the top and the bottom** of every page — the library's status
  line and its `Restore` plate sit on the clipped edge. This project ships a 960×640 skin (exactly
  3:2, the page at scale 2) instead:

  ```bash
  kwik script run --script Scripts/editor_skin.py editor_skin
  kwik run
  ```

  That writes `~/Library/Application Support/Corona/Simulator/Skins/kwikEditorBookstore.lua` and
  selects it in the Simulator's preferences; nothing in this repository depends on it, and
  `--uninstall` removes the file again. Do not reach for `scale = "letterbox"` — it magnifies the
  page instead of fitting it.
- `kwik screenshot` reports a size that does not track the content 1:1 (480×295 for a 960×590
  window). Do not derive layout from its pixels; capture the window with
  `screencapture -o -l<windowid>` or print `obj:localToContent(0,0)`.
- The preview draws its own editor panel over the top-left of the page (a small file list and a
  green crosshair); it is not part of the page.

## Where the bookshop lives

`BookServer/bookshop/` in this repo is the same tree a deployment's bucket holds. In Kwik Cloud that
is R2 `bookshop` (production) and `bookshop-sandbox` (the test bed), both private, and the object key
is the request path minus its leading slash:

```
GET /bookshop/bookOne/assets.json       -> bookshop/bookOne/assets.json
GET /bookshop/bookOne/images/page1.zip  -> bookshop/bookOne/images/page1.zip
```

Books are inventory, not artifacts — nothing from a book belongs in the render buckets (`kwik`,
`kwik-sandbox`), whose `art/` objects expire after 30 days by design; neither bookshop bucket has a
lifecycle rule. A Worker is the only way into a private bucket, and it is what checks the
`Authorization` header the store sends for a gated book: [`cloudflare/`](../cloudflare) in this
repository is a working one — the Worker, the upload and wipe scripts, and the 401/403/404/200
assertions — with its own README.

## Iterating on the plugin itself

`Solar2D/lua_modules/kwiksher` may be a symlink to the plugin checkout, so the project runs the
plugin's live `.lua` source instead of the installed bytecode: edit the plugin, reload the
Simulator, no build step. While that symlink exists, `kwik install` / `kwik update` write into the
checkout, i.e. over its source — remove the symlink (or restore the real directory) before
installing. A bytecode tree kept beside it as `kwiksher.installed-<timestamp>` is what to restore.

## Downloads, and the state a download leaves behind

`status.downloadAll()` walks the books through the store's own transitions
(`smc:clickImage` → `smc:startDownload` → `smc:backThumbnail`), one at a time; a book that is
paid for but not on the device is the only thing it will fetch (`pending()`), and a book that is
already downloaded — including one that reads as `update` — is skipped.

A download started that way leaves `Application Support/<book>_assets.json` with `date` but **no**
`size` per asset. `downloadManager.isUpdateAvailable` compares both against the server's
`assets.json`, so a book that was just fetched reads as `update` … forever: `pending()` only lists
books that are not downloaded, so "Download all" never revisits it. `bookstoreStatus.reconcile(book)`
fills the sizes in from the copy the download manager fetched into the sandbox's `tmp/`, and
`statusOf` calls it once per book when it first sees that `update` on a downloaded book. With it,
the run above ends on `bookFree: saved` (`docs/img/library-after-download.png`); without it, on
`bookFree: update`.

Two things to know when reading that file's code: the sandbox paths come back as **path objects**
in Solar2D 3.0 (`tostring()` them), and `system.TemporaryDirectory` is the OS temp dir, not the
sandbox's `tmp/` — that one is `system.ApplicationSupportDirectory .. "/../tmp"`.

## Known store bugs

- `NetworkMap.Downloading:Entry` calls `ctxt:startDownload()` **without a book**, so every download
  logs `Error smc:startDownload id is null` plus a traceback. The download it was starting has
  already started; it is noise, but it is a plugin bug.
- Undefined transitions raise (`StoreManagerState:Default`). A download must go
  `smc:clickImage(book)` → `smc:startDownload(book, version)` → `smc:backThumbnail()`.
- Stale download state makes a correct download look broken. Clear
  `~/Library/Application Support/Corona Simulator/<SANDBOX>/Application Support/<book>_assets.json`,
  `…/Application Support/<book>/` and `…/tmp/downloadable_<book>.json` before testing `downloadAll`.

## The store's GUI, element by element

Each figure is a whole-window capture with numbered callouts and the legend beside it.

| figure | what it labels |
| --- | --- |
| `docs/img/kwik5-library-elements.png` | filter bar, restore plate, book cell and cover, status line, the preview's own panel, the empty cells |
| `docs/img/kwik5-filter-states.png` | the three filter states side by side: All / Downloaded / Not purchased |
| `docs/img/kwik5-table-elements.png` | title, column headers, name column, value cells, actions |
| `docs/img/kwik5-cutscene-elements.png` | the cut scene: scrim, spinner, loading text, the name plate from `textLabels.psd` |
| `docs/img/kwik5-dialog-elements.png` | the store's purchase dialog: Close, thumbnail, state plates, the red update marker, `infoTxt` |
| `docs/img/kwik5-textlabels-plates.png` | the two `textLabels.psd` plates the app actually reads |

Two things those figures make visible, both fixed for this sample:

- `textLabels.psd` is **only** read for `nameBookFree` / `nameBookOne`. The other nine plates are
  library art: every page rasterises its own words (`library.psd`'s `restoreBtn`, `table/restore.png`,
  `table/downloadAll.png`, `table/back.png`, `page_custscene/loadingTxt.png`).
- the name plates are dark on white, so on the cut scene's near-black scrim they were invisible until
  the page put a light chip behind them (`components/cutscene/page/cutscene.lua`).

Both PSDs' words are rasterised without their plate padding (`padding_x`/`padding_y: 0` and
`line_height: 1.0` in their layer lists), because the rasteriser shrinks a font until its wrapped
block fits the box *minus* the padding: with the defaults the words came out at about 13 px inside
56 px plates. `Scripts/cut_plates.py` is what cuts a PSD build into `assets/images/<page>/` at
@1x/@2x/@4x.

## Screenshots

`docs/img/` holds whole-window captures (not `kwik screenshot`):

| file | what |
| --- | --- |
| `library-baseline.png` | the library page as this sample shipped it — 3×4 grid, two book thumbnails, status line, no filter |
| `library-filter-all.png` | the filter bar in the 960×640 window, `All`: both books |
| `library-filter-downloaded.png` | `Downloaded`: only `bookFree` (saved); `bookOne` is still `buy` |
| `library-filter-notpurchased.png` | `Not purchased`: only `bookOne` |
| `library-after-download.png` | the library after `downloadAll` fetched `bookFree`: `bookFree: saved  bookOne: buy` |
| `table-baseline.png` | the table page: one row per book, the four store states as columns |
| `table-scroll-before.png` / `-after.png` | the table's scroll view exercised with a temporary eight-row probe: the list at the top, then clamped at its end with the rows above the window hidden |

## Store purchases, verified (model C)

A paid book is only as private as the check that produced the buyer's token. This sample ships the
optional half: `cloudflare/entitlement/` verifies an App Store / Play transaction once, keeps the
grant, and mints a short-lived HS256 token that `cloudflare/` (the gate) checks.

It is **off by default**. Set `model.entitlementURL` in `App/bookstore.lua` — `App/entitlement.lua`
then POSTs each purchase's transaction, caches the token, and `bookOne.auth` returns it. Leave it nil
and the sample is what it was: `BookServer/` under `python3 -m http.server`, no server-side logic at
all. Identity is a per-install id, which the page says plainly is weaker than a login.

```bash
node cloudflare/entitlement/scripts/proof.mjs    # the whole chain, against local wrangler devs
```

Design and requirements: the manual's *Store Purchases, Verified* (advanced/bookstore/paid_iap).
