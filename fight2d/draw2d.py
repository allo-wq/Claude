"""2D cartoon version of the robot boxing fight, drawn with Grease Pencil.
Every frame is drawn from the recorded side-view poses in DATA."""
import bpy, math, random

D = bpy.data
scene = bpy.context.scene
random.seed(7)
FR = {int(k): v for k, v in DATA["frames"].items()}
HITS = DATA["hits"]
START, END = DATA["start"], DATA["end"]


# ======================================================================== helpers
def lin(h):
    """'#RRGGBB' (sRGB) -> linear RGB."""
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def add(a, b, s=1.0):
    return (a[0] + b[0] * s, a[1] + b[1] * s)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def mix(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def length(a):
    return math.hypot(a[0], a[1])


def norm(a, fallback=(0.0, 1.0)):
    l = length(a)
    return (a[0] / l, a[1] / l) if l > 1e-4 else fallback


def frame_axes(up, fwd):
    """Orthonormal (up, forward) pair in 2D; forward keeps the facing side of `fwd`."""
    u = norm(up)
    v = (u[1], -u[0])
    if v[0] * fwd[0] + v[1] * fwd[1] < 0:
        v = (-v[0], -v[1])
    return u, v


def circle(c, r, n=24):
    return [(c[0] + r * math.cos(2 * math.pi * i / n), c[1] + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def rrect(c, u, v, h, w, rad, seg=4):
    """Rounded rectangle centred at c; h along u (up), w along v (forward)."""
    rad = min(rad, h / 2, w / 2)
    pts = []
    for (sa, sb, a0) in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        cx, cy = sa * (w / 2 - rad), sb * (h / 2 - rad)
        for k in range(seg + 1):
            a = math.radians(a0 + 90 * k / seg)
            x, y = cx + rad * math.cos(a), cy + rad * math.sin(a)
            pts.append((c[0] + v[0] * x + u[0] * y, c[1] + v[1] * x + u[1] * y))
    return pts


def star(c, r_out, r_in, n=10, rot=0.0):
    pts = []
    for i in range(2 * n):
        r = r_out if i % 2 == 0 else r_in
        a = rot + math.pi * i / n
        pts.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
    return pts


def ellipse(c, rx, ry, n=28):
    return [(c[0] + rx * math.cos(2 * math.pi * i / n), c[1] + ry * math.sin(2 * math.pi * i / n)) for i in range(n)]


# ======================================================================== grease pencil plumbing
class Paints:
    """One Grease Pencil material per (line colour, fill colour) pair."""

    def __init__(self, gpd):
        self.gpd, self.index = gpd, {}

    def __call__(self, stroke=None, fill=None):
        key = (stroke, fill)
        if key not in self.index:
            m = D.materials.new(f"2D {stroke or '-'} {fill or '-'}")
            D.materials.create_gpencil_data(m)
            g = m.grease_pencil
            g.color = (*lin(stroke), 1.0) if stroke else (0, 0, 0, 0)
            g.fill_color = (*lin(fill), 1.0) if fill else (0, 0, 0, 0)
            self.gpd.materials.append(m)
            self.index[key] = len(self.gpd.materials) - 1
        return self.index[key]


class Sketch:
    """Collects strokes for one drawing, then writes them in bulk."""

    def __init__(self, paints):
        self.p, self.s = paints, []

    def line(self, pts, r, color, opacity=1.0):
        self.s.append((pts, r, self.p(stroke=color), False, False, opacity, 1.0))

    def limb(self, pts, r, color, outline, ow=0.02, opacity=1.0):
        if outline:
            self.line(pts, r + ow, outline, opacity)
        self.line(pts, r, color, opacity)

    def shape(self, pts, fill, outline=None, ow=0.02, fill_opacity=1.0, opacity=1.0):
        self.s.append((pts, ow if outline else 0.001, self.p(stroke=outline, fill=fill), True, True,
                       opacity, fill_opacity))

    def write(self, layer, frame):
        d = layer.frames.new(frame).drawing
        if not self.s:
            return
        d.add_strokes([len(s[0]) for s in self.s])
        pos, rad, opa = [], [], []
        mats, cyc, fid, fop = [], [], [], []
        for i, (pts, r, m, closed, filled, o, fo) in enumerate(self.s):
            for (x, z) in pts:
                pos += (x, 0.0, z)
            rad += [r] * len(pts)
            opa += [o] * len(pts)
            mats.append(m)
            cyc.append(closed)
            fid.append(i + 1 if filled else 0)
            fop.append(fo)

        def attr(name, typ, dom):
            return d.attributes.get(name) or d.attributes.new(name, typ, dom)
        attr("position", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", pos)
        attr("radius", "FLOAT", "POINT").data.foreach_set("value", rad)
        attr("opacity", "FLOAT", "POINT").data.foreach_set("value", opa)
        attr("material_index", "INT", "CURVE").data.foreach_set("value", mats)
        attr("cyclic", "BOOLEAN", "CURVE").data.foreach_set("value", cyc)
        attr("fill_id", "INT", "CURVE").data.foreach_set("value", fid)
        attr("fill_opacity", "FLOAT", "CURVE").data.foreach_set("value", fop)
        d.tag_positions_changed()


# ======================================================================== style
INK = "#1B1026"
PAL = {
    "Red": dict(main="#E8483A", shade="#A5302A", trim="#6E1C1A", suit="#3B3552", suit_far="#2A2540",
                glove="#FFC53D", glove_far="#D69A2A", glow="#FFB23B", glow_hot="#FFF3B0", aura="#FFB22E"),
    "Blue": dict(main="#3F7FEA", shade="#2955A6", trim="#1B3A7A", suit="#3B3552", suit_far="#2A2540",
                 glove="#F3F5FA", glove_far="#BFC6D4", glow="#5FE8FF", glow_hot="#D8FBFF", aura="#5FE8FF"),
}
BLACK = dict(main="#101010", shade="#101010", trim="#101010", suit="#101010", suit_far="#101010",
             glove="#101010", glove_far="#101010", glow="#101010", glow_hot="#101010", aura="#101010")

ONES = set(range(140, 153))                     # drawn on every frame around the uppercut
UPPER = [h for h in HITS if h["kind"] == "uppercut"][0]
INVERT = {UPPER["frame"], UPPER["frame"] + 1}  # black & white "impact frames"
RED_POWER = (134, 164)
BLUE_KO = 176


def pose_frame(f):
    return f if (f in ONES or f % 2 == 1) else f - 1


def draw_fighter(sk, name, f, ink=INK, pal=None):
    P = FR[f][name]
    c = pal or PAL[name]
    pu, pv = frame_axes(P["pu"], P["pf"])
    cu, cv = frame_axes(P["cu"], P["cf"])
    hu, hv = frame_axes(P["hu"], P["hf"])

    def arm(side, near):
        sh, el, wr, tip = P[side]
        if near:
            sk.shape(circle(sh, 0.10), c["main"], ink)
        sk.limb([sh, el], 0.05, c["suit"] if near else c["suit_far"], ink)
        sk.limb([el, wr], 0.06, c["main"] if near else c["shade"], ink)
        d = norm(sub(tip, wr))
        sk.limb([add(wr, d, -0.02), add(wr, d, 0.03)], 0.068, c["trim"], ink)
        sk.shape(circle(add(wr, d, 0.085), 0.11), c["glove"] if near else c["glove_far"], ink)

    def leg(side, near):
        hip, kn, an, toe = P[side]
        sk.limb([hip, kn], 0.075, c["suit"] if near else c["suit_far"], ink)
        sk.limb([kn, an], 0.065, c["main"] if near else c["shade"], ink)
        sk.shape(circle(kn, 0.072), c["main"] if near else c["shade"], ink)
        d = sub(toe, an)
        sk.limb([add(an, d, -0.3), add(an, d, 1.0)], 0.058, c["suit"] if near else c["suit_far"], ink)

    # far side first, then body, then near side
    sh_far = P["af"][0]
    sk.shape(circle(sh_far, 0.095), c["shade"], ink)
    arm("af", False)
    leg("lf", False)
    sk.limb([add(P["pelvis"], pu, 0.06), add(P["chest"], cu, -0.12)], 0.085, c["suit"], ink)
    sk.shape(rrect(add(P["pelvis"], pu, 0.03), pu, pv, 0.20, 0.32, 0.06), c["trim"], ink)
    belt = add(P["pelvis"], pu, 0.12)
    sk.limb([add(belt, pv, -0.16), add(belt, pv, 0.16)], 0.022, c["glow"], ink, 0.012)
    sk.limb([add(P["chest"], cu, 0.15), add(P["head"], hu, -0.12)], 0.045, c["suit"], ink)
    sk.shape(rrect(P["chest"], cu, cv, 0.34, 0.40, 0.09), c["main"], ink)
    sk.shape(circle(add(add(P["chest"], cv, 0.13), cu, 0.03), 0.045), c["glow"], ink, 0.012)
    sk.shape(rrect(add(P["chest"], cu, 0.18), cu, cv, 0.06, 0.30, 0.03), c["trim"], ink)
    head = P["head"]
    sk.shape(rrect(add(head, hu, 0.17), hu, hv, 0.06, 0.07, 0.025), c["trim"], ink)   # crest
    sk.shape(rrect(head, hu, hv, 0.30, 0.30, 0.09), c["main"], ink)
    sk.shape(circle(add(head, hv, -0.04), 0.05), c["trim"], ink, 0.012)                 # ear
    glow = c["glow"]
    if name == "Red" and RED_POWER[0] <= f <= RED_POWER[1]:
        glow = c["glow_hot"]
    if name == "Blue" and f >= BLUE_KO and f not in (178, 179, 182):
        glow = "#2C3140"
    sk.shape(rrect(add(add(head, hv, 0.105), hu, 0.02), hu, hv, 0.075, 0.11, 0.03), glow, ink, 0.015)
    leg("ln", True)
    arm("an", True)


def draw_aura(sk, name, f):
    P = FR[f][name]
    col = PAL[name]["aura"]
    pulse = 0.05 + 0.025 * math.sin(f * 1.3)
    for side in ("af", "an"):
        sh, el, wr, tip = P[side]
        sk.line([sh, el, wr, tip], 0.11 + pulse, col, 0.35)
    for side in ("lf", "ln"):
        hip, kn, an, toe = P[side]
        sk.line([hip, kn, an, toe], 0.12 + pulse, col, 0.35)
    sk.line([P["pelvis"], P["chest"], P["head"]], 0.26 + pulse, col, 0.35)
    sk.line([P["head"], P["head"]], 0.24 + pulse, col, 0.35)


def shadow(sk, name, f):
    P = FR[f][name]
    x = (P["ln"][2][0] + P["lf"][2][0] + P["pelvis"][0] * 2) / 4
    h = max(0.0, min(P["pelvis"][1], P["ln"][2][1], P["lf"][2][1]) - 0.1)
    k = max(0.35, 1 - h / 2.0)
    sk.shape(ellipse((x, 0.0), 0.55 * k, 0.06 * k), "#07060D", None, fill_opacity=0.55)


# ======================================================================== letters (thick-stroke font)
GLYPHS = {
    "K": ([[(0, 0), (0, 1)], [(0.62, 1), (0.02, 0.42)], [(0.2, 0.6), (0.66, 0)]], 0.85),
    "O": ([[(0.33 + 0.33 * math.cos(a / 16 * 2 * math.pi), 0.5 + 0.5 * math.sin(a / 16 * 2 * math.pi))
            for a in range(17)]], 0.95),
    "P": ([[(0, 0), (0, 1), (0.36, 1), (0.53, 0.9), (0.57, 0.75), (0.53, 0.6), (0.36, 0.5), (0.02, 0.5)]], 0.8),
    "W": ([[(0, 1), (0.2, 0), (0.42, 0.62), (0.64, 0), (0.84, 1)]], 1.05),
    "!": ([[(0.1, 1), (0.1, 0.36)], [(0.1, 0.03), (0.1, 0.04)]], 0.42),
    ".": ([[(0.1, 0.03), (0.1, 0.04)]], 0.42),
}


def text(sk, s, center, size, rot=0.0, fill="#FFD93D", ink=INK, opacity=1.0):
    width = sum(GLYPHS[ch][1] for ch in s) - 0.25
    ca, sa = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    xform = lambda x, y: (center[0] + size * ((x - width / 2) * ca - (y - 0.5) * sa),
                          center[1] + size * ((x - width / 2) * sa + (y - 0.5) * ca))
    strokes, x0 = [], 0.0
    for ch in s:
        polys, adv = GLYPHS[ch]
        strokes += [[xform(x0 + x, y) for x, y in poly] for poly in polys]
        x0 += adv
    for poly in strokes:                          # drop shadow
        sk.line([(x + size * 0.05, y - size * 0.06) for x, y in poly], size * 0.15, ink, opacity * 0.6)
    for poly in strokes:
        sk.line(poly, size * 0.15, ink, opacity)
    for poly in strokes:
        sk.line(poly, size * 0.095, fill, opacity)


# ======================================================================== the scene
def clean():
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in list(D.objects):
        D.objects.remove(o, do_unlink=True)
    for coll in (D.meshes, D.materials, D.armatures, D.cameras, D.lights, D.actions, D.grease_pencils):
        for x in list(coll):
            coll.remove(x)
    scene.timeline_markers.clear()


clean()
scene.render.fps = DATA["fps"]
scene.frame_start, scene.frame_end = START, END
gpd = D.grease_pencils.new("Fight2D")
art = D.objects.new("Fight2D", gpd)
scene.collection.objects.link(art)
paints = Paints(gpd)
layers = {}
for name in ("Background", "Flash", "Fighters", "Effects", "Text"):
    layers[name] = gpd.layers.new(name)
    layers[name].use_lights = False

# ---------------------------------------------------------------- background (one drawing)
bg = Sketch(paints)
bg.shape(rrect((1, 4), (0, 1), (1, 0), 14, 30, 0.01), "#141A35")
for rx, ry, col in ((9, 5.0, "#171E3D"), (7, 3.9, "#1A2245"), (5, 3.0, "#1E274E"), (3.2, 2.2, "#222C56")):
    bg.shape(ellipse((0.6, 2.6), rx, ry, 48), col)
for top, bottom in (((-3.2, 9), (-0.7, 0)), ((4.2, 9), (1.0, 0))):   # spotlight beams
    bg.shape([(top[0] - 0.3, 9), (top[0] + 0.3, 9), (bottom[0] + 1.1, 0), (bottom[0] - 1.1, 0)],
             "#FFF4DA", fill_opacity=0.035)
for i in range(52):                                      # far crowd, dim, behind the ring
    x = -13 + i * 0.55 + random.uniform(-0.1, 0.1)
    zb = 0.35 + random.uniform(-0.05, 0.1)
    tone = random.choice(("#1A2142", "#1C2446", "#18203E"))
    bg.shape(rrect((x, zb), (0, 1), (1, 0), 0.6, 0.38, 0.16), tone)
    bg.shape(circle((x, zb + 0.43), 0.13, 14), tone)
bg.shape(rrect((0, -0.45), (0, 1), (1, 0), 0.9, 10.6, 0.04), "#2E2847", INK)      # ring apron
bg.limb([(-5.3, 0.0), (5.3, 0.0)], 0.028, "#D9CFEA", INK)                           # canvas edge
bg.shape(rrect((0, -2.1), (0, 1), (1, 0), 2.4, 30, 0.01), "#0B0A14")             # arena floor
for i in range(40):                                      # front-row crowd at the bottom of the frame
    x = -12 + i * 0.62 + random.uniform(-0.12, 0.12)
    zb = -0.78 + random.uniform(-0.06, 0.06)
    tone = random.choice(("#07060D", "#0A0912", "#06050B"))
    bg.shape(rrect((x, zb), (0, 1), (1, 0), 0.62, 0.46, 0.18), tone)
    bg.shape(circle((x, zb + 0.44), 0.16, 16), tone)
    if random.random() < 0.3:
        bg.limb([(x + 0.15, zb + 0.15), (x + 0.3 * random.choice((1, -1)), zb + 0.72)], 0.055, tone, None)
for x, pad in ((-4.6, "#E8483A"), (4.6, "#3F7FEA")):                               # corner posts
    bg.shape(rrect((x, 0.72), (0, 1), (1, 0), 1.5, 0.16, 0.05), "#B9BDCB", INK)
    for z in (0.45, 0.85, 1.25):
        bg.shape(rrect((x, z), (0, 1), (1, 0), 0.16, 0.24, 0.05), pad, INK, 0.015)
for z, col in ((0.45, "#EDE7F2"), (0.85, "#E8483A"), (1.25, "#3F7FEA")):          # ropes
    bg.limb([(-4.5, z), (0, z - 0.03), (4.5, z)], 0.025, col, INK, 0.015)
bg.write(layers["Background"], START)

# ---------------------------------------------------------------- white flash for the impact frames
Sketch(paints).write(layers["Flash"], START)
fl = Sketch(paints)
fl.shape(rrect((1, 2), (0, 1), (1, 0), 30, 40, 0.01), "#FFFFFF")
fl.write(layers["Flash"], min(INVERT))
Sketch(paints).write(layers["Flash"], max(INVERT) + 1)

# ---------------------------------------------------------------- fighters (on twos, ones around the KO)
for f in range(START, END + 1):
    if pose_frame(f) != f:
        continue
    sk = Sketch(paints)
    if f in INVERT:
        for n in ("Blue", "Red"):
            draw_fighter(sk, n, f, ink="#101010", pal=BLACK)
    else:
        shadow(sk, "Blue", f)
        shadow(sk, "Red", f)
        draw_fighter(sk, "Blue", f)
        if RED_POWER[0] <= f <= RED_POWER[1]:
            draw_aura(sk, "Red", f)
        draw_fighter(sk, "Red", f)
    sk.write(layers["Fighters"], f)

# ---------------------------------------------------------------- effects (every frame)
# who is attacking when: every hit plus the two misses (blue's hook and blue's last jab)
ATTACKS = [(h["who"], h["frame"] - 5, h["frame"]) for h in HITS] + [("Blue", 65, 73), ("Blue", 134, 138)]


def speed_lines(sk, f):
    g = pose_frame(f)
    prev = pose_frame(g - 1)
    if prev < START:
        return
    for who, f0, f1 in ATTACKS:                    # streaks behind the attacking glove / foot
        if not (f0 <= g <= f1):
            continue
        A, B = FR[prev][who], FR[g][who]
        a, b = max(((A[s][3], B[s][3]) for s in ("an", "af", "ln", "lf")), key=lambda ab: length(sub(ab[1], ab[0])))
        d = sub(b, a)
        sp = length(d)
        if sp < 0.08:
            continue
        u = norm(d)
        n = (-u[1], u[0])
        L = min(0.6, sp * 1.8 + 0.15)
        for k, off in enumerate((-0.08, 0.0, 0.08)):
            s0 = add(add(b, u, -0.16 - 0.05 * abs(k - 1)), n, off)
            sk.line([s0, add(s0, u, -L * (1 - 0.25 * abs(k - 1)))], 0.013, "#FFFFFF", 0.85)
    if 163 <= g <= 172:                            # blue flying through the air
        A, B = FR[prev]["Blue"], FR[g]["Blue"]
        u = norm(sub(B["pelvis"], A["pelvis"]))
        n = (-u[1], u[0])
        if n[1] < 0:
            n = (-n[0], -n[1])
        for off in (0.3, 0.55, 0.8):
            s0 = add(add(B["pelvis"], u, -0.45), n, off)
            sk.line([s0, add(s0, u, -0.7)], 0.015, "#FFFFFF", 0.6)


def hit_fx(sk, f, inverted):
    for h in HITS:
        t = f - h["frame"]
        last = h["hold"] + 3
        if not (0 <= t <= last):
            continue
        size = {"block": 0.24, "head": 0.32, "body": 0.34, "uppercut": 0.5}[h["kind"]]
        c = tuple(h["pos"])
        if inverted:
            for i in range(18):
                a = i / 18 * 2 * math.pi + 0.1
                r0, r1 = 0.35 + 0.2 * (i % 3), 2.8 + 0.6 * (i % 2)
                sk.line([(c[0] + r0 * math.cos(a), c[1] + r0 * math.sin(a)),
                         (c[0] + r1 * math.cos(a), c[1] + r1 * math.sin(a))], 0.03 + 0.02 * (i % 2), "#101010")
            continue
        k = [0.65, 1.0, 1.12, 1.0, 0.85, 0.7, 0.5, 0.3][min(t, 7)]
        if h["kind"] == "uppercut":
            k = [0, 0, 0.9, 1.25, 1.15, 1.0, 0.85, 0.6, 0.35][min(t, 8)]
            if k == 0:
                continue
        rot = 0.12 * (1 if t % 2 else -1)
        r = size * k
        sk.shape(star(c, r * 1.25, r * 0.55, 10, rot), "#FF6A1F", INK, 0.02)
        sk.shape(star(c, r, r * 0.45, 10, rot + 0.15), "#FFE45C", None)
        sk.shape(star(c, r * 0.55, r * 0.25, 8, rot), "#FFFFFF", None)
        if t <= 3:
            for i in range(12):
                a = i / 12 * 2 * math.pi + rot
                r0, r1 = r * 1.45, r * (2.1 + 0.4 * (i % 2))
                sk.line([(c[0] + r0 * math.cos(a), c[1] + r0 * math.sin(a)),
                         (c[0] + r1 * math.cos(a), c[1] + r1 * math.sin(a))], 0.018, "#FFFFFF")


def landing_dust(sk, f):
    t = f - BLUE_KO + 1
    if not (0 <= t <= 14):
        return
    P = FR[BLUE_KO]["Blue"]
    xs = [P["pelvis"][0] - 0.6, P["pelvis"][0], P["head"][0], P["head"][0] + 0.5, P["ln"][3][0]]
    for i, x in enumerate(xs):
        r = 0.1 + 0.035 * t * (1 + 0.15 * i)
        fade = max(0.0, 0.85 - t / 15)
        sk.shape(ellipse((x + 0.03 * t * (i - 2), 0.04 + r * 0.45), r, r * 0.7, 18), "#B9B2D1",
                 fill_opacity=fade, opacity=fade)


def dizzy(sk, f):
    if f < BLUE_KO + 10:
        return
    h = FR[pose_frame(f)]["Blue"]["head"]
    for k in range(3):
        a = f * 0.22 + k * 2 * math.pi / 3
        c = (h[0] + 0.34 * math.cos(a), h[1] + 0.45 + 0.09 * math.sin(a))
        sk.shape(star(c, 0.11, 0.05, 5, a), "#FFE45C", INK, 0.015)


for f in range(START, END + 1):
    sk = Sketch(paints)
    inv = f in INVERT
    if not inv:
        speed_lines(sk, f)
        landing_dust(sk, f)
        dizzy(sk, f)
    hit_fx(sk, f, inv)
    sk.write(layers["Effects"], f)

# ---------------------------------------------------------------- comic text
up = UPPER["frame"]
pow_pos = (UPPER["pos"][0] + 0.78, UPPER["pos"][1] + 0.32)
for f in range(START, END + 1):
    sk = Sketch(paints)
    t = f - (up + 2)
    if 0 <= t <= 8:
        k = [0.5, 1.3, 1.1, 1.0][min(t, 3)] * (1 if t < 6 else max(0.0, 1 - (t - 5) / 4))
        if k > 0:
            text(sk, "POW!", pow_pos, 0.36 * k, rot=12 + (2 if t % 4 < 2 else -2), fill="#FFE45C")
    t = f - 188
    if t >= 0:
        k = [0.3, 0.8, 1.25, 1.12, 1.0][min(t, 4)]
        wob = 1.5 * math.sin(f * 0.5)
        text(sk, "K.O.!", (1.3, 2.2), 0.62 * k, rot=-4 + wob, fill="#FFD93D")
    sk.write(layers["Text"], f)

# ---------------------------------------------------------------- camera
cd = D.cameras.new("Camera2D")
cd.type = "ORTHO"
cam = D.objects.new("Camera2D", cd)
scene.collection.objects.link(cam)
cam.rotation_euler = (math.radians(90), 0, 0)
scene.camera = cam
CAM = [(1, 0.0, 1.15, 7.4), (40, 0.0, 1.15, 6.4), (60, 0.0, 1.12, 5.3), (100, 0.05, 1.12, 5.1),
       (128, 0.0, 1.12, 4.7), (140, 0.2, 1.22, 4.2), (146, 0.3, 1.28, 4.0), (152, 0.6, 1.3, 4.9),
       (170, 1.2, 1.05, 6.4), (186, 1.15, 1.05, 6.3), (END, 1.15, 1.08, 5.9)]
SHAKE = {h["frame"]: {"block": 0.03, "head": 0.05, "body": 0.06, "uppercut": 0.14}[h["kind"]] for h in HITS}
SHAKE[BLUE_KO] = 0.08
keys = {f: [x, z, s] for f, x, z, s in CAM}
for f in sorted(keys):
    x, z, s = keys[f]
    cam.location = (x, -10, z)
    cd.ortho_scale = s
    cam.keyframe_insert("location", frame=f)
    cd.keyframe_insert("ortho_scale", frame=f)
cam.location = (0, 0, 0)
shake = D.objects.new("CameraShake", None)
scene.collection.objects.link(shake)
cam.parent = shake
for f, a in SHAKE.items():
    for df, (x, z) in enumerate([(0, 0), (1, -0.6), (-0.8, 0.5), (0.5, 0.7), (-0.3, -0.4), (0.12, 0.1), (0, 0)]):
        shake.location = (x * a, 0, z * a)
        shake.keyframe_insert("location", frame=f + df)

# ---------------------------------------------------------------- render + viewport
scene.render.engine = "BLENDER_WORKBENCH"
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.view_settings.view_transform = "Standard"
scene.render.filepath = "//fight2d_"
try:
    scene.render.image_settings.media_type = "VIDEO"
    scene.render.image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
except Exception:
    pass
try:
    scene.sync_mode = "FRAME_DROP"
except Exception:
    pass
for scr in D.screens:
    for area in scr.areas:
        if area.type == "VIEW_3D":
            sp = area.spaces[0]
            sp.region_3d.view_perspective = "CAMERA"
            sp.shading.type = "SOLID"              # 2D needs no heavy preview mode
            sp.shading.color_type = "MATERIAL"
            sp.shading.show_object_outline = False
            sp.overlay.show_extras = False
            sp.overlay.show_floor = False
            sp.overlay.show_axis_x = sp.overlay.show_axis_y = False
scene.frame_set(START)
print("2D fight ready! Press play.")
