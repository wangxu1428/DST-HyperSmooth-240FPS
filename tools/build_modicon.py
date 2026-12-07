"""
Generates DST HyperSmooth PRO v3.0.0 Studio Edition Workshop Cover (512x512 PNG)
and native Klei KTEX DXT5 (256x256, 9 mipmaps, flags=0xfffd2220) modicon.tex + modicon.xml.

Visual Direction: Obsidian & Warm Brass/Gold Lighting Atelier
"""

import math
import struct
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT_MOD = Path(r"C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\workshop_mod\dst_smooth_highfps")
OUT_PREVIEW = Path(r"C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\workshop_preview.png")


def rgb_to_565(r: int, g: int, b: int) -> int:
    return ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)


def c565_to_rgb(c: int):
    r = ((c >> 11) & 31) * 255 // 31
    g = ((c >> 5) & 63) * 255 // 63
    b = (c & 31) * 255 // 31
    return r, g, b


def encode_dxt5_mip(img: Image.Image) -> bytes:
    """Encode an RGBA PIL image (V-flipped for OpenGL KTEX) into DXT5 blocks."""
    # KTEX stores OpenGL bottom-to-top rows!
    im = img.convert("RGBA").transpose(Image.FLIP_TOP_BOTTOM)
    w, h = im.size
    px = im.load()
    bw = max(1, (w + 3) // 4)
    bh = max(1, (h + 3) // 4)
    out = bytearray(bw * bh * 16)
    pos = 0

    for by in range(bh):
        for bx in range(bw):
            block = []
            alphas = []
            for dy in range(4):
                y = min(h - 1, by * 4 + dy)
                for dx in range(4):
                    x = min(w - 1, bx * 4 + dx)
                    r, g, b, a = px[x, y]
                    block.append((r, g, b))
                    alphas.append(a)

            # Alpha block (8 bytes): min/max endpoints
            a_max = max(alphas)
            a_min = min(alphas)
            out[pos] = a_max
            out[pos + 1] = a_min
            if a_max == a_min:
                a_bits = 0
            else:
                a_lut = [
                    a_max, a_min,
                    (6 * a_max + 1 * a_min) // 7,
                    (5 * a_max + 2 * a_min) // 7,
                    (4 * a_max + 3 * a_min) // 7,
                    (3 * a_max + 4 * a_min) // 7,
                    (2 * a_max + 5 * a_min) // 7,
                    (1 * a_max + 6 * a_min) // 7,
                ]
                a_bits = 0
                for idx, av in enumerate(alphas):
                    best_i = min(range(8), key=lambda i: abs(av - a_lut[i]))
                    a_bits |= (best_i << (idx * 3))
            out[pos + 2:pos + 8] = a_bits.to_bytes(6, "little")

            # Color block (8 bytes): bounding-box endpoints in RGB565
            min_r = min(c[0] for c in block)
            min_g = min(c[1] for c in block)
            min_b = min(c[2] for c in block)
            max_r = max(c[0] for c in block)
            max_g = max(c[1] for c in block)
            max_b = max(c[2] for c in block)

            c0 = rgb_to_565(max_r, max_g, max_b)
            c1 = rgb_to_565(min_r, min_g, min_b)
            if c0 < c1:
                c0, c1 = c1, c0

            r0, g0, b0 = c565_to_rgb(c0)
            r1, g1, b1 = c565_to_rgb(c1)
            if c0 == c1:
                c_bits = 0
            else:
                pal = [
                    (r0, g0, b0),
                    (r1, g1, b1),
                    ((2 * r0 + r1) // 3, (2 * g0 + g1) // 3, (2 * b0 + b1) // 3),
                    ((r0 + 2 * r1) // 3, (g0 + 2 * g1) // 3, (b0 + 2 * b1) // 3),
                ]
                c_bits = 0
                for idx, (r, g, b) in enumerate(block):
                    best_i = min(range(4), key=lambda i: (r - pal[i][0]) ** 2 + (g - pal[i][1]) ** 2 + (b - pal[i][2]) ** 2)
                    c_bits |= (best_i << (idx * 2))

            struct.pack_into("<HHI", out, pos + 8, c0, c1, c_bits)
            pos += 16

    return bytes(out)


def load_font(size: int):
    for p in [
        r"C:\Windows\Fonts\segoeuib.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\impact.ttf",
    ]:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def lerp_rgb(c0, c1, t: float):
    t = max(0.0, min(1.0, t))
    return (
        int(c0[0] + (c1[0] - c0[0]) * t),
        int(c0[1] + (c1[1] - c0[1]) * t),
        int(c0[2] + (c1[2] - c0[2]) * t),
    )


def draw_centered_text(draw: ImageDraw.ImageDraw, cx: float, cy: float, text: str, font, fill, shadow_offset=None, shadow_fill=(0, 0, 0, 200)):
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    x = cx - tw / 2.0 - bbox[0]
    y = cy - th / 2.0 - bbox[1]
    if shadow_offset is not None:
        draw.text((x + shadow_offset[0], y + shadow_offset[1]), text, font=font, fill=shadow_fill)
    draw.text((x, y), text, font=font, fill=fill)


def render_icon(size: int = 512) -> Image.Image:
    # 1. Deep obsidian-charcoal radial base (#0B0D12 -> warm ember core #261B12)
    img = Image.new("RGBA", (size, size), (11, 13, 18, 255))
    draw = ImageDraw.Draw(img)
    cx, cy = size // 2, int(size * 0.48)
    max_r = int(size * 0.72)

    for r in range(max_r, 0, -2):
        t = r / max_r
        # Smooth power curve so ember core glows warmly behind the centerpiece
        glow_k = (1.0 - t) ** 1.65
        cr = int(11 + glow_k * (38 - 11))
        cg = int(13 + glow_k * (27 - 13))
        cb = int(18 + glow_k * (18 - 18))
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(cr, cg, cb, 255))

    # 2. Diagonal volumetric warm-gold light rays (#F5C16C) radiating behind the centerpiece
    rays = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rdraw = ImageDraw.Draw(rays)
    origin_x, origin_y = int(size * 0.14), int(size * 0.08)
    ray_specs = [
        (-0.08, 0.20, 48),
        (0.14, 0.42, 68),
        (0.38, 0.64, 52),
        (0.62, 0.88, 36),
    ]
    ray_len = size * 1.38
    for a0, a1, alpha in ray_specs:
        # Angles pointing diagonally down-right across the center
        ang0 = math.radians(26 + a0 * 44)
        ang1 = math.radians(26 + a1 * 44)
        poly = [
            (origin_x, origin_y),
            (origin_x + math.cos(ang0) * ray_len, origin_y + math.sin(ang0) * ray_len),
            (origin_x + math.cos(ang1) * ray_len, origin_y + math.sin(ang1) * ray_len),
        ]
        rdraw.polygon(poly, fill=(245, 193, 108, alpha))

    # Central warm-gold studio spotlight bloom behind "240"
    r_spot = int(size * 0.30)
    rdraw.ellipse((cx - r_spot, cy - r_spot, cx + r_spot, cy + r_spot), fill=(245, 193, 108, 52))
    rays = rays.filter(ImageFilter.GaussianBlur(radius=size * 0.038))
    img = Image.alpha_composite(img, rays)

    # Subtle radial vignette near corners to keep obsidian atelier depth
    vig = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    vdraw = ImageDraw.Draw(vig)
    for i in range(18):
        inset = int(size * (0.015 * i))
        a = max(0, int(110 - i * 6))
        vdraw.rounded_rectangle((inset, inset, size - inset, size - inset), radius=size // 12, outline=(4, 5, 8, a), width=4)
    img = Image.alpha_composite(img, vig.filter(ImageFilter.GaussianBlur(radius=size * 0.015)))

    # 3. Luminous dual-tone tachometer arc: warm-gold (#FFB84D) -> radiant champagne (#FFE49E) -> emerald-gold (#66F2B8)
    arc_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    adraw = ImageDraw.Draw(arc_layer)
    pad = int(size * 0.125)
    arc_box = (pad, pad - int(size * 0.015), size - pad, size - pad - int(size * 0.015))
    arc_w = max(8, int(size * 0.036))

    # Recessed obsidian track groove beneath the glowing arc
    track = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    tdraw = ImageDraw.Draw(track)
    tdraw.arc(arc_box, start=142, end=398, fill=(8, 9, 12, 210), width=arc_w + 8)
    tdraw.arc(arc_box, start=142, end=398, fill=(92, 70, 38, 120), width=arc_w + 2)
    img = Image.alpha_composite(img, track)

    c_amber = (255, 184, 77)
    c_champagne = (255, 228, 158)
    c_emerald_gold = (102, 242, 184)

    deg_start, deg_end = 145, 395
    span = deg_end - deg_start
    step = 2
    for d in range(deg_start, deg_end, step):
        t = (d - deg_start) / span
        if t < 0.62:
            col = lerp_rgb(c_amber, c_champagne, t / 0.62)
        else:
            col = lerp_rgb(c_champagne, c_emerald_gold, (t - 0.62) / 0.38)
        adraw.arc(arc_box, start=d, end=min(deg_end, d + step + 2), fill=(col[0], col[1], col[2], 245), width=arc_w)

    # Gaussian bloom behind tachometer arc + crisp arc on top
    arc_bloom_wide = arc_layer.filter(ImageFilter.GaussianBlur(radius=size * 0.032))
    arc_bloom_tight = arc_layer.filter(ImageFilter.GaussianBlur(radius=size * 0.012))
    img = Image.alpha_composite(img, arc_bloom_wide)
    img = Image.alpha_composite(img, arc_bloom_tight)
    img = Image.alpha_composite(img, arc_layer)

    # Crisp radial tick marks inside the tachometer arc
    draw = ImageDraw.Draw(img)
    arc_cy = (arc_box[1] + arc_box[3]) / 2.0
    arc_r = (arc_box[2] - arc_box[0]) / 2.0
    r_tick_outer = arc_r - arc_w * 0.72
    r_tick_inner_maj = r_tick_outer - size * 0.036
    r_tick_inner_min = r_tick_outer - size * 0.020
    for idx, deg in enumerate(range(150, 396, 10)):
        rad = math.radians(deg)
        t = (deg - deg_start) / span
        is_major = (idx % 3 == 0)
        r_in = r_tick_inner_maj if is_major else r_tick_inner_min
        x0, y0 = cx + math.cos(rad) * r_in, arc_cy + math.sin(rad) * r_in
        x1, y1 = cx + math.cos(rad) * r_tick_outer, arc_cy + math.sin(rad) * r_tick_outer
        if t < 0.62:
            tc = lerp_rgb((240, 178, 86), (255, 232, 172), t / 0.62)
        else:
            tc = lerp_rgb((255, 232, 172), (116, 245, 192), (t - 0.62) / 0.38)
        draw.line((x0, y0, x1, y1), fill=(tc[0], tc[1], tc[2], 235 if is_major else 155), width=max(2, size // 140) if is_major else max(1, size // 240))

    # 4. Brushed warm-brass double beveled frame (#E4B865 outer + #7A5C2E inner) + corner brass studs
    b1 = int(size * 0.035)
    b2 = int(size * 0.058)
    w_outer = max(4, size // 60)
    w_inner = max(2, size // 128)
    # Shadow offset under outer frame
    draw.rounded_rectangle((b1 + 2, b1 + 3, size - b1 + 2, size - b1 + 3), radius=size // 14, outline=(5, 6, 8, 210), width=w_outer)
    # Main brushed warm-brass outer bezel
    draw.rounded_rectangle((b1, b1, size - b1, size - b1), radius=size // 14, outline=(228, 184, 101, 255), width=w_outer)
    # Thin bright champagne top specular edge inside outer bezel
    draw.rounded_rectangle((b1 + 2, b1 + 2, size - b1 - 2, size - b1 - 2), radius=size // 15, outline=(255, 234, 178, 130), width=max(1, size // 256))
    # Deep antique brass inner bezel
    draw.rounded_rectangle((b2, b2, size - b2, size - b2), radius=size // 18, outline=(122, 92, 46, 230), width=w_inner)

    # Four subtle corner brass studs
    stud_off = int(size * 0.088)
    stud_r = max(4, int(size * 0.013))
    for sx, sy in [
        (stud_off, stud_off),
        (size - stud_off, stud_off),
        (stud_off, size - stud_off),
        (size - stud_off, size - stud_off),
    ]:
        draw.ellipse((sx - stud_r - 1, sy - stud_r - 1, sx + stud_r + 1, sy + stud_r + 1), fill=(26, 20, 14, 240))
        draw.ellipse((sx - stud_r, sy - stud_r, sx + stud_r, sy + stud_r), fill=(228, 184, 101, 255), outline=(122, 92, 46, 255), width=1)
        hr = max(1, stud_r // 3)
        draw.ellipse((sx - stud_r // 2, sy - stud_r // 2, sx - stud_r // 2 + hr * 2, sy - stud_r // 2 + hr * 2), fill=(255, 245, 210, 230))

    # 5. Top "PRO" obsidian-on-gold crown pill + flanking prism diamond glints
    f_pro = load_font(int(size * 0.048))
    f_big = load_font(int(size * 0.275))
    f_sub = load_font(int(size * 0.064))
    f_tag = load_font(int(size * 0.052))

    pro_w, pro_h = int(size * 0.195), int(size * 0.066)
    pro_cy = int(size * 0.215)
    pro_x0, pro_y0 = cx - pro_w // 2, pro_cy - pro_h // 2
    draw.rounded_rectangle((pro_x0 + 2, pro_y0 + 3, pro_x0 + pro_w + 2, pro_y0 + pro_h + 3), radius=pro_h // 2, fill=(0, 0, 0, 175))
    draw.rounded_rectangle((pro_x0, pro_y0, pro_x0 + pro_w, pro_y0 + pro_h), radius=pro_h // 2, fill=(242, 195, 98, 255), outline=(255, 240, 194, 255), width=max(2, size // 220))
    draw_centered_text(draw, cx, pro_cy, "PRO", f_pro, fill=(13, 15, 20, 255))

    # Flanking golden prism diamonds beside the PRO pill
    for sign in (-1, 1):
        dx = cx + sign * (pro_w // 2 + int(size * 0.030))
        dr = max(4, int(size * 0.011))
        draw.polygon([(dx, pro_cy - dr), (dx + dr, pro_cy), (dx, pro_cy + dr), (dx - dr, pro_cy)], fill=(255, 224, 148, 235))

    # 6. Centerpiece bold "240" in warm ivory-white (#FFF9ED) with warm rim glow + crisp drop shadow
    num_cy = int(size * 0.425)
    rim_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rim_draw = ImageDraw.Draw(rim_layer)
    draw_centered_text(rim_draw, cx, num_cy, "240", f_big, fill=(245, 193, 108, 175))
    img = Image.alpha_composite(img, rim_layer.filter(ImageFilter.GaussianBlur(radius=size * 0.020)))
    draw = ImageDraw.Draw(img)
    draw_centered_text(draw, cx, num_cy, "240", f_big, fill=(255, 249, 237, 255), shadow_offset=(4, 6), shadow_fill=(5, 6, 9, 220))

    # 7. Subtitle "FPS · LIGHTING" in luminous warm gold (#FFD37D)
    sub_cy = int(size * 0.615)
    draw_centered_text(draw, cx, sub_cy, "FPS · LIGHTING", f_sub, fill=(255, 211, 125, 255), shadow_offset=(2, 3), shadow_fill=(6, 7, 10, 215))

    # 8. Bottom machined obsidian-and-brass capsule pill: "HYPERSMOOTH PRO"
    pill_w, pill_h = int(size * 0.72), int(size * 0.112)
    px0, py0 = cx - pill_w // 2, int(size * 0.735)
    draw.rounded_rectangle((px0 + 2, py0 + 4, px0 + pill_w + 2, py0 + pill_h + 4), radius=pill_h // 2, fill=(0, 0, 0, 195))
    draw.rounded_rectangle(
        (px0, py0, px0 + pill_w, py0 + pill_h),
        radius=pill_h // 2,
        fill=(18, 20, 27, 245),
        outline=(228, 184, 101, 250),
        width=max(2, size // 110),
    )
    # Inner subtle antique brass hairline
    draw.rounded_rectangle(
        (px0 + 4, py0 + 4, px0 + pill_w - 4, py0 + pill_h - 4),
        radius=max(4, pill_h // 2 - 4),
        outline=(122, 92, 46, 150),
        width=1,
    )
    draw_centered_text(
        draw,
        cx,
        py0 + pill_h / 2.0,
        "HYPERSMOOTH PRO",
        f_tag,
        fill=(255, 232, 168, 255),
        shadow_offset=(1, 2),
        shadow_fill=(0, 0, 0, 190),
    )

    return img


def write_ktex_dxt5(img_256: Image.Image, out_tex: Path):
    # Exact flags from Klei modicon.tex: platform=0, fmt=2 (DXT5), type=1 (2D), mips=9 -> 0xfffd2220
    mips_data = []
    mip_headers = []
    cur = img_256.resize((256, 256), Image.Resampling.LANCZOS)
    for level in range(9):
        w = max(1, 256 >> level)
        h = max(1, 256 >> level)
        mimg = cur if level == 0 else cur.resize((w, h), Image.Resampling.LANCZOS)
        dxt = encode_dxt5_mip(mimg)
        pitch = max(1, (w + 3) // 4) * 16
        mip_headers.append(struct.pack("<HHHI", w, h, pitch, len(dxt)))
        mips_data.append(dxt)

    header = b"KTEX" + struct.pack("<I", 0xFFFD2220)
    with open(out_tex, "wb") as f:
        f.write(header)
        for mh in mip_headers:
            f.write(mh)
        for md in mips_data:
            f.write(md)


def main():
    img512 = render_icon(512)
    img512.save(OUT_PREVIEW)
    print(f"[OK] Saved 512x512 Pro Workshop cover -> {OUT_PREVIEW}")

    img256 = img512.resize((256, 256), Image.Resampling.LANCZOS)
    tex_path = OUT_MOD / "modicon.tex"
    xml_path = OUT_MOD / "modicon.xml"
    write_ktex_dxt5(img256, tex_path)
    xml_path.write_text(
        '<Atlas><Texture filename="modicon.tex" />'
        '<Elements><Element name="modicon.tex" u1="0.001953125" u2="0.998046875" v1="0.001953125" v2="0.998046875" /></Elements></Atlas>\n',
        encoding="utf-8",
    )
    print(f"[OK] Saved native Klei KTEX DXT5 -> {tex_path} ({tex_path.stat().st_size} bytes)")
    print(f"[OK] Saved Atlas XML -> {xml_path}")


if __name__ == "__main__":
    main()
