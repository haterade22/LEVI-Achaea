#!/usr/bin/env python3
"""Render the side stats panel (the Limb Counter window, tarc.write) before and after the 2026-12-07 redesign.

A static picture for the maintainer's look, made without Mudlet: each line is a list of (text, fg, bg) cells, as
cecho/decho would draw them in a MiniConsole. The data is the maintainer's screenshot of 2026-12-07 (image 41).
Run: C:/Python314/python.exe -B docs/design/stats_panel_render.py  -> docs/design/stats-panel-2026-12-07.html
"""
import html
import os

W = 34                      # columns of the panel at 12 pt (the screenshot's widest line is 34)
BG = (0, 0, 0)
GREY, WHITE = (190, 190, 190), (255, 255, 255)
EMPTY = (48, 48, 48)

# S.DAMAGE (047_Style.lua:104-108), unchanged: the Taken rows keep their colours.
DMG = {"magical": (186, 85, 211), "fire": (178, 34, 34), "physical blunt": (211, 211, 211), "cold": (173, 216, 230),
       "psychic": (147, 112, 219), "electricity": (255, 255, 0), "asphyxiation": (105, 105, 105),
       "physical cutting": (211, 211, 211), "poison": (50, 205, 50), "unblockable": (255, 255, 255),
       "raw": (188, 143, 143)}
TAKEN = [("magical", "172k", "21%"), ("fire", "125k", "15%"), ("physical blunt", "107k", "13%"),
         ("cold", "102k", "13%"), ("psychic", "93k", "11%"), ("electricity", "86k", "11%"),
         ("asphyxiation", "47k", "6%"), ("physical cutting", "32k", "4%"), ("poison", "20k", "2%"),
         ("unblockable", "19k", "2%"), ("raw", "5k", "1%")]

# The proposed closed table "Vitals" (style-guide section 12): each word always shown beside its bar.
VITAL = {"HP": (200, 50, 50), "MP": (50, 110, 230), "WP": (150, 80, 220), "EP": (215, 170, 40)}
RAGE, XP = (235, 125, 55), (95, 200, 235)
CAUTION = (255, 176, 0)     # CAUTION role (style-guide section 2): HIT AND RUN
HEAD_BG, BODY_BG, EDGE = (38, 38, 52), (16, 16, 22), (70, 70, 95)


def line(*cells):
    return list(cells)


def pad(cells, bg=BG):
    n = sum(len(t) for t, _, _ in cells)
    return cells + [(" " * max(0, W - n), WHITE, bg)]


# ------------------------------------------------------------------ before: the panel today (image 41)
def before():
    green = (0, 255, 0)
    out = [line(("Target: ", GREY, BG), ("657371", WHITE, BG)), []]
    for v in ("HP", "MP", "WP", "EP"):
        out.append(line(("   %-4s " % v, GREY, BG), (" " * 10, WHITE, green), (" 100%", WHITE, BG)))
    out.append(line(("   Rage ", GREY, BG), ("35", WHITE, BG), ("    XP ", GREY, BG), ("53.03%", WHITE, BG)))
    out.append([])
    out.append(line(("   -- DPS ------------", GREY, BG)))
    out += [line(("   Now   ", GREY, BG), ("165.6/s 10s", WHITE, BG)),
            line(("   Avg   ", GREY, BG), ("4119.5/s fighting", WHITE, BG)),
            line(("   Total ", GREY, BG), ("3,288,065", WHITE, BG)), []]
    out.append(line(("   -- Taken ----------", GREY, BG)))
    out.append(line(("   total ", GREY, BG), ("808,070  676 hits", WHITE, BG)))
    for name, amt, pct in TAKEN:
        c = DMG[name]
        out.append(line(("   %-18s%5s " % (name, amt), c, BG), ("%4s" % pct, GREY, BG)))
    out += [[], line(("   -- Session --------", GREY, BG)),
            line(("   Kills ", GREY, BG), ("39", WHITE, BG), ("   Crits ", GREY, BG), ("457", WHITE, BG)),
            line(("   Gold  ", GREY, BG), ("9,628", WHITE, BG)),
            line(("   Time  ", GREY, BG), ("1h01m  38/h", WHITE, BG)), [],
            line(("   -- Mob Dmg --------", GREY, BG)),
            line(("   Min:  ", GREY, BG), ("13", WHITE, BG)), line(("   Max:  ", GREY, BG), ("855", WHITE, BG)),
            line(("   Hits: ", GREY, BG), ("30", WHITE, BG)), [],
            line(("   Mob  ", GREY, BG), (" " * 4, WHITE, WHITE), (" " * 6, WHITE, EMPTY), (" 44%", WHITE, BG))]
    return out


# ------------------------------------------------------------------ after: the proposal
def bar(word, pct, gap):
    c = VITAL[word]
    fill = round(pct / 10)
    low = pct < 33
    cells = [(" %-3s" % word, tuple(min(255, x + 40) for x in c), BG), (" ", WHITE, BG),
             (" " * fill, WHITE, c), (" " * (10 - fill), WHITE, EMPTY),
             (" %3d%%" % pct, (255, 96, 96) if low else WHITE, BG)]
    if low:
        cells.append((" LOW", (255, 96, 96), BG))
    rows = [pad(cells)]
    if gap:
        rows.append([])
    return rows


def head(title, right=""):
    text = " " + title
    return [(" ", WHITE, EDGE), (text + " " * (W - 1 - len(text) - len(right)) + right, WHITE, HEAD_BG)]


def body(*cells):
    row = [(" ", WHITE, EDGE)] + list(cells)
    return pad(row, BODY_BG)


def kv(label, value, unit=""):
    return body((" %-7s" % label, GREY, BODY_BG), ("%12s" % value, WHITE, BODY_BG), ("  " + unit, GREY, BODY_BG))


