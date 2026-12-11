#!/usr/bin/env python3
"""SnapMedia visual identity generator.

One geometry spec drives every asset: the launcher PNGs, the adaptive icon
vector layers, the notification icon, the splash logo, and the proof renders.
Nothing here is hand-typed twice, so the vectors and the PNGs cannot drift.

    python3 tool/branding/make_icons.py

Writes the artwork into android/app/src/main/res and leaves the preview renders
(icon at 48/72/192 px on a dark and a light launcher, the adaptive layers under
a circle and a squircle mask, and the splash at 1080x2340) in
build/branding-previews/. Needs Pillow.
"""
import os
from PIL import Image, ImageDraw, ImageFont

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RES = os.path.join(REPO, "android/app/src/main/res")
OUT = os.path.join(REPO, "build/branding-previews")

# ---------------------------------------------------------------- brand
TILE_RED = "#FF3B30"       # AppTheme.primaryRed
GLYPH_WHITE = "#FFFFFF"
DARK_BG = "#0E1013"        # AppTheme.darkBackground
LIGHT_LAUNCHER = "#FFFFFF"
DARK_LAUNCHER = "#121212"

# ---------------------------------------------------------------- geometry
# The download glyph on a 24x24 grid: shaft, chevron head, tray. Drawn as
# stroked polylines with round caps and round joins, which is exactly what a
# vector drawable with strokeLineCap/Join="round" renders.
STROKE = 2.55
SHAFT = [(12.0, 3.5), (12.0, 14.0)]
CHEVRON = [(7.2, 8.9), (12.0, 14.0), (16.8, 8.9)]
TRAY = [(5.2, 17.6), (5.2, 20.7), (18.8, 20.7), (18.8, 17.6)]
GLYPH = [SHAFT, CHEVRON, TRAY]


def ink_box(stroke=STROKE):
    """Ink bounding box of the stroked glyph on the 24 grid, caps included."""
    xs = [x for line in GLYPH for (x, _) in line]
    ys = [y for line in GLYPH for (_, y) in line]
    h = stroke / 2.0
    return (min(xs) - h, min(ys) - h, max(xs) + h, max(ys) + h)


INK = ink_box()
INK_W = INK[2] - INK[0]
INK_H = INK[3] - INK[1]
GRID_CENTER = ((INK[0] + INK[2]) / 2.0, (INK[1] + INK[3]) / 2.0)


def ink_radius(scale, stroke=STROKE):
    """Farthest ink pixel from the glyph centre, in grid units * scale."""
    worst = 0.0
    for line in GLYPH:
        for (x, y) in line:
            d = ((x - GRID_CENTER[0]) ** 2 + (y - GRID_CENTER[1]) ** 2) ** 0.5
            worst = max(worst, d * scale + stroke * scale / 2.0)
    return worst


def xform(scale, cx, cy):
    ox, oy = GRID_CENTER

    def f(x, y):
        return (cx + (x - ox) * scale, cy + (y - oy) * scale)

    return f


# ---------------------------------------------------------------- raster
SS = 8  # supersample factor


def draw_glyph(img, scale, cx, cy, stroke_px, color):
    d = ImageDraw.Draw(img)
    f = xform(scale, cx, cy)
    for line in GLYPH:
        pts = [f(x, y) for (x, y) in line]
        w = stroke_px
        d.line(pts, fill=color, width=int(round(w)), joint="curve")
        for (px, py) in (pts[0], pts[-1]):  # round caps
            r = w / 2.0
            d.ellipse([px - r, py - r, px + r, py + r], fill=color)
    return img


def glyph_layer(size_px, scale, stroke_px, color, cx=None, cy=None):
    """Transparent layer with the glyph centred."""
    ss = size_px * SS
    img = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    cx = ss / 2.0 if cx is None else cx * SS
    cy = ss / 2.0 if cy is None else cy * SS
    draw_glyph(img, scale * SS, cx, cy, stroke_px * SS, color)
    return img.resize((size_px, size_px), Image.LANCZOS)


