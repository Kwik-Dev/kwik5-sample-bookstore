#!/usr/bin/env python3
"""Figures for docs/journey/bookstore.html — re-derivable, not re-shot.

  f1_status_before_after.jpg  two Simulator frames, same window/sandbox, 11:48 vs 11:54
                              (sources: /tmp/store-before.png, /tmp/store-after.png)
  f2_two_origins.jpg          one pass, two origins; counts grepped from /tmp/sim-rel.log
  f3_release_chain.jpg        #63 -> main -> develop -> tag -> asset; CLI #55 -> v0.2.8
                              (sources: `gh pr list`, `git log origin/main|develop`, `gh release view`)

Run: python3 figures/make_figures.py
"""
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SKILL = "/Users/ymmtny/.pi/agent/skills/journey-report"
FONT = "/System/Library/Fonts/Helvetica.ttc"


def font(size, bold=False):
    return ImageFont.truetype(FONT, size, index=1 if bold else 0)


def label(im, text, xy, size=22, fill=(30, 34, 40), bold=True):
    ImageDraw.Draw(im).text(xy, text, font=font(size, bold), fill=fill)


# --- f1: the same window before and after the install -------------------------------
def f1():
    before = Image.open("/tmp/store-before.png").convert("RGB")
    after = Image.open("/tmp/store-after.png").convert("RGB")
    scale = 2
    w, h = before.width * scale, before.height * scale
    before = before.resize((w, h), Image.LANCZOS)
    after = after.resize((w, h), Image.LANCZOS)
    pad, top, cap = 24, 44, 34
    out = Image.new("RGB", (w * 2 + pad * 3, h + top + cap + pad), "white")
    out.paste(before, (pad, top))
    out.paste(after, (pad * 2 + w, top))
    label(out, "11:48  before install — bookFree: update", (pad, 12), 22)
    label(out, "11:54  after install — bookFree: saved", (pad * 2 + w, 12), 22)
    label(out, "same Simulator window, same sandbox; the record went from {date} to {date, size}",
          (pad, h + top + 6), 17, (90, 96, 104), False)
    out.save(os.path.join(HERE, "f1_status_before_after.jpg"), "JPEG", quality=90)


# --- diagrams: HTML + inline styles, rendered at 2x ---------------------------------
def render(html, out_jpg, height):
    path = "/tmp/_fig.html"
    open(path, "w").write(html)
    png = "/tmp/_fig.png"
    subprocess.run(["bash", f"{SKILL}/scripts/render_page.sh", path, png, "1200", "2", str(height)],
                   check=True, capture_output=True)
    im = Image.open(png).convert("RGB")
    # crop to the last non-white row
    px = im.load()
    last = 0
    for y in range(im.height - 1, 0, -1):
        row = [px[x, y] for x in range(0, im.width, 40)]
        if any(p != (255, 255, 255) for p in row):
            last = y
            break
    im = im.crop((0, 0, im.width, min(im.height, last + 40)))
    im.thumbnail((1500, 1500), Image.LANCZOS)
    im.save(out_jpg, "JPEG", quality=90)


def box(title, sub, accent="#1f6feb"):
    return (f'<div style="border:1px solid #c9ced6;border-left:4px solid {accent};border-radius:8px;'
            f'padding:10px 14px;min-width:190px">'
            f'<div style="font:600 15px/1.4 -apple-system,Helvetica">{title}</div>'
            f'<div style="font:13px/1.45 ui-monospace,Menlo;color:#5b6470;margin-top:4px">{sub}</div></div>')