def after(gap):
    out = [line(("Target: ", GREY, BG), ("657371", WHITE, BG)),
           line(("Doing:  ", GREY, BG), ("HIT AND RUN", CAUTION, BG), (", healing", GREY, BG)), []]
    for v, p in (("HP", 100), ("MP", 100), ("WP", 100), ("EP", 100)):
        out += bar(v, p, gap)
    if not gap:
        out.append([])
    out.append(line(("    Rage ", GREY, BG), ("35", RAGE, BG), ("      XP ", GREY, BG), ("53.03%", XP, BG)))
    out.append([])
    out.append(head("DPS"))
    out += [kv("Now", "165.6/s", "10 s"), kv("Avg", "4,119.5/s", "fighting"), kv("Total", "3,288,065"), []]
    out.append(head("TAKEN", "808,070 / 676 hits "))
    for name, amt, pct in TAKEN:
        c = DMG[name]
        out.append(body((" %-17s" % name, c, BODY_BG), ("%6s" % amt, c, BODY_BG), ("%6s" % pct, GREY, BODY_BG)))
    out += [[], head("SESSION"), kv("Kills", "39", "crits 457"), kv("Gold", "9,628"), kv("Time", "1h01m", "38 kills/h"),
            [], head("MOB DAMAGE"), kv("Min", "13"), kv("Max", "855"), kv("Hits", "30"), [],
            pad([(" Mob ", GREY, BG), (" " * 4, WHITE, WHITE), (" " * 6, WHITE, EMPTY), (" 44%", WHITE, BG)])]
    return out


# ------------------------------------------------------------------ HTML
def rgb(c):
    return "rgb(%d,%d,%d)" % c


def panel(rows, font):
    out = ['<pre class="p" style="font-family:%s">' % font]
    for cells in rows:
        if not cells:
            out.append("\n")
            continue
        for text, fg, bg in cells:
            out.append('<span style="color:%s;background:%s">%s</span>' % (rgb(fg), rgb(bg), html.escape(text)))
        out.append("\n")
    out.append("</pre>")
    return "".join(out)


def main():
    cols = [("Before (today, Bitstream Vera Sans Mono 12)", before(), "'Bitstream Vera Sans Mono', monospace"),
            ("After A: Consolas, no gap rows", after(False), "Consolas, monospace"),
            ("After B: Cascadia Mono, a gap between bars", after(True), "'Cascadia Mono', monospace"),
            ("After C: Consolas, a gap between bars", after(True), "Consolas, monospace")]
    parts = ["<!DOCTYPE html><html><head><meta charset='utf-8'><title>Stats panel 2026-12-07</title><style>",
             "body{background:#111;color:#ddd;font-family:Segoe UI,sans-serif;margin:16px}",
             ".row{display:flex;gap:18px;flex-wrap:wrap;align-items:flex-start}",
             ".c h3{font-size:13px;font-weight:600;margin:0 0 6px}",
             ".p{background:#000;font-size:16px;line-height:1.2;margin:0;padding:10px;border:1px solid #333}",
             "</style></head><body><h2>Side stats panel: before and after (a render, not Mudlet)</h2>",
             "<p>Same data as the screenshot of 2026-12-07. Pick a column, or say what to change. "
             "The Doing line shows the swarm's state; HIT AND RUN is an example.</p><div class='row'>"]
    for title, rows, font in cols:
        parts.append("<div class='c'><h3>%s</h3>%s</div>" % (html.escape(title), panel(rows, font)))
    parts.append("</div></body></html>")
    dst = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stats-panel-2026-12-07.html")
    with open(dst, "w", encoding="utf-8", newline="\n") as f:
        f.write("".join(parts))
    print(dst)
    png(dst[:-5] + ".png")


def png(dst):
    """The same four panels as one picture, drawn with the real font files (PIL). Bitstream Vera Sans Mono is not
    installed in Windows (Mudlet carries its own), so the Before panel uses Lucida Console as the nearest stand-in."""
    from PIL import Image, ImageDraw, ImageFont
    fonts = [("Before (today; Lucida Console stands in for Bitstream Vera)", before(), "lucon.ttf"),
             ("After A: Consolas, no gap rows", after(False), "consola.ttf"),
             ("After B: Cascadia Mono, gaps", after(True), "CascadiaMono.ttf"),
             ("After C: Consolas, gaps", after(True), "consola.ttf")]
    size, pad_px, gap_px = 16, 10, 24
    panels = []
    for title, rows, ttf in fonts:
        font = ImageFont.truetype(os.path.join("C:/Windows/Fonts", ttf), size)
        cw = font.getbbox("M")[2]
        lh = int(size * 1.25)
        img = Image.new("RGB", (W * cw + 2 * pad_px, (len(rows) + 2) * lh + 2 * pad_px), BG)
        d = ImageDraw.Draw(img)
        d.text((pad_px, pad_px), title, fill=(200, 200, 200), font=ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 13))
        y = pad_px + 2 * lh
        for cells in rows:
            x = pad_px
            for text, fg, bg in cells:
                w = len(text) * cw
                if bg != BG and w > 0:
                    d.rectangle([x, y, x + w - 1, y + lh - 1], fill=bg)
                d.text((x, y + 1), text, fill=fg, font=font)
                x += w
            y += lh
        panels.append(img)
    out = Image.new("RGB", (sum(p.width for p in panels) + gap_px * (len(panels) + 1),
                            max(p.height for p in panels) + 2 * gap_px), (17, 17, 17))
    x = gap_px
    for p in panels:
        out.paste(p, (x, gap_px))
        x += p.width + gap_px
    out.save(dst)
    print(dst)


if __name__ == "__main__":
    main()