def tile(size_px, radius_ratio=0.22, color=TILE_RED, scale=None, round_=False):
    """Full-bleed launcher tile with the white glyph."""
    ss = size_px * SS
    img = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if round_:
        d.ellipse([0, 0, ss - 1, ss - 1], fill=color)
    else:
        d.rounded_rectangle([0, 0, ss - 1, ss - 1], radius=radius_ratio * ss, fill=color)
    if scale is None:
        scale = 0.56 * size_px / INK_H
    draw_glyph(img, scale * SS, ss / 2.0, ss / 2.0, STROKE * scale * SS, GLYPH_WHITE)
    return img.resize((size_px, size_px), Image.LANCZOS)


# ---------------------------------------------------------------- vector
def path_data(line, scale, cx, cy, dp=2):
    f = xform(scale, cx, cy)
    pts = [f(x, y) for (x, y) in line]
    head = "M%s,%s" % (round(pts[0][0], dp), round(pts[0][1], dp))
    rest = "".join(" L%s,%s" % (round(x, dp), round(y, dp)) for (x, y) in pts[1:])
    return head + rest


def glyph_vector(width_dp, scale, stroke_dp, color):
    cx = cy = width_dp / 2.0
    paths = []
    for line in GLYPH:
        paths.append(
            '    <path\n'
            '        android:fillColor="#00000000"\n'
            '        android:strokeColor="%s"\n'
            '        android:strokeWidth="%s"\n'
            '        android:strokeLineCap="round"\n'
            '        android:strokeLineJoin="round"\n'
            '        android:pathData="%s" />'
            % (color, round(stroke_dp, 2), path_data(line, scale, cx, cy))
        )
    return "\n".join(paths)


def vector_doc(width_dp, height_dp, body):
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<!-- SnapMedia download glyph. Generated by the branding script; the\n'
        '     launcher PNGs come from the same geometry. -->\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="%sdp"\n'
        '    android:height="%sdp"\n'
        '    android:viewportWidth="%s"\n'
        '    android:viewportHeight="%s">\n'
        '%s\n'
        '</vector>\n' % (width_dp, height_dp, width_dp, height_dp, body)
    )


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        fh.write(text)