def f2():
    html = """<!doctype html><meta charset="utf-8">
<div style="font:14px/1.5 -apple-system,Helvetica,Arial;color:#1d2127;background:#fff;padding:26px 30px;width:1140px">
  <div style="font:600 13px/1.4 -apple-system;letter-spacing:.06em;color:#8a929c;text-transform:uppercase">one pass, two origins &nbsp;·&nbsp; released build 20261215-0517 &nbsp;·&nbsp; /tmp/sim-rel.log</div>
  <div style="display:flex;gap:14px;align-items:stretch;margin-top:16px">
    <div style="flex:1;border:1px solid #d7dce3;border-radius:10px;padding:14px">
      <div style="font:600 15px/1.4 -apple-system">model.URL</div>
      <div style="font:13px/1.5 ui-monospace,Menlo;color:#2b313a">http://localhost:8080/bookshop/</div>
      <div style="font:13px/1.5 ui-monospace,Menlo;color:#5b6470;margin-top:8px">bookFree/assets.json<br>bookFree/bg.png<br>bookFree/{images,audios}/*.zip</div>
      <div style="margin-top:10px;font:600 13px/1.4 -apple-system;color:#1a7f37">8 requests · no Authorization header</div>
    </div>
    <div style="align-self:center;font:600 22px/1 -apple-system;color:#8a929c">→</div>
    <div style="flex:1.1;border:1px solid #d7dce3;border-radius:10px;padding:14px;background:#fbfcfd">
      <div style="font:600 15px/1.4 -apple-system">downloadManager</div>
      <div style="font:13px/1.5 ui-monospace,Menlo;color:#2b313a">bookBase(book) · bookHeaders(book)</div>
      <div style="margin-top:8px;font:13px/1.45 -apple-system;color:#5b6470">assets.json, every &lt;assetDir&gt;/&lt;page&gt;.zip,<br>and the online bg.png all take the same path</div>
      <div style="margin-top:10px;font:600 13px/1.4 -apple-system;color:#8a5a00">403 → one retry · 401 → no retry</div>
    </div>
    <div style="align-self:center;font:600 22px/1 -apple-system;color:#8a929c">→</div>
    <div style="flex:1;border:1px solid #d7dce3;border-radius:10px;padding:14px">
      <div style="font:600 15px/1.4 -apple-system">bookOne.url</div>
      <div style="font:13px/1.5 ui-monospace,Menlo;color:#2b313a">kwik-bookshop-test.kwiksher.workers.dev/bookshop/</div>
      <div style="font:13px/1.5 ui-monospace,Menlo;color:#5b6470;margin-top:8px">Worker (HS256, sub=bookOne)<br>→ R2 bookshop-sandbox<br>key = request path minus "/"</div>
      <div style="margin-top:10px;font:600 13px/1.4 -apple-system;color:#1a7f37">4 requests · every one with Authorization</div>
    </div>
  </div>
  <div style="margin-top:14px;font:13px/1.45 -apple-system;color:#5b6470">
    <b>0</b> requests to the worker host named <span style="font-family:ui-monospace">bookFree</span> — the two origins are disjoint in that pass.
  </div>
</div>"""
    render(html, os.path.join(HERE, "f2_two_origins.jpg"), 420)


def f3():
    def chip(t, s, c="#1f6feb"):
        return (f'<div style="border:1px solid #c9ced6;border-top:3px solid {c};border-radius:8px;'
                f'padding:8px 11px;max-width:210px"><div style="font:600 13px/1.3 -apple-system">{t}</div>'
                f'<div style="font:12px/1.4 ui-monospace,Menlo;color:#5b6470">{s}</div></div>')
    arrow = '<div style="align-self:center;font:600 18px/1 -apple-system;color:#8a929c">→</div>'
    html = f"""<!doctype html><meta charset="utf-8">
<div style="font:13px/1.5 -apple-system,Helvetica;color:#1d2127;background:#fff;padding:24px 28px;width:1110px">
  <div style="font:600 12px/1.4 -apple-system;letter-spacing:.06em;color:#8a929c;text-transform:uppercase">release chain — gh pr list · git log · gh release view</div>
  <div style="display:flex;gap:9px;margin-top:14px;align-items:stretch">
    {chip("feat/bookstore-per-book-url-headers", "qlty · 7 files")}{arrow}
    {chip("PR #63", "squash → main")}{arrow}
    {chip("origin/main 470f5fe", "then merged back into develop (b6a9e83)")}{arrow}
    {chip("tag 20261215-0626", "release.yaml", "#1a7f37")}{arrow}
    {chip("kwik5-plugin.tgz", "release asset", "#1a7f37")}
  </div>
  <div style="display:flex;gap:9px;margin-top:12px;align-items:stretch">
    {chip("fix/bookserver-skip-empty-page-folders", "ylp + the two packer commits")}{arrow}
    {chip("PR #55", "squash → develop")}{arrow}
    {chip("tag v0.2.8", "Release workflow", "#1a7f37")}{arrow}
    {chip("kwik_0.2.8_*.tar.gz", "4 archives + checksums.txt", "#1a7f37")}
  </div>
  <div style="margin-top:13px;font:12px/1.5 -apple-system;color:#5b6470">
    Both tags are cut from <span style="font-family:ui-monospace">develop</span>: a tag carries the branch as it was, so 0517 predates #64 and #66.
  </div>
</div>"""
    render(html, os.path.join(HERE, "f3_release_chain.jpg"), 360)


if __name__ == "__main__":
    f1(); f2(); f3()
    for n in ("f1_status_before_after.jpg", "f2_two_origins.jpg", "f3_release_chain.jpg"):
        p = os.path.join(HERE, n)
        print(n, os.path.getsize(p) // 1024, "KB", Image.open(p).size)
