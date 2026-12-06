"""
Generates DST HyperShade / HyperSmooth Obsidian & Brass Atelier UI Sprite Atlas:
  - workshop_mod/dst_smooth_highfps/images/hs_ui_atlas.tex (256x256 KTEX DXT5, 9 mips, flags=0xfffd2220)
  - workshop_mod/dst_smooth_highfps/images/hs_ui_atlas.xml (exact half-texel inset OpenGL UVs)
All sprites use 4x supersampled anti-aliasing with pure-white RGB (or neutral monochrome bevel shading)
so Lua SetTint(r, g, b, a) renders razor-sharp rounded panels, pills, switches, sliders & vector icons
with zero DXT5 chroma artifacts and zero UV bleed (4px gutters).
"""

import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

from build_modicon import write_ktex_dxt5

REPO = Path(r"C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker")
OUT_IMG_DIR = REPO / "workshop_mod" / "dst_smooth_highfps" / "images"
SCRATCH_DIR = Path(r"C:\Users\Administrator\.gemini\antigravity\brain\e192d3c8-30ec-4589-bf49-10a6110bb429\scratch")

ATLAS_SIZE = 256
SS = 4  # 4x supersampling for silky anti-aliased edges


def ss_canvas(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w * SS, h * SS), (255, 255, 255, 0))


def finish_ss(im: Image.Image, w: int, h: int) -> Image.Image:
    return im.resize((w, h), Image.Resampling.LANCZOS)


def make_r12_fill(size: int = 36, radius: int = 12) -> Image.Image:
    """36x36 rounded square (12px corners, 12px stretchable center) for 9-slice panel fills."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, size * SS - 1, size * SS - 1), radius=radius * SS, fill=(255, 255, 255, 255))
    return finish_ss(im, size, size)


def make_r12_rim(size: int = 36, radius: int = 12, stroke: float = 1.25) -> Image.Image:
    """36x36 crisp 1px rounded border for 9-slice outer rims."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    w_px = max(1, int(round(stroke * SS)))
    d.rounded_rectangle(
        (0, 0, size * SS - 1, size * SS - 1),
        radius=radius * SS,
        outline=(255, 255, 255, 255),
        width=w_px,
    )
    return finish_ss(im, size, size)


def make_r8_pill(w: int = 30, h: int = 24, radius: int = 8) -> Image.Image:
    """Horizontal 3-slice rounded pill fill (left 10px, center 10px, right 10px)."""
    im = ss_canvas(w, h)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w * SS - 1, h * SS - 1), radius=radius * SS, fill=(255, 255, 255, 255))
    return finish_ss(im, w, h)


def make_r8_pill_rim(w: int = 30, h: int = 24, radius: int = 8, stroke: float = 1.2) -> Image.Image:
    """Horizontal 3-slice rounded pill 1px rim."""
    im = ss_canvas(w, h)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle(
        (0, 0, w * SS - 1, h * SS - 1),
        radius=radius * SS,
        outline=(255, 255, 255, 255),
        width=max(1, int(round(stroke * SS))),
    )
    return finish_ss(im, w, h)


def make_shadow_9(size: int = 48) -> Image.Image:
    """48x48 feathered dark drop shadow for 9-slice soft elevation halo (pure white RGB, soft alpha)."""
    im = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)
    # Inner solid core inset by 14px, blurred smoothly to 0 at edges
    d.rounded_rectangle((12, 12, size - 13, size - 13), radius=10, fill=(255, 255, 255, 235))
    im = im.filter(ImageFilter.GaussianBlur(radius=5.2))
    # Ensure exact 0 alpha on 1px outer perimeter to guarantee zero clamp seam
    px = im.load()
    for i in range(size):
        px[i, 0] = (255, 255, 255, 0)
        px[i, size - 1] = (255, 255, 255, 0)
        px[0, i] = (255, 255, 255, 0)
        px[size - 1, i] = (255, 255, 255, 0)
    return im


