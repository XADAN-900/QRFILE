import random, sys
from PIL import Image, ImageDraw, ImageFilter

S = 1024
def gradient(size, stops):
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            for i in range(len(stops) - 1):
                t0, c0 = stops[i]; t1, c1 = stops[i + 1]
                if t0 <= t <= t1:
                    k = (t - t0) / (t1 - t0)
                    px[x, y] = tuple(int(c0[j] + (c1[j] - c0[j]) * k) for j in range(3))
                    break
    return img

STOPS = [(0, (30, 27, 75)), (0.55, (79, 70, 229)), (1, (6, 182, 212))]

def motif(size, scale):
    """Beyaz belge silueti + içinde QR deseni; şeffaf zemin."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = size / 2
    w, h = size * 0.50 * scale, size * 0.62 * scale
    x0, y0 = c - w / 2, c - h / 2
    x1, y1 = x0 + w, y0 + h
    fold = w * 0.26
    # gölge
    sh = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([x0 + 10, y0 + 22, x1 + 10, y1 + 22], radius=w * 0.08, fill=(0, 0, 0, 110))
    sh = sh.filter(ImageFilter.GaussianBlur(size * 0.025))
    layer = Image.alpha_composite(layer, sh)
    d = ImageDraw.Draw(layer)
    # belge (sağ üst köşe katlanmış)
    r = w * 0.08
    d.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=(255, 255, 255, 255))
    d.polygon([(x1 - fold, y0 - 1), (x1 + 1, y0 - 1), (x1 + 1, y0 + fold)], fill=(0, 0, 0, 0))
    # şeffaflaştırılan köşe için alfa düzeltmesi
    a = layer.split()[3]
    ImageDraw.Draw(a).polygon([(x1 - fold, y0 - 2), (x1 + 2, y0 - 2), (x1 + 2, y0 + fold)], fill=0)
    layer.putalpha(a)
    d = ImageDraw.Draw(layer)
    d.polygon([(x1 - fold, y0), (x1 - fold, y0 + fold), (x1, y0 + fold)], fill=(199, 210, 254, 255))
    # QR deseni
    n = 11
    pad = w * 0.13
    qs = w - 2 * pad
    m = qs / n
    qx, qy = x0 + pad, y0 + h - pad - qs
    ink = (30, 27, 75, 255)
    def finder(cx, cy):
        d.rounded_rectangle([qx + cx * m, qy + cy * m, qx + (cx + 3) * m, qy + (cy + 3) * m], radius=m * 0.5, fill=ink)
        d.rounded_rectangle([qx + (cx + 0.6) * m, qy + (cy + 0.6) * m, qx + (cx + 2.4) * m, qy + (cy + 2.4) * m], radius=m * 0.3, fill=(255, 255, 255, 255))
        d.rounded_rectangle([qx + (cx + 1.05) * m, qy + (cy + 1.05) * m, qx + (cx + 1.95) * m, qy + (cy + 1.95) * m], radius=m * 0.2, fill=ink)
    finder(0, 0); finder(n - 3, 0); finder(0, n - 3)
    rnd = random.Random(42)
    for yy in range(n):
        for xx in range(n):
            if (xx < 4 and yy < 4) or (xx > n - 5 and yy < 4) or (xx < 4 and yy > n - 5):
                continue
            if rnd.random() < 0.5:
                d.rounded_rectangle([qx + xx * m + m * 0.08, qy + yy * m + m * 0.08, qx + (xx + 1) * m - m * 0.08, qy + (yy + 1) * m - m * 0.08], radius=m * 0.25, fill=ink)
    # üstte "veri çizgileri"
    for i, frac in enumerate([0.55, 0.38]):
        ly = y0 + h * 0.11 + i * m * 1.25
        d.rounded_rectangle([x0 + pad, ly, x0 + pad + (w - 2 * pad - fold * 0.4) * frac, ly + m * 0.6], radius=m * 0.3, fill=(99, 102, 241, 255))
    return layer

out = sys.argv[1]
bg = gradient(S, STOPS).convert("RGBA")
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=S * 0.22, fill=255)
full = Image.alpha_composite(bg, motif(S, 1.0))
icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
icon.paste(full, (0, 0), mask)
icon.save(f"{out}/icon.png")
# adaptif ön plan: güvenli alan için küçültülmüş motif + gradyan arka plan rengi pubspec'te
fg = motif(S, 0.66)
fg.save(f"{out}/icon_fg.png")
# önizleme
icon.resize((256, 256), Image.LANCZOS).save("/home/claude/tools/icon_preview.png")
