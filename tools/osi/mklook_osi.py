#!/usr/bin/env python3
"""mklook_osi.py -- FujiBarrage's look on the Challenger 1P: the field's
pixels drawn as the character ROM's glyphs, a screen cell for a few of the
field's pixels, coloured by the 630 board.

    mklook_osi.py stats
    mklook_osi.py tables OUT.inc           (src/osic1p/celltab.inc: the cells' glyphs)
    mklook_osi.py sheet OUTDIR REFDIR      (Checkpoint 1: OUTDIR/*.png)
    mklook_osi.py frame OUT.png PX TANKS MODEL [RULE [SKY [DIRT]]]

REFDIR holds refview's fields at each model's shape, REFDIR/MODEL/*.px and
*.tanks (refview -pxevery writes mid-shot ones).

A cell model is how many of the field's pixels a character cell holds:
"24:2x2" (the 24x24 screen, a 48x44 field: the ROM's quadrant blocks),
"48:1x8" (48x12, 48x80: its eighth fills), "48:2x4" (48x12, 96x40: blocks,
fills and slopes), and "24:2x4", "48:2x2" to compare. A cell's glyph is the
one nearest its pixels (fewest of the 64 dots differ), from the ROM's
blocks, fills and slopes; the field itself stays exact (the client's store):
only its picture is the nearest.

The 630's colour: a cell has one hue, its set dots bright (254) and the rest
dim (118), or the other way round with the invert bit; hue 0 is white on
black. Where sky and dirt share a cell, one of them is off its colour:
  fringe  the cell in the dirt's hue: the dirt exact and bright, the sky's
          part of the cell dim dirt (a dark rim along the ground)
  crust   the cell in the sky's hue: the sky right, the dirt's part bright
          sky (a light crust)
  mono    no 630: white dirt on black; fire is the checkerboard where it
          fills half a cell
The tanks are the ROM's tank characters, nearest the barrel's angle.

The ROM is chgsup2 (not in this repo): OSI_CHARROM names it, by default the
copy beside the FujiNet Go OSI desktop.
"""
import os
import sys

ROM = os.environ.get("OSI_CHARROM",
                     os.path.expanduser("~/Workspace/fujinet-go-osi-desktop/tools/roms/chgsup2.u41"))

# the field's pixel values as refview (view.go) writes them
PX_SKY, PX_DIRT, PX_FX, PX_TANK = 0, 1, 2, 3

# the glyphs a field cell may use: the blank, the lines and fills, the
# quadrants and halves, the triangles and slopes
FIELD_GLYPHS = [0x20] + list(range(0x80, 0xB7))
FULL, BLANK, CHECKER, STAR = 0xA1, 0x20, 0xBB, 0x2E

# the 630's levels (osiemu's output stage, as FujiNet Go OSI draws it)
DIM, BRIGHT = 118, 254
PLAIN, RED, GREEN, YELLOW, BLUE, MAGENTA, CYAN, WHITE = 0, 2, 4, 6, 8, 10, 12, 14
INV = 1

# a model: cell width and height in field pixels, the screen (24 or 48)
MODELS = {
    "24:2x2": (2, 2, 24),
    "24:2x4": (2, 4, 24),
    "48:1x8": (1, 8, 48),
    "48:2x4": (2, 4, 48),
    "48:2x2": (2, 2, 48),
}
LAYOUT = {24: dict(cols=24, rows=24, field_rows=22), 48: dict(cols=48, rows=12, field_rows=10)}

# the skies (proto SKY_*): four bands down the field, each a cell colour
# for its sky (a blank cell: the hue dim; 0 black)
SKIES = {
    "plain":    (BLUE, BLUE, BLUE, BLUE),
    "gradient": (PLAIN, BLUE, BLUE, CYAN),
    "stars":    (PLAIN, PLAIN, PLAIN, BLUE),
    "storm":    (PLAIN, WHITE, WHITE, WHITE),
    "sunset":   (BLUE, MAGENTA, RED, YELLOW),
    "cavern":   (PLAIN, PLAIN, PLAIN, RED),
    "black":    (PLAIN, PLAIN, PLAIN, PLAIN),
}
# the dirt palettes (the NES's names), four bands down the field
DIRTS = {
    "earth": (GREEN, YELLOW, YELLOW, YELLOW),
    "grass": (GREEN, GREEN, GREEN, GREEN),
    "rock":  (WHITE, WHITE, WHITE, WHITE),
    "mars":  (RED, RED, RED, RED),
    "sand":  (YELLOW, YELLOW, YELLOW, YELLOW),
    "ice":   (CYAN, CYAN, CYAN, CYAN),
    "alien": (MAGENTA, MAGENTA, MAGENTA, MAGENTA),
    "lava":  (YELLOW, YELLOW, RED, RED),
}
SEAT_HUES = [RED, GREEN, YELLOW, BLUE, MAGENTA, CYAN, WHITE, RED | INV, GREEN | INV, YELLOW | INV]


