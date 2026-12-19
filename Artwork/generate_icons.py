import argparse
import io
import math
import os
import re
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ICO_PATH = os.path.join(HERE, "Windows", "AppIcon.ico")
PNG_PATH = os.path.join(HERE, "AppIcon.png")
UWP44_PATH = os.path.join(HERE, "Windows", "Uwp_44.png")
UWP150_PATH = os.path.join(HERE, "Windows", "Uwp_150.png")
HELP_LOGO_PATH = os.path.join(ROOT, "Help", "images", "logo.png")
HELP_ICONS_DIR = os.path.join(ROOT, "Help", "icons")

ICON_SIZES = (16, 20, 24, 32, 40, 48, 64, 256)

PLATE = (14, 42, 74, 255)
BORDER = (52, 152, 219, 255)
GRID = (30, 95, 138, 255)
CYAN = (0, 229, 255, 255)
CYAN_SOFT = (0, 229, 255, 110)
TEAL = (60, 180, 220, 255)
PLUME_OUTER = (60, 180, 220, 62)
PLUME_INNER = (0, 229, 255, 95)
GOLD = (255, 213, 79, 230)
CATHODE_FILL = (46, 70, 98, 255)
BLADE_FILL = (148, 163, 184, 245)
BLADE_EDGE = (224, 247, 255, 255)
GLASS_FILL = (186, 230, 253, 95)
GLASS_OUTLINE = (125, 211, 252, 255)
FILM_FILL = (56, 189, 248, 180)

NAVY = (25, 55, 95, 255)
BLUE = (45, 100, 170, 255)
BLUE_LIGHT = (45, 100, 170, 65)
ACCENT = (60, 180, 220, 255)
ACCENT_SOFT = (60, 180, 220, 90)
RED_ACCENT = (200, 60, 60, 255)
RED_SOFT = (200, 60, 60, 70)
WHITE = (255, 255, 255, 255)

NAVY_HEX = "#19375F"
BLUE_HEX = "#2D64AA"
TEAL_HEX = "#3CB4DC"
RED_HEX = "#C83C3C"

TOOLBAR_ICON_NAMES = [
    "new_preset",
    "open_project",
    "save_project",
    "save_as",
    "run_calc",
    "reactive_sweep",
    "run_fit",
    "optimize",
    "cancel",
    "export_lammps",
    "materials_db",
    "gpu_device",
    "help_manual",
    "about",
]


def _composite(img, draw_fn):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer))
    return Image.alpha_composite(img, layer)