# ---------------------------------------------------------------- build
def main():
    # Adaptive icon: 108dp canvas, glyph kept inside the 66dp safe circle.
    fg_scale = 2.60
    r = ink_radius(fg_scale)
    assert r <= 33.0, "foreground ink escapes the 66dp safe circle: %.2f" % r
    print("adaptive foreground: ink radius %.2f dp of 33 dp safe circle" % r)

    write(
        os.path.join(RES, "drawable/ic_launcher_foreground.xml"),
        vector_doc(108, 108, glyph_vector(108, fg_scale, STROKE * fg_scale, GLYPH_WHITE)),
    )
    write(
        os.path.join(RES, "drawable/ic_launcher_monochrome.xml"),
        vector_doc(108, 108, glyph_vector(108, fg_scale, STROKE * fg_scale, GLYPH_WHITE)),
    )

    # Notification small icon: 24dp, alpha-only silhouette.
    write(
        os.path.join(RES, "drawable/ic_stat_download.xml"),
        vector_doc(24, 24, glyph_vector(24, 1.0, 2.0, GLYPH_WHITE)),
    )

    # Splash logo: the launcher tile at 160dp.
    tile_dp = 160
    splash_scale = 0.56 * tile_dp / INK_H
    radius = 0.22 * tile_dp
    r_, d_ = round(radius, 2), float(tile_dp)
    rect = (
        f"M{r_},0 H{d_ - r_} A{r_},{r_} 0 0 1 {d_},{r_} "
        f"V{d_ - r_} A{r_},{r_} 0 0 1 {d_ - r_},{d_} "
        f"H{r_} A{r_},{r_} 0 0 1 0,{d_ - r_} "
        f"V{r_} A{r_},{r_} 0 0 1 {r_},0 Z"
    )
    body = (
        '    <path\n'
        '        android:fillColor="%s"\n'
        '        android:pathData="%s" />\n%s'
        % (TILE_RED, rect, glyph_vector(tile_dp, splash_scale, STROKE * splash_scale, GLYPH_WHITE))
    )
    write(os.path.join(RES, "drawable/splash_logo.xml"), vector_doc(tile_dp, tile_dp, body))

    # Launcher PNGs at every density.
    densities = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    sizes = {}
    for name, px in densities.items():
        sq = tile(px)
        rd = tile(px, round_=True, scale=0.50 * px / INK_H)
        for fname, im in (("ic_launcher.png", sq), ("ic_launcher_round.png", rd)):
            p = os.path.join(RES, "mipmap-%s" % name, fname)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            im.save(p, optimize=True)
            sizes[p] = os.path.getsize(p)
        sizes["%s px" % px] = sizes[os.path.join(RES, "mipmap-%s" % name, "ic_launcher.png")]

    print("\nlauncher pngs:")
    for name, px in densities.items():
        for fname in ("ic_launcher.png", "ic_launcher_round.png"):
            p = os.path.join(RES, "mipmap-%s" % name, fname)
            print("  %-46s %3dpx %6d bytes" % (os.path.relpath(p, REPO), px, os.path.getsize(p)))

    # ------------------------------------------------------------ proof renders
    os.makedirs(OUT, exist_ok=True)
    for px in (48, 72, 192):
        icon = tile(px)
        for label, bg in (("dark", DARK_LAUNCHER), ("light", LIGHT_LAUNCHER)):
            canvas = Image.new("RGBA", (px, px), bg)
            canvas.alpha_composite(icon)
            p = os.path.join(OUT, "icon-%dpx-%s.png" % (px, label))
            canvas.convert("RGB").save(p, optimize=True)

    # Adaptive layers, masked the way a launcher masks them.
    dpi = 3
    cell = 108 * dpi
    labels = ["circle mask, dark", "circle mask, light", "squircle mask, dark", "monochrome, themed"]
    bgs = [DARK_LAUNCHER, LIGHT_LAUNCHER, DARK_LAUNCHER, "#2B303B"]
    gap, pad, cap = 24, 24, 34
    sheet = Image.new("RGB", (pad * 2 + cell * 4 + gap * 3, pad * 2 + cell + cap), "#0B0D10")
    fg = glyph_layer(cell, fg_scale * dpi, STROKE * fg_scale * dpi, GLYPH_WHITE)
    for i, (label, bg) in enumerate(zip(labels, bgs)):
        x0 = pad + i * (cell + gap)
        base = Image.new("RGBA", (cell, cell), bg)
        mask = Image.new("L", (cell, cell), 0)
        md = ImageDraw.Draw(mask)
        if i == 3:
            md.rectangle([0, 0, cell, cell], fill=255)
            tint = glyph_layer(cell, fg_scale * dpi, STROKE * fg_scale * dpi, "#F2F4F8")
            base.alpha_composite(tint)
        else:
            if i < 2:
                md.ellipse([0, 0, cell - 1, cell - 1], fill=255)
            else:
                md.rounded_rectangle([0, 0, cell - 1, cell - 1], radius=cell * 0.42, fill=255)
            layer = Image.new("RGBA", (cell, cell), TILE_RED)
            layer.alpha_composite(fg)
            base.paste(layer, (0, 0), mask)
        sheet.paste(base.convert("RGB"), (x0, pad))
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf", 20)
        except OSError:
            font = ImageFont.load_default()
        ImageDraw.Draw(sheet).text((x0, pad + cell + 8), label, fill="#8A93A0", font=font)
    sheet.save(os.path.join(OUT, "adaptive-108dp-masks.png"), optimize=True)

    # Splash render: 1080x2340 at 2.75x, the tile at 160dp centred.
    W, H, density = 1080, 2340, 2.75
    shot = Image.new("RGB", (W, H), DARK_BG)
    logo_px = int(round(160 * density))
    logo = tile(logo_px, scale=splash_scale * density)
    shot.paste(logo, ((W - logo_px) // 2, (H - logo_px) // 2), logo)
    shot.save(os.path.join(OUT, "splash-1080x2340.png"), optimize=True)

    print("\nproof renders:")
    for f in sorted(os.listdir(OUT)):
        print("  %-34s %6d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))


if __name__ == "__main__":
    main()