def load_rom():
    return open(ROM, "rb").read()


def glyph_bits(rom, code):
    """the 64 dots of a glyph, row by row, a list of 0/1"""
    return [(rom[code * 8 + row] >> (7 - col)) & 1 for row in range(8) for col in range(8)]


def pattern_dots(pattern, cell_w, cell_h):
    """a cell pattern (bit sy*cw+sx: a field pixel) as its 64 dots"""
    dot_w, dot_h = 8 // cell_w, 8 // cell_h
    return [(pattern >> ((row // dot_h) * cell_w + col // dot_w)) & 1 for row in range(8) for col in range(8)]


def nearest_table(rom, cell_w, cell_h):
    """pattern -> (glyph, dots wrong) for every pattern of a cw x ch cell"""
    cands = [(code, glyph_bits(rom, code)) for code in FIELD_GLYPHS]
    table = []
    for pattern in range(1 << (cell_w * cell_h)):
        want = pattern_dots(pattern, cell_w, cell_h)
        best = None
        for code, dots in cands:
            err = sum(want_dot != got_dot for want_dot, got_dot in zip(want, dots))
            if best is None or err < best[1]:
                best = (code, err)
        table.append(best)
    return table


def stats(rom):
    for name, (cell_w, cell_h, _layout) in MODELS.items():
        table = nearest_table(rom, cell_w, cell_h)
        exact = sum(1 for _layout, err in table if err == 0)
        worst = max(err for _layout, err in table)
        print("%-7s %4d patterns, %4d exact, worst %d dots" % (name, len(table), exact, worst))


# ---- a field to cells -------------------------------------------------

def read_tanks(path):
    if not path or not os.path.exists(path):
        return []
    data = open(path, "rb").read()
    return [(data[pos], data[pos + 1], data[pos + 2], data[pos + 3] * 2) for pos in range(0, len(data), 4)]


def tank_glyph(angle):
    """the ROM's tank nearest the barrel, and whether its body is on the left"""
    if angle < 23:
        return 0xF7, True
    if angle < 68:
        return 0xF6, True
    if angle < 90:
        return 0xF5, True
    if angle < 113:
        return 0xF2, False
    if angle < 158:
        return 0xF3, False
    return 0xF4, False


def tank_cell(xpos, ypos, cell_w, cell_h, angle):
    """the cell a tank (centre x, bottom line y-1) is drawn in"""
    glyph, body_left = tank_glyph(angle)
    if cell_w == 2:                        # TANK_W 2: x-1 and x; across two
        left, right = (xpos - 1) // 2, xpos // 2     # cells, the one its body fits
        col = right if (left != right and body_left) else left
    else:
        col = xpos
    bottom = ypos - 1
    row = bottom // cell_h
    sink = (cell_h - 1) - bottom % cell_h      # the glyph's bottom below the tank's
    if sink * 2 > cell_h and row > 0:       # (the nearer of two cells)
        row -= 1
    return col, row, glyph


class Look:
    """how a field is coloured: a rule, a sky, a dirt"""

    def __init__(self, rule, sky="plain", dirt="sand", tanks="seat"):
        self.rule, self.sky, self.dirt = rule, SKIES[sky], DIRTS[dirt]
        self.stars = sky == "stars"
        self.tanks = tanks             # "seat": seat colours; "sky": the sky's
                                       # (the turn's, seat 0 here, inverted)

    def tank(self, seat, band):
        if self.rule == "mono":
            return PLAIN
        if self.tanks == "seat":
            return SEAT_HUES[seat]
        return self.sky[band] | (INV if seat == 0 else 0)

    def cell(self, dirt, fire, count, band, table, col, row):
        full = (1 << count) - 1
        both = dirt | fire
        heavy_fx = bin(fire).count("1") * 2 >= count
        if self.rule == "mono":
            if fire and heavy_fx:
                return CHECKER, PLAIN
            if not both and self.stars and star_at(col, row):
                return STAR, PLAIN
            return table[both][0], PLAIN
        sky, dhue = self.sky[band], self.dirt[band]
        if fire:                         # fire: red, or yellow over red dirt
            return table[both][0], YELLOW if dhue == RED else RED
        if not dirt:
            if self.stars and sky == PLAIN and star_at(col, row):
                return STAR, PLAIN
            return BLANK, sky
        if dirt == full:
            return FULL, dhue
        if self.rule == "crust":
            return table[dirt][0], sky
        return table[dirt][0], dhue    # fringe


def star_at(col, row):
    return (col * 7 + row * 13 + col * row) % 23 == 0


def field_cells(pixels, width, height, tanks, model, look, table, errs=None):
    """[(glyph, colour)] for the screen's field rows, row by row"""
    cell_w, cell_h, _layout = MODELS[model]
    cols, rows = width // cell_w, height // cell_h
    out = []
    for row in range(rows):
        band = row * 4 // rows
        for col in range(cols):
            dirt = fire = 0
            for sub_y in range(cell_h):
                for sub_x in range(cell_w):
                    val = pixels[(row * cell_h + sub_y) * width + col * cell_w + sub_x]
                    bit = 1 << (sub_y * cell_w + sub_x)
                    if val == PX_DIRT:
                        dirt |= bit
                    elif val != PX_SKY:
                        fire |= bit
            if errs is not None:
                errs.append(table[dirt | fire][1])
            out.append(look.cell(dirt, fire, cell_w * cell_h, band, table, col, row))
    for seat, (alive, xpos, ypos, angle) in enumerate(tanks):
        if not alive:
            continue
        col, row, glyph = tank_cell(xpos, ypos, cell_w, cell_h, angle)
        if 0 <= col < cols and 0 <= row < rows:
            out[row * cols + col] = (glyph, look.tank(seat, row * 4 // rows))
    return out


# ---- drawing -----------------------------------------------------------

def palette_rgb(colour, lit):
    """a dot of a cell of this colour nibble, set (lit) or not"""
    hue, inv = colour >> 1, colour & 1
    bright = lit != inv
    if hue == 0:
        level = BRIGHT if bright else 0
        return (level, level, level)
    level = BRIGHT if bright else DIM
    return tuple(level if hue & (1 << chan) else 0 for chan in range(3))


def text_cells(text, colour=PLAIN):
    return [(ord(char), colour) for char in text]


def draw_screen(rom, cells, layout):
    """the 384x192 frame FujiNet Go OSI draws, as a PIL image"""
    from PIL import Image
    cols, rows = LAYOUT[layout]["cols"], LAYOUT[layout]["rows"]
    img = Image.new("RGB", (384, 192))
    put = img.putpixel
    dot_w, dot_h = (2, 1) if layout == 24 else (1, 2)
    glyphs = {}
    for idx, (glyph, colour) in enumerate(cells[:cols * rows]):
        row, col = divmod(idx, cols)
        bits = glyphs.setdefault(glyph, glyph_bits(rom, glyph))
        lit_rgb, off = palette_rgb(colour, 1), palette_rgb(colour, 0)
        for glyph_y in range(8):
            for glyph_x in range(8):
                rgb = lit_rgb if bits[glyph_y * 8 + glyph_x] else off
                for ddy in range(dot_h):
                    for ddx in range(dot_w):
                        put(((col * 8 + glyph_x) * dot_w + ddx, (row * 8 + glyph_y) * dot_h + ddy), rgb)
    return img


HUD = {24: ["ANN      45` 750  $1200", "BABY MISSILE x 9    W"],
       48: ["ANN       ANGLE  45  POWER 750     WIND <3   $1200",
            "BABY MISSILE x 9            W: WEAPON  I: ITEMS"]}


def frame(rom, px_path, tanks_path, model, look, table, errs=None):
    cell_w, cell_h, layout = MODELS[model]
    lay = LAYOUT[layout]
    width, height = lay["cols"] * cell_w, lay["field_rows"] * cell_h
    pixels = open(px_path, "rb").read()
    if len(pixels) != width * height:
        sys.exit("%s: %d bytes, not %dx%d" % (px_path, len(pixels), width, height))
    cells = field_cells(pixels, width, height, read_tanks(tanks_path), model, look, table, errs)
    for line in HUD[layout][:lay["rows"] - lay["field_rows"]]:
        cells += text_cells(line.ljust(lay["cols"])[:lay["cols"]])
    return draw_screen(rom, cells, layout)


def to_43(img, width):
    from PIL import Image
    return img.resize((width, width * 3 // 4), Image.NEAREST)


# ---- Checkpoint 1's sheets --------------------------------------------

def grid(rows, tile, label_w, title):
    """rows: [(label, [PIL images])] -> one image, the tiles 4:3"""
    from PIL import Image, ImageDraw
    ncols = max(len(item[1]) for item in rows)
    tile_h = tile * 3 // 4
    canvas = Image.new("RGB", (label_w + ncols * (tile + 4), 30 + len(rows) * (tile_h + 4)), (40, 40, 40))
    draw = ImageDraw.Draw(canvas)
    draw.text((6, 8), title, fill=(255, 255, 160))
    for row_no, (label, imgs) in enumerate(rows):
        top = 30 + row_no * (tile_h + 4)
        draw.multiline_text((6, top + 6), label, fill=(255, 255, 255))
        for col_no, img in enumerate(imgs):
            canvas.paste(to_43(img, tile), (label_w + col_no * (tile + 4), top))
    return canvas


def sheet(rom, outdir, ref):
    os.makedirs(outdir, exist_ok=True)
    tables = {}

    def table_of(model):
        cell_w, cell_h, _layout = MODELS[model]
        if (cell_w, cell_h) not in tables:
            tables[(cell_w, cell_h)] = nearest_table(rom, cell_w, cell_h)
        return tables[(cell_w, cell_h)]

    scenes = sorted(fname[:-3] for fname in os.listdir(os.path.join(ref, "24:2x2")) if fname.endswith(".px"))

    def shots(model, look, errs=None):
        return [frame(rom, os.path.join(ref, model, scene + ".px"), os.path.join(ref, model, scene + ".tanks"),
                      model, look, table_of(model), errs) for scene in scenes]

    # 1: the cell models, mono (the shapes)
    rows = []
    for model in MODELS:
        cell_w, cell_h, layout = MODELS[model]
        errs = []
        imgs = shots(model, Look("mono"), errs)
        lay = LAYOUT[layout]
        wrong = sum(errs) * 100.0 / (len(errs) * 64)
        rows.append(("%s\n%dx%d field\n%.1f%% dots off" % (model, lay["cols"] * cell_w, lay["field_rows"] * cell_h, wrong),
                     imgs))
    grid(rows, 384, 120, "1. Cell models (no 630): " + ", ".join(scenes)).save(
        os.path.join(outdir, "1-models.png"))

    # 2: the colour rules on the candidates
    rows = []
    for model in ("24:2x2", "48:1x8", "48:2x4"):
        for rule, sky, dirt in (("fringe", "plain", "sand"), ("crust", "plain", "sand"),
                                ("fringe", "black", "grass"), ("crust", "black", "earth")):
            rows.append(("%s\n%s\n%s sky\n%s" % (model, rule, sky, dirt), shots(model, Look(rule, sky, dirt))))
    grid(rows, 384, 120, "2. Colour rules (630)").save(os.path.join(outdir, "2-colour.png"))

    # 3: the skies and dirts, one scene
    rows = []
    for model in ("24:2x2", "48:1x8", "48:2x4"):
        imgs = []
        for (sky, dirt) in zip(SKIES, DIRTS):
            imgs.append(frame(rom, os.path.join(ref, model, scenes[0] + ".px"),
                              os.path.join(ref, model, scenes[0] + ".tanks"), model,
                              Look("fringe", sky, dirt), table_of(model)))
        rows.append((model + "\nfringe", imgs))
    names = ", ".join("%s/%s" % pair for pair in zip(SKIES, DIRTS))
    grid(rows, 256, 80, "3. Skies/dirts: " + names).save(os.path.join(outdir, "3-skies.png"))

    # 0: the look recommended, both screens, full size
    for model in ("24:2x2", "48:1x8"):
        imgs = [frame(rom, os.path.join(ref, model, scene + ".px"), os.path.join(ref, model, scene + ".tanks"),
                      model, look, table_of(model))
                for look in (Look("fringe", "plain", "sand", "sky"), Look("mono")) for scene in scenes[:2]]
        grid([(model + "\nfringe,\ntanks in\nthe sky's\ncolour", imgs[:2]), (model + "\nmono", imgs[2:])],
             768, 100, "0. Recommended: %s, %s" % (model, ", ".join(scenes[:2]))).save(
            os.path.join(outdir, "0-%s.png" % model.split(":")[0]))

    # 4: the tanks at every angle, close up
    rows = []
    for layout in (24, 48):
        lay = LAYOUT[layout]
        for colour in ("seat", "sky", "mono"):
            cells = [(BLANK, PLAIN if colour == "mono" else BLUE)] * (lay["cols"] * lay["rows"])
            cells = list(cells)
            for idx, angle in enumerate((0, 45, 80, 100, 135, 180)):
                glyph, _layout = tank_glyph(angle)
                spot = (lay["rows"] // 2) * lay["cols"] + 2 + idx * 3
                hue = {"seat": SEAT_HUES[idx], "sky": BLUE, "mono": PLAIN}[colour]
                if colour == "sky" and idx == 0:
                    hue = BLUE | INV       # (the turn's tank, inverted)
                cells[spot] = (glyph, hue)
                for off in range(-1, 2):
                    cells[spot + lay["cols"] + off] = (FULL, PLAIN if colour == "mono" else YELLOW)
            img = draw_screen(rom, cells, layout)
            # the middle rows, 4x
            from PIL import Image
            big = to_43(img, 1536)
            tile_h = 1152 // lay["rows"]
            crop = big.crop((0, (lay["rows"] // 2 - 1) * tile_h, 1536 * 20 // lay["cols"], (lay["rows"] // 2 + 2) * tile_h))
            label = {"seat": "630, seat\ncolours", "sky": "630, sky's\ncolour (1st:\nthe turn's,\ninverted)",
                     "mono": "mono"}[colour]
            rows.append(("%dx%d\n%s" % (lay["cols"], lay["rows"], label), crop))
    from PIL import Image, ImageDraw
    width = max(item[1].size[0] for item in rows) + 100
    canvas = Image.new("RGB", (width, 30 + sum(item[1].size[1] + 6 for item in rows)), (40, 40, 40))
    draw = ImageDraw.Draw(canvas)
    draw.text((6, 8), "4. Tanks at 0, 45, 80, 100, 135, 180 degrees (ROM $F7 $F6 $F5 $F2 $F3 $F4)",
              fill=(255, 255, 160))
    ypos = 30
    for label, img in rows:
        draw.multiline_text((6, ypos + 6), label, fill=(255, 255, 255))
        canvas.paste(img, (100, ypos))
        ypos += img.size[1] + 6
    canvas.save(os.path.join(outdir, "4-tanks.png"))


def tables(rom, out):
    """the game's two tables (ca65): a 2x2 cell's glyph (cel2, 16: bit 0
    top left, 1 top right, 2 bottom left, 3 bottom right) and a 1x8 one's
    (cel8, 256: bit n row n, 0 the top)"""
    lines = ["; celltab.inc -- GENERATED by tools/osi/mklook_osi.py tables: a field cell's",
             "; character, the ROM's (chgsup2) nearest to its pixels. cel2: a 24x24 cell",
             "; of 2x2 (bit 0 top left, 1 top right, 2 bottom left, 3 bottom right: the",
             "; four 3/4 patterns are triangles); cel8: a 48x12 cell, a column of 8 (bit n",
             "; row n, 0 the top). Glyph codes only, not the ROM's bitmaps."]
    for name, (cell_w, cell_h) in (("cel2", (2, 2)), ("cel8", (1, 8))):
        table = [glyph for glyph, _err in nearest_table(rom, cell_w, cell_h)]
        lines.append("%s:" % name)
        for pos in range(0, len(table), 16):
            lines.append("        .byte " + ", ".join("$%02X" % glyph for glyph in table[pos:pos + 16]))
    open(out, "w").write("\n".join(lines) + "\n")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    rom = load_rom()
    cmd = sys.argv[1]
    if cmd == "stats":
        stats(rom)
    elif cmd == "tables":
        tables(rom, sys.argv[2])
    elif cmd == "sheet":
        sheet(rom, sys.argv[2], sys.argv[3])
    elif cmd == "frame":
        out, px_path, tanks, model = sys.argv[2:6]
        look = Look(*sys.argv[6:9]) if len(sys.argv) > 6 else Look("mono")
        cell_w, cell_h, _layout = MODELS[model]
        to_43(frame(rom, px_path, tanks, model, look, nearest_table(rom, cell_w, cell_h)), 768).save(out)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