def draw_app_icon(size):
    supersampled = max(size * 4, 512)
    scale = supersampled / 120.0

    def u(val):
        return int(round(val * scale))

    def s(val):
        return max(1, int(round(val * scale)))

    img = Image.new("RGBA", (supersampled, supersampled), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    draw.rounded_rectangle(
        [u(5), u(5), u(115), u(115)],
        radius=u(10),
        fill=PLATE,
        outline=BORDER,
        width=s(2.4),
    )

    for g in (30, 56, 82):
        draw.line([u(7), u(g), u(113), u(g)], fill=GRID, width=s(0.6))
    for g in (30, 60, 90):
        draw.line([u(g), u(7), u(g), u(113)], fill=GRID, width=s(0.6))

    plume = Image.new("RGBA", img.size, (0, 0, 0, 0))
    pd = ImageDraw.Draw(plume)
    pd.polygon([(u(32), u(31)), (u(88), u(31)), (u(104), u(91)), (u(16), u(91))], fill=PLUME_OUTER)
    pd.polygon([(u(42), u(31)), (u(78), u(31)), (u(88), u(91)), (u(32), u(91))], fill=PLUME_INNER)
    img = Image.alpha_composite(img, plume.filter(ImageFilter.GaussianBlur(u(2.6))))
    img = Image.alpha_composite(img, plume)

    rays = Image.new("RGBA", img.size, (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    for x0, x1 in ((42, 26), (52, 46), (60, 60), (68, 74), (78, 94)):
        rd.line([(u(x0), u(33)), (u(x1), u(86))], fill=CYAN_SOFT, width=s(1.3))
    img = Image.alpha_composite(img, rays)

    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle(
        [u(22), u(14), u(98), u(27)],
        radius=u(4),
        fill=CATHODE_FILL,
        outline=BORDER,
        width=s(1.8),
    )

    racetrack = Image.new("RGBA", img.size, (0, 0, 0, 0))
    td = ImageDraw.Draw(racetrack)
    td.ellipse([u(27), u(24), u(93), u(36)], outline=CYAN, width=s(3.2))
    td.ellipse([u(37), u(27), u(83), u(33)], outline=GOLD, width=s(1.6))
    img = Image.alpha_composite(img, racetrack.filter(ImageFilter.GaussianBlur(u(2.2))))
    img = Image.alpha_composite(img, racetrack)

    blade_pts = [(u(14), u(72)), (u(58), u(72)), (u(65), u(78)), (u(14), u(78))]
    img = _composite(img, lambda d: d.polygon(blade_pts, fill=BLADE_FILL))
    draw = ImageDraw.Draw(img)
    draw.polygon(blade_pts, outline=BLADE_EDGE, width=s(1.6))
    draw.line([(u(58), u(72)), (u(65), u(78))], fill=CYAN, width=s(2.4))

    wedge_pts = [(u(18), u(91)), (u(102), u(84)), (u(102), u(91))]
    img = _composite(img, lambda d: d.polygon(wedge_pts, fill=FILM_FILL))
    draw = ImageDraw.Draw(img)
    draw.polygon(wedge_pts, outline=CYAN, width=s(1.6))

    sub_rect = [u(16), u(91), u(104), u(103)]
    img = _composite(img, lambda d: d.rounded_rectangle(sub_rect, radius=u(2), fill=GLASS_FILL))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle(sub_rect, radius=u(2), outline=GLASS_OUTLINE, width=s(2.0))

    if supersampled != size:
        img = img.resize((size, size), Image.LANCZOS)
    return img


def _svg_wrap(body_xml):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 40 40">\n'
        '  <defs>\n'
        '    <filter id="sh" x="-10%" y="-10%" width="130%" height="130%">\n'
        '      <feDropShadow dx="1" dy="1.5" stdDeviation="1.2" flood-color="#0a1a2e" flood-opacity="0.3"/>\n'
        '    </filter>\n'
        '  </defs>\n'
        f'  <rect x="2" y="2" width="36" height="36" rx="6" fill="none" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        '  <g filter="url(#sh)" stroke-linecap="round" stroke-linejoin="round">\n'
        f'{body_xml}\n'
        '  </g>\n'
        '</svg>\n'
    )


def build_help_svgs():
    svgs = {}
    svgs["new_preset"] = _svg_wrap(
        f'    <path d="M11 8 H23 L29 14 V32 H11 Z" fill="#EBF4FC" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <path d="M23 8 V14 H29" fill="none" stroke="{BLUE_HEX}" stroke-width="2"/>\n'
        f'    <circle cx="27" cy="27" r="6" fill="{TEAL_HEX}" stroke="{NAVY_HEX}" stroke-width="1.6"/>\n'
        f'    <path d="M27 24 V30 M24 27 H30" stroke="#FFFFFF" stroke-width="2"/>'
    )
    svgs["open_project"] = _svg_wrap(
        f'    <path d="M8 13 H16 L19 16 H32 V29 H8 Z" fill="#EBF4FC" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <path d="M8 29 L12 19 H34 L30 29 Z" fill="{TEAL_HEX}" fill-opacity="0.35" stroke="{BLUE_HEX}" stroke-width="2"/>\n'
        f'    <path d="M20 11 V18 M17 14 L20 11 L23 14" fill="none" stroke="{TEAL_HEX}" stroke-width="2"/>'
    )
    svgs["save_project"] = _svg_wrap(
        f'    <path d="M9 9 H27 L31 13 V31 H9 Z" fill="#EBF4FC" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <rect x="13" y="9" width="12" height="8" fill="{TEAL_HEX}" fill-opacity="0.45" stroke="{BLUE_HEX}" stroke-width="1.8"/>\n'
        f'    <rect x="13" y="21" width="14" height="10" rx="1" fill="#FFFFFF" stroke="{BLUE_HEX}" stroke-width="1.8"/>'
    )
    svgs["save_as"] = _svg_wrap(
        f'    <path d="M8 9 H24 L28 13 V30 H8 Z" fill="#EBF4FC" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <rect x="12" y="9" width="10" height="7" fill="{TEAL_HEX}" fill-opacity="0.45" stroke="{BLUE_HEX}" stroke-width="1.6"/>\n'
        f'    <path d="M22 29 L31 20 L34 23 L25 32 L21 33 Z" fill="{TEAL_HEX}" stroke="{NAVY_HEX}" stroke-width="1.6"/>'
    )
    svgs["run_calc"] = _svg_wrap(
        f'    <polygon points="13,10 31,20 13,30" fill="{TEAL_HEX}" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <line x1="9" y1="14" x2="9" y2="26" stroke="{BLUE_HEX}" stroke-width="2"/>'
    )
    svgs["reactive_sweep"] = _svg_wrap(
        f'    <path d="M9 30 H31 M9 30 V10" fill="none" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <path d="M11 27 C18 27 21 25 23 15 C24 12 27 12 30 12" fill="none" stroke="{BLUE_HEX}" stroke-width="2.2"/>\n'
        f'    <path d="M30 12 C24 12 18 14 16 24 C15 27 13 27 11 27" fill="none" stroke="{TEAL_HEX}" stroke-width="2.2"/>'
    )
    svgs["run_fit"] = _svg_wrap(
        f'    <path d="M9 30 H31 M9 30 V10" fill="none" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <path d="M11 26 Q20 11 30 17" fill="none" stroke="{TEAL_HEX}" stroke-width="2.4"/>\n'
        f'    <circle cx="13" cy="24" r="2.2" fill="{BLUE_HEX}"/>\n'
        f'    <circle cx="20" cy="15" r="2.2" fill="{BLUE_HEX}"/>\n'
        f'    <circle cx="28" cy="17" r="2.2" fill="{BLUE_HEX}"/>'
    )
    svgs["optimize"] = _svg_wrap(
        f'    <polygon points="9,29 31,15 31,29" fill="{TEAL_HEX}" fill-opacity="0.38" stroke="{BLUE_HEX}" stroke-width="2"/>\n'
        f'    <path d="M9 14 H21 L24 17 H9 Z" fill="{NAVY_HEX}" stroke="{NAVY_HEX}" stroke-width="1.5"/>\n'
        f'    <path d="M25 12 H31 M28 9 L31 12 L28 15" fill="none" stroke="{TEAL_HEX}" stroke-width="2"/>'
    )
    svgs["cancel"] = _svg_wrap(
        f'    <circle cx="20" cy="20" r="11" fill="{RED_HEX}" fill-opacity="0.2" stroke="{RED_HEX}" stroke-width="2.2"/>\n'
        f'    <path d="M15 15 L25 25 M25 15 L15 25" stroke="{RED_HEX}" stroke-width="2.6"/>'
    )
    svgs["export_lammps"] = _svg_wrap(
        f'    <circle cx="13" cy="14" r="3" fill="{BLUE_HEX}" stroke="{NAVY_HEX}" stroke-width="1.4"/>\n'
        f'    <circle cx="22" cy="12" r="3" fill="{TEAL_HEX}" stroke="{NAVY_HEX}" stroke-width="1.4"/>\n'
        f'    <circle cx="15" cy="24" r="3" fill="{TEAL_HEX}" stroke="{NAVY_HEX}" stroke-width="1.4"/>\n'
        f'    <line x1="15" y1="14" x2="19" y2="13" stroke="{NAVY_HEX}" stroke-width="1.6"/>\n'
        f'    <line x1="14" y1="17" x2="15" y2="21" stroke="{NAVY_HEX}" stroke-width="1.6"/>\n'
        f'    <path d="M22 25 H31 M28 21 L32 25 L28 29" fill="none" stroke="{BLUE_HEX}" stroke-width="2.2"/>'
    )
    svgs["materials_db"] = _svg_wrap(
        f'    <ellipse cx="20" cy="12" rx="10" ry="4" fill="{TEAL_HEX}" fill-opacity="0.4" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <path d="M10 12 V28 C10 30.2 14.5 32 20 32 C25.5 32 30 30.2 30 28 V12" fill="#EBF4FC" fill-opacity="0.6" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <path d="M10 20 C10 22.2 14.5 24 20 24 C25.5 24 30 22.2 30 20" fill="none" stroke="{BLUE_HEX}" stroke-width="1.8"/>'
    )
    svgs["gpu_device"] = _svg_wrap(
        f'    <rect x="12" y="12" width="16" height="16" rx="2" fill="#EBF4FC" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <rect x="16" y="16" width="8" height="8" fill="{TEAL_HEX}" stroke="{BLUE_HEX}" stroke-width="1.6"/>\n'
        f'    <path d="M15 8 V12 M20 8 V12 M25 8 V12 M15 28 V32 M20 28 V32 M25 28 V32 M8 15 H12 M8 20 H12 M8 25 H12 M28 15 H32 M28 20 H32 M28 25 H32" stroke="{BLUE_HEX}" stroke-width="1.8"/>'
    )
    svgs["help_manual"] = _svg_wrap(
        f'    <path d="M9 12 C14 10 18 11 20 14 C22 11 26 10 31 12 V29 C26 27 22 28 20 30 C18 28 14 27 9 29 Z" fill="#EBF4FC" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <line x1="20" y1="14" x2="20" y2="30" stroke="{BLUE_HEX}" stroke-width="1.8"/>\n'
        f'    <path d="M12 17 H17 M12 22 H17 M23 17 H28 M23 22 H28" stroke="{TEAL_HEX}" stroke-width="1.8"/>'
    )
    svgs["about"] = _svg_wrap(
        f'    <circle cx="20" cy="20" r="11" fill="{TEAL_HEX}" fill-opacity="0.22" stroke="{NAVY_HEX}" stroke-width="2"/>\n'
        f'    <circle cx="20" cy="14" r="1.8" fill="{BLUE_HEX}"/>\n'
        f'    <line x1="20" y1="19" x2="20" y2="27" stroke="{NAVY_HEX}" stroke-width="2.6"/>'
    )
    return svgs


def draw_toolbar_icon_png_bytes(name, size=32):
    ss = size * 4
    sc = ss / 40.0

    def u(v):
        return int(round(v * sc))

    def w(v):
        return max(1, int(round(v * sc)))

    img = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([u(2), u(2), u(38), u(38)], radius=u(6), fill=(255, 255, 255, 18), outline=NAVY, width=w(2.0))

    if name == "new_preset":
        d.polygon([(u(11), u(8)), (u(23), u(8)), (u(29), u(14)), (u(29), u(32)), (u(11), u(32))], fill=(235, 244, 252, 235), outline=NAVY, width=w(2.0))
        d.line([(u(23), u(8)), (u(23), u(14)), (u(29), u(14))], fill=BLUE, width=w(1.8))
        d.ellipse([u(21), u(21), u(33), u(33)], fill=ACCENT, outline=NAVY, width=w(1.6))
        d.line([(u(27), u(24)), (u(27), u(30))], fill=WHITE, width=w(2.0))
        d.line([(u(24), u(27)), (u(30), u(27))], fill=WHITE, width=w(2.0))
    elif name == "open_project":
        d.polygon([(u(8), u(13)), (u(16), u(13)), (u(19), u(16)), (u(32), u(16)), (u(32), u(29)), (u(8), u(29))], fill=(235, 244, 252, 235), outline=NAVY, width=w(2.0))
        img = _composite(img, lambda ld: ld.polygon([(u(8), u(29)), (u(12), u(19)), (u(34), u(19)), (u(30), u(29))], fill=ACCENT_SOFT, outline=BLUE, width=w(2.0)))
        d = ImageDraw.Draw(img)
        d.line([(u(20), u(10)), (u(20), u(17))], fill=ACCENT, width=w(2.0))
        d.line([(u(17), u(13)), (u(20), u(10)), (u(23), u(13))], fill=ACCENT, width=w(2.0))
    elif name == "save_project":
        d.polygon([(u(9), u(9)), (u(27), u(9)), (u(31), u(13)), (u(31), u(31)), (u(9), u(31))], fill=(235, 244, 252, 235), outline=NAVY, width=w(2.0))
        d.rectangle([u(13), u(9), u(25), u(17)], fill=ACCENT_SOFT, outline=BLUE, width=w(1.8))
        d.rectangle([u(13), u(21), u(27), u(31)], fill=WHITE, outline=BLUE, width=w(1.8))
    elif name == "save_as":
        d.polygon([(u(8), u(9)), (u(24), u(9)), (u(28), u(13)), (u(28), u(30)), (u(8), u(30))], fill=(235, 244, 252, 235), outline=NAVY, width=w(2.0))
        d.rectangle([u(12), u(9), u(22), u(16)], fill=ACCENT_SOFT, outline=BLUE, width=w(1.6))
        d.polygon([(u(22), u(29)), (u(31), u(20)), (u(34), u(23)), (u(25), u(32)), (u(21), u(33))], fill=ACCENT, outline=NAVY, width=w(1.6))
    elif name == "run_calc":
        d.polygon([(u(13), u(10)), (u(31), u(20)), (u(13), u(30))], fill=ACCENT, outline=NAVY, width=w(2.0))
        d.line([(u(9), u(14)), (u(9), u(26))], fill=BLUE, width=w(2.2))
    elif name == "reactive_sweep":
        d.line([(u(9), u(10)), (u(9), u(30)), (u(31), u(30))], fill=NAVY, width=w(2.0))
        d.line([(u(11), u(27)), (u(20), u(26)), (u(23), u(14)), (u(30), u(12))], fill=BLUE, width=w(2.4))
        d.line([(u(30), u(12)), (u(21), u(14)), (u(16), u(26)), (u(11), u(27))], fill=ACCENT, width=w(2.2))
    elif name == "run_fit":
        d.line([(u(9), u(10)), (u(9), u(30)), (u(31), u(30))], fill=NAVY, width=w(2.0))
        pts = [(u(11 + i * 1.9), u(26 - 12 * math.sin(i * 0.24))) for i in range(11)]
        d.line(pts, fill=ACCENT, width=w(2.4))
        for cx, cy in ((13, 24), (20, 15), (28, 17)):
            d.ellipse([u(cx - 2.3), u(cy - 2.3), u(cx + 2.3), u(cy + 2.3)], fill=BLUE, outline=NAVY, width=w(1.0))
    elif name == "optimize":
        img = _composite(img, lambda ld: ld.polygon([(u(9), u(29)), (u(31), u(15)), (u(31), u(29))], fill=ACCENT_SOFT, outline=BLUE, width=w(2.0)))
        d = ImageDraw.Draw(img)
        d.polygon([(u(9), u(13)), (u(21), u(13)), (u(24), u(17)), (u(9), u(17))], fill=NAVY)
        d.line([(u(25), u(12)), (u(31), u(12))], fill=ACCENT, width=w(2.2))
        d.line([(u(28), u(9)), (u(31), u(12)), (u(28), u(15))], fill=ACCENT, width=w(2.0))
    elif name == "cancel":
        img = _composite(img, lambda ld: ld.ellipse([u(9), u(9), u(31), u(31)], fill=RED_SOFT, outline=RED_ACCENT, width=w(2.2)))
        d = ImageDraw.Draw(img)
        d.line([(u(15), u(15)), (u(25), u(25))], fill=RED_ACCENT, width=w(2.8))
        d.line([(u(25), u(15)), (u(15), u(25))], fill=RED_ACCENT, width=w(2.8))
    elif name == "export_lammps":
        d.line([(u(13), u(14)), (u(22), u(12))], fill=NAVY, width=w(1.8))
        d.line([(u(13), u(14)), (u(15), u(24))], fill=NAVY, width=w(1.8))
        d.ellipse([u(10), u(11), u(16), u(17)], fill=BLUE, outline=NAVY, width=w(1.4))
        d.ellipse([u(19), u(9), u(25), u(15)], fill=ACCENT, outline=NAVY, width=w(1.4))
        d.ellipse([u(12), u(21), u(18), u(27)], fill=ACCENT, outline=NAVY, width=w(1.4))
        d.line([(u(22), u(25)), (u(32), u(25))], fill=BLUE, width=w(2.2))
        d.line([(u(28), u(21)), (u(32), u(25)), (u(28), u(29))], fill=BLUE, width=w(2.2))
    elif name == "materials_db":
        d.rectangle([u(10), u(12), u(30), u(28)], fill=(235, 244, 252, 220))
        d.arc([u(10), u(24), u(30), u(32)], start=0, end=180, fill=NAVY, width=w(2.0))
        d.line([(u(10), u(12)), (u(10), u(28))], fill=NAVY, width=w(2.0))
        d.line([(u(30), u(12)), (u(30), u(28))], fill=NAVY, width=w(2.0))
        d.arc([u(10), u(16), u(30), u(24)], start=0, end=180, fill=BLUE, width=w(1.8))
        d.ellipse([u(10), u(8), u(30), u(16)], fill=ACCENT_SOFT, outline=NAVY, width=w(2.0))
    elif name == "gpu_device":
        d.rounded_rectangle([u(12), u(12), u(28), u(28)], radius=u(2), fill=(235, 244, 252, 235), outline=NAVY, width=w(2.0))
        d.rectangle([u(16), u(16), u(24), u(24)], fill=ACCENT, outline=BLUE, width=w(1.6))
        for p in (15, 20, 25):
            d.line([(u(p), u(8)), (u(p), u(12))], fill=BLUE, width=w(1.8))
            d.line([(u(p), u(28)), (u(p), u(32))], fill=BLUE, width=w(1.8))
            d.line([(u(8), u(p)), (u(12), u(p))], fill=BLUE, width=w(1.8))
            d.line([(u(28), u(p)), (u(32), u(p))], fill=BLUE, width=w(1.8))
    elif name == "help_manual":
        d.polygon([(u(9), u(12)), (u(20), u(14)), (u(31), u(12)), (u(31), u(29)), (u(20), u(30)), (u(9), u(29))], fill=(235, 244, 252, 235), outline=NAVY, width=w(2.0))
        d.line([(u(20), u(14)), (u(20), u(30))], fill=BLUE, width=w(1.8))
        for y in (17, 22):
            d.line([(u(12), u(y)), (u(17), u(y))], fill=ACCENT, width=w(1.8))
            d.line([(u(23), u(y)), (u(28), u(y))], fill=ACCENT, width=w(1.8))
    elif name == "about":
        img = _composite(img, lambda ld: ld.ellipse([u(9), u(9), u(31), u(31)], fill=ACCENT_SOFT, outline=NAVY, width=w(2.0)))
        d = ImageDraw.Draw(img)
        d.ellipse([u(18), u(12), u(22), u(16)], fill=BLUE)
        d.line([(u(20), u(19)), (u(20), u(27))], fill=NAVY, width=w(2.8))

    out = img.resize((size, size), Image.LANCZOS)
    buf = io.BytesIO()
    out.save(buf, format="PNG")
    return buf.getvalue()


def _format_dfm_hex(raw_bytes, indent="            "):
    hx = raw_bytes.hex().upper()
    chunks = [hx[i : i + 64] for i in range(0, len(hx), 64)]
    lines = [f"{indent}{c}" for c in chunks]
    lines[-1] = lines[-1] + "}"
    return "\n".join(lines)


def build_dfm_icon_snippet():
    lines = ["  object icMain: TImageCollection", "    Images = <"]
    for idx, name in enumerate(TOOLBAR_ICON_NAMES):
        png_bytes = draw_toolbar_icon_png_bytes(name, 32)
        assert png_bytes[:8] == b"\x89PNG\r\n\x1a\n"
        lines.append("      item")
        lines.append(f"        Name = '{name}'")
        lines.append("        SourceImages = <")
        lines.append("          item")
        lines.append("            Image.Data = {")
        lines.append(_format_dfm_hex(png_bytes, "              "))
        lines.append("          end>")
        if idx == len(TOOLBAR_ICON_NAMES) - 1:
            lines.append("      end>")
        else:
            lines.append("      end")
    lines.extend(["    Left = 24", "    Top = 24", "  end"])

    def emit_vil(obj_name, dim, left):
        v = [f"  object {obj_name}: TVirtualImageList", "    Images = <"]
        for idx, name in enumerate(TOOLBAR_ICON_NAMES):
            v.append("      item")
            v.append(f"        CollectionIndex = {idx}")
            v.append(f"        CollectionName = '{name}'")
            v.append(f"        Name = '{name}'")
            if idx == len(TOOLBAR_ICON_NAMES) - 1:
                v.append("      end>")
            else:
                v.append("      end")
        v.extend([
            "    ImageCollection = icMain",
            f"    Width = {dim}",
            f"    Height = {dim}",
            f"    Left = {left}",
            "    Top = 24",
            "  end",
        ])
        return v

    lines.extend(emit_vil("vilToolbar", 24, 72))
    lines.extend(emit_vil("vilMenu", 16, 120))
    return "\n".join(lines)


def _strip_object_block(dfm_text, obj_name, class_name):
    pattern = re.compile(
        rf"^  object {re.escape(obj_name)}: {re.escape(class_name)}\r?\n.*?^  end\r?\n",
        re.MULTILINE | re.DOTALL,
    )
    return pattern.sub("", dfm_text)


def patch_dfm(dfm_path):
    with open(dfm_path, "r", encoding="utf-8") as f:
        text = f.read().replace("\r\n", "\n")

    text = _strip_object_block(text, "icMain", "TImageCollection")
    text = _strip_object_block(text, "vilToolbar", "TVirtualImageList")
    text = _strip_object_block(text, "vilMenu", "TVirtualImageList")

    snippet = build_dfm_icon_snippet()
    idx = text.rfind("\nend")
    if idx < 0:
        raise RuntimeError(f"Could not locate closing 'end' in {dfm_path}")
    patched = text[:idx] + "\n" + snippet + text[idx:]
    with open(dfm_path, "w", encoding="utf-8", newline="\r\n") as f:
        f.write(patched)


def generate_assets():
    os.makedirs(os.path.dirname(ICO_PATH), exist_ok=True)
    os.makedirs(os.path.dirname(HELP_LOGO_PATH), exist_ok=True)
    os.makedirs(HELP_ICONS_DIR, exist_ok=True)

    images = {s: draw_app_icon(s) for s in ICON_SIZES}
    biggest = max(ICON_SIZES)
    images[biggest].save(
        ICO_PATH,
        format="ICO",
        sizes=[(s, s) for s in ICON_SIZES],
        append_images=[images[s] for s in ICON_SIZES if s != biggest],
    )
    images[biggest].save(PNG_PATH, format="PNG")
    draw_app_icon(44).save(UWP44_PATH, format="PNG")
    draw_app_icon(150).save(UWP150_PATH, format="PNG")
    draw_app_icon(128).save(HELP_LOGO_PATH, format="PNG")

    svgs = build_help_svgs()
    for name in TOOLBAR_ICON_NAMES:
        out_path = os.path.join(HELP_ICONS_DIR, f"{name}.svg")
        with open(out_path, "w", encoding="utf-8", newline="\n") as f:
            f.write(svgs[name])

    print(
        f"Generated app artwork ({len(ICON_SIZES)} ICO sizes, PNG, UWP 44/150, Help logo) "
        f"and {len(TOOLBAR_ICON_NAMES)} Help SVG icons."
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--emit-dfm-snippet", action="store_true")
    parser.add_argument("--patch-dfm", type=str, default="")
    args = parser.parse_args()

    if args.emit_dfm_snippet:
        print(build_dfm_icon_snippet())
        return

    generate_assets()
    if args.patch_dfm:
        patch_dfm(args.patch_dfm)
        print(f"Patched DFM icons into {args.patch_dfm}")


if __name__ == "__main__":
    main()