def make_pill_track(w: int = 76, h: int = 36) -> Image.Image:
    """High-DPI full capsule track (2x retina for 38x18 toggle switch)."""
    im = ss_canvas(w, h)
    d = ImageDraw.Draw(im)
    pad = 1 * SS
    d.rounded_rectangle((pad, pad, w * SS - 1 - pad, h * SS - 1 - pad), radius=(h * SS) // 2 - pad, fill=(255, 255, 255, 255))
    # Subtle inner recessed edge shading (very gentle monochrome so tinting stays clean)
    d.rounded_rectangle(
        (pad, pad, w * SS - 1 - pad, h * SS - 1 - pad),
        radius=(h * SS) // 2 - pad,
        outline=(215, 220, 228, 255),
        width=int(1.2 * SS),
    )
    return finish_ss(im, w, h)


def make_pill_knob(size: int = 36) -> Image.Image:
    """High-DPI circular toggle thumb with soft shadow halo + crisp specular top."""
    im = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    cx = cy = (size * SS) / 2.0
    r_outer = (size * SS) * 0.40
    # Soft drop shadow behind circle
    sh = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh)
    sd.ellipse((cx - r_outer, cy - r_outer + 2 * SS, cx + r_outer, cy + r_outer + 2 * SS), fill=(0, 0, 0, 115))
    sh = sh.filter(ImageFilter.GaussianBlur(radius=2.2 * SS))
    im = Image.alpha_composite(im, sh)

    # Crisp pure-white top-lit circular thumb
    body = Image.new("RGBA", (size * SS, size * SS), (255, 255, 255, 0))
    bpx = body.load()
    for y in range(size * SS):
        dy = (y + 0.5 - cy) / r_outer
        if abs(dy) > 1.05:
            continue
        for x in range(size * SS):
            dx = (x + 0.5 - cx) / r_outer
            dist = math.hypot(dx, dy)
            if dist <= 1.0:
                # Subtle top highlight (255) to bottom warm-neutral (228)
                lum = int(255 - max(0.0, (dy + 0.5) * 0.5) * 26)
                bpx[x, y] = (lum, lum, lum, 255)
            elif dist < 1.04:
                aa = max(0.0, min(1.0, (1.04 - dist) / 0.04))
                bpx[x, y] = (240, 240, 240, int(aa * 255))
    im = Image.alpha_composite(im, body)
    return finish_ss(im, size, size)


def make_slider_knob(size: int = 40) -> Image.Image:
    """Machined circular slider knob: soft halo + bright rim + satin core."""
    im = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    cx = cy = (size * SS) / 2.0
    r_ring = (size * SS) * 0.36
    # Soft outer shadow
    sh = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh)
    sd.ellipse((cx - r_ring * 1.08, cy - r_ring * 1.08 + 1.5 * SS, cx + r_ring * 1.08, cy + r_ring * 1.08 + 1.5 * SS), fill=(0, 0, 0, 125))
    sh = sh.filter(ImageFilter.GaussianBlur(radius=2.2 * SS))
    im = Image.alpha_composite(im, sh)

    # Outer machined ring (255 white, tintable) + slightly warmer/bright center dot
    knob = Image.new("RGBA", (size * SS, size * SS), (255, 255, 255, 0))
    kd = ImageDraw.Draw(knob)
    kd.ellipse((cx - r_ring, cy - r_ring, cx + r_ring, cy + r_ring), fill=(255, 255, 255, 255))
    r_mid = r_ring * 0.68
    kd.ellipse((cx - r_mid, cy - r_mid, cx + r_mid, cy + r_mid), fill=(224, 228, 236, 255))
    r_core = r_ring * 0.38
    kd.ellipse((cx - r_core, cy - r_core, cx + r_core, cy + r_core), fill=(255, 255, 255, 255))
    im = Image.alpha_composite(im, knob)
    return finish_ss(im, size, size)


