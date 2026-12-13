# Third-party notices

Kwik 5 projects ship other people's Lua in `Solar2D/lua_modules/`, and a project built from
this template carries that code into an app the user distributes. This file lists every entry,
the licence it is under and where it came from, so the notices travel with the code they belong
to.

`Solar2D/README.md` has the older, shorter list (7 libraries, inherited from `kwik4tmplt`). This
file supersedes it: it covers everything `lua_modules/` actually contains, including the entries
whose licence is not stated anywhere in the file yet.

Three sections, because the entries are in three different states:

| section | meaning |
|---|---|
| [Stated in the file](#stated-in-the-file) | the file (or its rockspec) carries the licence; nothing to verify |
| [Author known, licence not stated](#author-known-licence-not-stated) | the copyright holder is identifiable but the licence is not in the file — the usual answer is the upstream project's |
| [Origin not recorded](#origin-not-recorded) | nothing in the file names an author or a licence; these need a line each before a release that claims complete attribution |

Corrections are welcome: open an issue, or send the missing line with the upstream URL.

## Stated in the file

| entry | author | licence | upstream |
|---|---|---|---|
| `dmc_gesture.lua`, `dmc_multitouch.lua`, `dmc_touch.lua`, `dmc_touchmanager.lua`, `dmc_utils.lua` | David McCuskey | MIT, © 2011–2014 David McCuskey | <https://github.com/dmccuskey/DMC-Corona-Library> |
| `gtween.lua` | Josh Tynjala; based on GTween by Grant Skinner; easing equations by Robert Penner | MIT, © 2011 Josh Tynjala / © 2009 Grant Skinner | <https://github.com/joshtynjala/gtween.lua> |
| `iap_badger.lua` | The Happy Mongoose Company Ltd | MIT, © 2015/16 | <https://github.com/happymongoose/iap_badger> |
| `inspect.lua` | Enrique García Cota (kikito) | MIT | <https://github.com/kikito/inspect.lua> |
| `lunatest.lua` | Scott Vokes | MIT, © 2009 Scott Vokes | — |
| `lustache.lua`, `lustache/` | Olivine Labs, LLC | MIT, © 2013 Olivine Labs, LLC | <https://github.com/Olivine-Labs/lustache> |
| `materialui/` | Anedix Technologies, Inc. | MIT, © 2016 | — |
| `metalua.lua`, `metalua/`, `checks.lua` | Fabien Fleutot and others | Eclipse Public License 1.0, © 2006–2013 | <https://github.com/fab13n/metalua> |
| `formatter.lua` | Sierra Wireless and others | Eclipse Public License 1.0, © 2011, 2014 | <http://www.eclipse.org/legal/epl-v10.html> |
| `nanostores/` | cmgriffing — a Lua port of [nanostores](https://github.com/nanostores/nanostores) | MIT (stated in `nanostores_lua-0.0.6-1.rockspec`) | <https://github.com/cmgriffing/nanostores_lua> |
| `spyric/` | Spyric | MIT (stated in each file's header) | — |

Two entries in `Solar2D/README.md` are **no longer shipped** and are kept there for history only:
`page_curl` (Steven Johnson) and The State Machine Compiler (<http://smc.sourceforge.net>) — neither
file is in `lua_modules/` any more.

## Author known, licence not stated

The copyright holder is named in the file but the licence is not. Nothing here should be treated as
permission until the upstream licence is confirmed and written down.

| entry | what the file says |
|---|---|
| `btween.lua` | Josh Tynjala's bTween; "modified by Alex" (2012-04-14, 2013-09-04) and by Kwiksher. Its sibling `gtween.lua` is MIT, which is the likely answer, but the file does not say so. |
| `colorPicker.lua` | © 2014 Jason Schroeder, <http://www.jasonschroeder.com> |
| `com/gieson/` | © 2012 Mike Gieson |
| `pretty/json.lua` | © 2018, Souche Inc. |
| `robotlegs/` | Robotlegs for Corona, © 2015 Jesse Warden, <https://github.com/JesterXL/Robotlegs-for-Corona> |
| `syncSound.lua` | "Electric Eggplant's Synchronised Text to Speech framework" (David Fox / Electric Eggplant), <https://github.com/DoubleSlashDesign2/syncSound> |

## Origin not recorded

No author, copyright or licence anywhere in the file or its directory. Each needs one line from its
upstream before the notice can be called complete.

| entry | what is known |
|---|---|
| `Callbacks.lua`, `Deferred.lua` | Lua ports of jQuery's Callbacks/Deferred from a Codea forum thread, <http://codea.io/talk/discussion/2510/lua-implementations-of-jquery-s-callbacks-and-deferred> |
| `align.lua` | <https://github.com/daramasala/Align> — the repository has no licence file |
| `convertcolor.lua` | a gist, <https://gist.github.com/marceloCodget/3862929> |
| `dragitemscrollview.lua` | — |
| `shapes.lua` | — |
| `slider.lua` | from a Solar2D forum thread, <https://forums.solar2d.com/t/creating-a-material-ui-inspired-slider/356594> |
| `transition2.lua`, `transition2lib/` | an extensible wrapper around Corona's `transition` library; no author recorded |
| `sg/` | — |
| `wildcard.lua` | — |

## Kwik's own code in `lua_modules/`

Not third-party: `index.lua` (the `require` shim), `kNavi.lua`, `transitionfilter.lua`
("Code created by Kwik — Copyright: kwiksher.com") and `kwiksher/` (the plugin). These are covered by
this repository's [LICENSE](LICENSE).

## Licence texts

### MIT

Every MIT entry above carries its own copyright line, listed in the table. The permission text is the
same for all of them:

```
Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
associated documentation files (the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge, publish, distribute,
sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial
portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES
OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

### Eclipse Public License 1.0

`metalua.lua`, `metalua/`, `checks.lua` and `formatter.lua` are under the EPL 1.0. The full text is at
<http://www.eclipse.org/legal/epl-v10.html>, and it is also shipped verbatim in each of those files'
headers. Source for the EPL-covered files is available on request; the upstream projects are linked
above.

## Solar2D itself

The Solar2D runtime, its plugins and the libraries bundled with a build are covered by Solar2D's own
licence, which the packager writes into the app it produces as
`Corona3rdPartyLicenses.txt`. That file is about the engine, not about anything in `lua_modules/`.