def make_slider_rail(w: int = 36, h: int = 12) -> Image.Image:
    """3-slice rounded capsule rail for slider track & fill."""
    im = ss_canvas(w, h)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w * SS - 1, h * SS - 1), radius=(h * SS) // 2, fill=(255, 255, 255, 255))
    return finish_ss(im, w, h)


def make_divider_fade(w: int = 128, h: int = 4) -> Image.Image:
    """Horizontal tapered hairline (full opacity in center, silky cosine fade to 0 at edges)."""
    im = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    px = im.load()
    for x in range(w):
        t = (x + 0.5) / w  # 0..1
        # Smooth bell envelope: flat bright in middle 50%, cosine taper on outer 25% each side
        if t < 0.25:
            a = 0.5 - 0.5 * math.cos(math.pi * (t / 0.25))
        elif t > 0.75:
            a = 0.5 - 0.5 * math.cos(math.pi * ((1.0 - t) / 0.25))
        else:
            a = 1.0
        for y in range(h):
            # Vertical soft center (rows 1..2 full, 0/3 soft)
            va = 1.0 if y in (1, 2) else 0.35
            px[x, y] = (255, 255, 255, int(255 * a * va))
    return im


def make_grad_v(w: int = 16, h: int = 48) -> Image.Image:
    """Vertical smooth top-to-bottom sheen gradient (opaque top -> 0 bottom)."""
    im = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    px = im.load()
    for y in range(h):
        t = y / max(1, h - 1)
        a = int(255 * ((1.0 - t) ** 1.6))
        for x in range(w):
            px[x, y] = (255, 255, 255, a)
    return im


def make_circle_dot(size: int = 24) -> Image.Image:
    """Crisp circular status dot."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    pad = 3 * SS
    d.ellipse((pad, pad, size * SS - 1 - pad, size * SS - 1 - pad), fill=(255, 255, 255, 255))
    return finish_ss(im, size, size)


def make_ico_close(size: int = 28) -> Image.Image:
    """Sleek diagonal close X icon with rounded stroke caps."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    p0, p1 = int(6.5 * SS), int((size - 6.5) * SS)
    w = int(2.4 * SS)
    d.line((p0, p0, p1, p1), fill=(255, 255, 255, 255), width=w)
    d.line((p1, p0, p0, p1), fill=(255, 255, 255, 255), width=w)
    r = w // 2
    for cx, cy in [(p0, p0), (p1, p1), (p1, p0), (p0, p1)]:
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 255))
    return finish_ss(im, size, size)


def make_ico_spark(size: int = 28) -> Image.Image:
    """Atelier 4-point star emblem with inner diamond glow."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    c = (size * SS) / 2.0
    r_out = (size * SS) * 0.42
    r_in = (size * SS) * 0.14
    pts = []
    for i in range(8):
        ang = i * math.pi / 4.0
        r = r_out if (i % 2 == 0) else r_in
        pts.append((c + math.cos(ang) * r, c + math.sin(ang) * r))
    d.polygon(pts, fill=(255, 255, 255, 255))
    return finish_ss(im, size, size)


def make_ico_chevron(size: int = 24, down: bool = True) -> Image.Image:
    """Crisp minimal vector chevron (down or right) for collapsible section headers."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    s = size * SS
    w = int(2.2 * SS)
    if down:
        pts = [(s * 0.24, s * 0.36), (s * 0.50, s * 0.64), (s * 0.76, s * 0.36)]
    else:
        pts = [(s * 0.36, s * 0.24), (s * 0.64, s * 0.50), (s * 0.36, s * 0.76)]
    d.line([pts[0], pts[1]], fill=(255, 255, 255, 255), width=w)
    d.line([pts[1], pts[2]], fill=(255, 255, 255, 255), width=w)
    r = w // 2
    for px, py in pts:
        d.ellipse((px - r, py - r, px + r, py + r), fill=(255, 255, 255, 255))
    return finish_ss(im, size, size)


def make_ico_copy(size: int = 24) -> Image.Image:
    """Clean overlapping-sheets clipboard copy icon."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    s = size * SS
    w = int(1.8 * SS)
    # Back sheet
    d.rounded_rectangle((s * 0.18, s * 0.14, s * 0.64, s * 0.68), radius=int(2.5 * SS), outline=(255, 255, 255, 200), width=w)
    # Front sheet
    d.rounded_rectangle((s * 0.36, s * 0.32, s * 0.82, s * 0.86), radius=int(2.5 * SS), fill=(255, 255, 255, 45), outline=(255, 255, 255, 255), width=w)
    return finish_ss(im, size, size)


def make_ico_reset(size: int = 24) -> Image.Image:
    """Minimal circular undo arrow icon."""
    im = ss_canvas(size, size)
    d = ImageDraw.Draw(im)
    s = size * SS
    w = int(2.0 * SS)
    pad = int(4.5 * SS)
    d.arc((pad, pad, s - pad, s - pad), start=-140, end=140, fill=(255, 255, 255, 255), width=w)
    # Arrowhead at top-left
    ax, ay = s * 0.25, s * 0.28
    d.polygon([(ax - 2.5 * SS, ay - 2 * SS), (ax + 4.5 * SS, ay - 2.5 * SS), (ax + 0.5 * SS, ay + 4 * SS)], fill=(255, 255, 255, 255))
    return finish_ss(im, size, size)


def pack_atlas():
    atlas = Image.new("RGBA", (ATLAS_SIZE, ATLAS_SIZE), (0, 0, 0, 0))
    elements = {}

    def place(name: str, im: Image.Image, x: int, y: int):
        w, h = im.size
        assert x >= 2 and y >= 2 and x + w <= ATLAS_SIZE - 2 and y + h <= ATLAS_SIZE - 2, f"{name} OOB"
        atlas.paste(im, (x, y))
        elements[name] = (x + 0.35, y + 0.35, x + w - 0.35, y + h - 0.35)

    def place_9slice(prefix: str, im: Image.Image, x: int, y: int, c: int):
        w, h = im.size
        assert w == h and w >= 3 * c
        atlas.paste(im, (x, y))
        xs = [x, x + c, x + w - c, x + w]
        ys = [y, y + c, y + h - c, y + h]
        names = [
            ["tl", "t", "tr"],
            ["l",  "c", "r"],
            ["bl", "b", "br"],
        ]
        for r in range(3):
            for col in range(3):
                # Inset outer perimeter only; keep interior shared joins at exact texel edges (0 seam!)
                il = 0.35 if col == 0 else 0.0
                ir = 0.35 if col == 2 else 0.0
                it = 0.35 if r == 0 else 0.0
                ib = 0.35 if r == 2 else 0.0
                elements[f"{prefix}_{names[r][col]}.tex"] = (xs[col] + il, ys[r] + it, xs[col + 1] - ir, ys[r + 1] - ib)
        elements[f"{prefix}_full.tex"] = (x + 0.35, y + 0.35, x + w - 0.35, y + h - 0.35)

    def place_3slice_h(prefix: str, im: Image.Image, x: int, y: int, cap: int):
        w, h = im.size
        atlas.paste(im, (x, y))
        elements[f"{prefix}_l.tex"] = (x + 0.35, y + 0.35, x + cap, y + h - 0.35)
        elements[f"{prefix}_c.tex"] = (x + cap, y + 0.35, x + w - cap, y + h - 0.35)
        elements[f"{prefix}_r.tex"] = (x + w - cap, y + 0.35, x + w - 0.35, y + h - 0.35)
        elements[f"{prefix}_full.tex"] = (x + 0.35, y + 0.35, x + w - 0.35, y + h - 0.35)

    # Row 1 (y=4): 9-slices (r12_fill 36x36, r12_rim 36x36, shadow9 48x48, pill_track 76x36)
    place_9slice("r12", make_r12_fill(36, 12), 4, 4, 12)
    place_9slice("rim12", make_r12_rim(36, 12, 1.25), 48, 4, 12)
    place_9slice("sh9", make_shadow_9(48), 92, 4, 16)
    place("pill_track.tex", make_pill_track(76, 36), 148, 4)
    place("badge_dot.tex", make_circle_dot(24), 228, 4)

    # Row 2 (y=60): 3-slice pills + knobs + slider rail
    place_3slice_h("pill", make_r8_pill(30, 24, 8), 4, 60, 10)
    place_3slice_h("pill_rim", make_r8_pill_rim(30, 24, 8, 1.2), 42, 60, 10)
    place_3slice_h("pill_sm", make_r8_pill(24, 18, 6), 80, 60, 7)
    place_3slice_h("rail", make_slider_rail(36, 12), 112, 60, 6)
    place("pill_knob.tex", make_pill_knob(36), 156, 54)
    place("slider_knob.tex", make_slider_knob(40), 200, 52)

    # Row 3 (y=104): Divider fade + vertical sheen + crisp vector icons
    place("divider_fade.tex", make_divider_fade(128, 4), 4, 108)
    place("grad_v.tex", make_grad_v(16, 48), 140, 104)
    place("ico_close.tex", make_ico_close(28), 164, 104)
    place("ico_spark.tex", make_ico_spark(28), 198, 104)
    place("ico_chev_d.tex", make_ico_chevron(24, down=True), 4, 122)
    place("ico_chev_r.tex", make_ico_chevron(24, down=False), 34, 122)
    place("ico_copy.tex", make_ico_copy(24), 64, 122)
    place("ico_reset.tex", make_ico_reset(24), 94, 122)

    return atlas, elements


def write_atlas_xml(elements: dict, out_xml: Path, tex_filename: str = "hs_ui_atlas.tex"):
    lines = [
        "<Atlas>",
        f'  <Texture filename="{tex_filename}" />',
        "  <Elements>",
    ]
    inv = 1.0 / ATLAS_SIZE
    for name in sorted(elements.keys()):
        x0, y0, x1, y1 = elements[name]
        u1 = x0 * inv
        u2 = x1 * inv
        # OpenGL V-flip: PIL y=0 -> v=1.0, PIL y=256 -> v=0.0
        v1 = 1.0 - y1 * inv
        v2 = 1.0 - y0 * inv
        lines.append(
            f'    <Element name="{name}" u1="{u1:.7f}" u2="{u2:.7f}" v1="{v1:.7f}" v2="{v2:.7f}" />'
        )
    lines.append("  </Elements>")
    lines.append("</Atlas>\n")
    out_xml.write_text("\n".join(lines), encoding="utf-8")


def main():
    OUT_IMG_DIR.mkdir(parents=True, exist_ok=True)
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)

    atlas, elements = pack_atlas()

    tex_path = OUT_IMG_DIR / "hs_ui_atlas.tex"
    xml_path = OUT_IMG_DIR / "hs_ui_atlas.xml"
    write_ktex_dxt5(atlas, tex_path)
    write_atlas_xml(elements, xml_path)

    # Save visual inspection sheet (dark obsidian checkerboard backdrop so white AA shapes shine!)
    preview = Image.new("RGBA", (ATLAS_SIZE * 2, ATLAS_SIZE * 2), (18, 22, 30, 255))
    preview.alpha_composite(atlas.resize((ATLAS_SIZE * 2, ATLAS_SIZE * 2), Image.Resampling.NEAREST))
    preview.save(SCRATCH_DIR / "hs_ui_atlas_sheet.png")

    print(f"[OK] Built UI Atlas TEX: {tex_path} ({tex_path.stat().st_size} bytes)")
    print(f"[OK] Built UI Atlas XML: {xml_path} ({len(elements)} sprites)")
    print(f"[OK] Saved inspection sheet: {SCRATCH_DIR / 'hs_ui_atlas_sheet.png'}")


if __name__ == "__main__":
    main()
