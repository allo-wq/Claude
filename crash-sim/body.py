"""Driver (clothed + anatomical/x-ray), seat, belts, airbag and cabin.

All drawing happens in the vehicle-interior frame (metres, z up, origin at
the driver's hip joint at t=0). Call common.set_world() first.
"""
import math
import cairo
import numpy as np

import physics as P
from common import catmull, poly, ellipse, lerp, lerpc, clamp, smooth, hexc

# ------------------------------------------------------------------ pose
class Pose:
    pass


def rest_pose():
    p = Pose()
    p.t = -1.0
    p.q = (0.0, P.THETA0, P.PSI0)
    p.org = {k: (0.0, 0.0) for k in P.ORGAN_PARAMS}
    p.brain_rot = 0.0
    p.bag = None
    p.F_sb = 0.0
    p.F_lap = 0.0
    p.chest_defl = 0.0
    p.wheel_shift = p.knee_shift = p.foot_shift = 0.0
    p.deform = 0.0
    p.pos = 0.0
    p.A = 0.0
    p.head_exc = 0.0
    p.F_hard = 0.0
    p.F_bag = 0.0
    p.vent = 1.0
    return p


def pose_at(d, t):
    """Pose at simulation time t (s). t<=0 -> rest (pre-impact)."""
    if t <= 0:
        p = rest_pose()
        p.t = t
        p.pos = d['kmh'] / 3.6 * t
        return p
    ts = d['t']
    t = min(t, ts[-1])

    def I(key):
        return float(np.interp(t, ts, d[key]))
    p = Pose()
    p.t = t
    p.q = (I('xp'), I('th'), I('ps'))
    p.org = {}
    for k in P.ORGAN_PARAMS:
        arr = d['organs'][k]
        p.org[k] = (float(np.interp(t, ts, arr[:, 0])), float(np.interp(t, ts, arr[:, 1])))
    p.brain_rot = float(np.interp(t, ts, d['organs']['brain_rot']))
    p.F_sb = I('F_sb')
    p.F_lap = I('F_lap')
    p.chest_defl = I('chest_defl')
    p.wheel_shift = I('wheel_shift')
    p.knee_shift = I('knee_shift')
    p.foot_shift = I('foot_shift')
    p.deform = I('crush')
    p.pos = I('pos')
    p.A = I('A')
    p.head_exc = I('head_exc')
    p.F_hard = I('F_hard')
    p.F_bag = I('F_bag_h') + I('F_bag_c')
    p.bag = P.airbag_state(t, d['t_deploy'], p.wheel_shift)
    return p


# ------------------------------------------------------------------ rig
SHOULDER = (0.035, 0.455)
GRIP = (0.383, 0.462)
THIGH, SHANK = 0.44, 0.45
UPPER_ARM, FORE_ARM = 0.30, 0.30


def ik(a, b, l1, l2, up=True):
    dx, dz = b[0] - a[0], b[1] - a[1]
    d = math.hypot(dx, dz)
    d = min(max(d, 1e-4), l1 + l2 - 1e-4)
    base = math.atan2(dz, dx)
    cosA = clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1)
    ang = base + (math.acos(cosA) if up else -math.acos(cosA))
    return (a[0] + l1 * math.cos(ang), a[1] + l1 * math.sin(ang))


class Rig:
    def __init__(self, pose):
        self.p = pose
        xp, th, ps = pose.q
        self.xp, self.th, self.ps = xp, th, ps
        self.st, self.ct = math.sin(th), math.cos(th)
        self.sp, self.cp = math.sin(ps), math.cos(ps)
        self.t1 = self.T(0.0, P.L_T, defl=False)
        self.hip = (xp, 0.0)
        fs = min(pose.foot_shift, 0.20)
        self.ankle = (P.ANKLE0[0] - fs, P.ANKLE0[1] + 0.25 * fs)
        self.knee = ik(self.hip, self.ankle, THIGH, SHANK, up=True)
        self.shoulder = self.T(*SHOULDER, defl=False)
        self.grip = (GRIP[0] - pose.wheel_shift, GRIP[1])
        self.elbow = ik(self.shoulder, self.grip, UPPER_ARM, FORE_ARM, up=False)

    def T(self, u, v, defl=True):
        if defl and self.p.chest_defl > 0 and u > 0.10 and 0.18 < v < 0.50:
            w = smooth((u - 0.10) / 0.09) * math.sin(math.pi * clamp((v - 0.18) / 0.32))
            u -= self.p.chest_defl * w
        return (self.xp + v * self.st + u * self.ct, v * self.ct - u * self.st)

    def Hd(self, x, y):
        tx, tz = self.t1
        return (tx + x * self.cp + y * self.sp, tz - x * self.sp + y * self.cp)

    def Tl(self, pts, defl=True, off=(0.0, 0.0)):
        return [self.T(u + off[0], v + off[1], defl) for u, v in pts]

    def Hl(self, pts, off=(0.0, 0.0), rot=0.0, centre=(0.0, 0.0)):
        out = []
        c, s = math.cos(rot), math.sin(rot)
        for x, y in pts:
            if rot:
                dx, dy = x - centre[0], y - centre[1]
                x, y = centre[0] + dx * c - dy * s, centre[1] + dx * s + dy * c
            out.append(self.Hd(x + off[0], y + off[1]))
        return out


def capsule(a, b, wa, wb):
    dx, dz = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dz) + 1e-9
    nx, nz = -dz / L, dx / L
    pts = [(a[0] + nx * wa / 2, a[1] + nz * wa / 2), (b[0] + nx * wb / 2, b[1] + nz * wb / 2)]
    ang = math.atan2(dz, dx)
    for k in range(1, 6):
        t = ang + math.pi / 2 - math.pi * k / 6
        pts.append((b[0] + math.cos(t) * wb / 2, b[1] + math.sin(t) * wb / 2))
    pts += [(b[0] - nx * wb / 2, b[1] - nz * wb / 2), (a[0] - nx * wa / 2, a[1] - nz * wa / 2)]
    for k in range(1, 6):
        t = ang - math.pi / 2 - math.pi * k / 6
        pts.append((a[0] + math.cos(t) * wa / 2, a[1] + math.sin(t) * wa / 2))
    return pts


def frame_pts(origin, angle, pts):
    c, s = math.cos(angle), math.sin(angle)
    return [(origin[0] + x * c - z * s, origin[1] + x * s + z * c) for x, z in pts]


# ------------------------------------------------------------------ shapes
TORSO = [(-0.045, 0.548), (-0.085, 0.47), (-0.105, 0.39), (-0.10, 0.30), (-0.086, 0.21),
         (-0.079, 0.14), (-0.098, 0.07), (-0.128, 0.01), (-0.135, -0.05), (-0.10, -0.095),
         (-0.02, -0.11), (0.10, -0.075), (0.138, -0.02), (0.166, 0.05), (0.185, 0.13),
         (0.192, 0.22), (0.20, 0.30), (0.202, 0.38), (0.188, 0.45), (0.152, 0.505),
         (0.10, 0.535), (0.03, 0.552)]

HEAD_SKIN = [(-0.055, 0.112), (-0.086, 0.15), (-0.108, 0.20), (-0.104, 0.252), (-0.081, 0.297),
             (-0.036, 0.326), (0.02, 0.334), (0.066, 0.318), (0.097, 0.286), (0.112, 0.25),
             (0.117, 0.226), (0.110, 0.212), (0.123, 0.192), (0.139, 0.170), (0.134, 0.159),
             (0.122, 0.155), (0.124, 0.143), (0.118, 0.133), (0.122, 0.124), (0.112, 0.112),
             (0.117, 0.097), (0.108, 0.082), (0.085, 0.073), (0.055, 0.072), (0.02, 0.085)]

HAIR = [(-0.094, 0.135), (-0.113, 0.18), (-0.113, 0.246), (-0.091, 0.302), (-0.046, 0.337),
        (0.015, 0.349), (0.069, 0.331), (0.104, 0.293), (0.113, 0.268), (0.09, 0.283),
        (0.05, 0.29), (0.02, 0.272), (0.006, 0.236), (-0.006, 0.214), (-0.026, 0.238),
        (-0.056, 0.234), (-0.071, 0.20), (-0.076, 0.16)]

SKULL = [(-0.066, 0.142), (-0.093, 0.20), (-0.088, 0.262), (-0.05, 0.306), (0.018, 0.320),
         (0.066, 0.302), (0.095, 0.262), (0.104, 0.226), (0.099, 0.210), (0.114, 0.182),
         (0.104, 0.166), (0.108, 0.146), (0.07, 0.140), (0.03, 0.150), (-0.002, 0.160),
         (-0.03, 0.150)]
CRANIAL = [(-0.078, 0.18), (-0.081, 0.24), (-0.058, 0.288), (0.0, 0.305), (0.058, 0.29),
           (0.086, 0.257), (0.092, 0.228), (0.06, 0.205), (0.03, 0.19), (0.0, 0.17),
           (-0.04, 0.162), (-0.065, 0.165)]
MANDIBLE = [(0.103, 0.138), (0.108, 0.098), (0.098, 0.083), (0.06, 0.086), (0.02, 0.094),
            (0.004, 0.108), (-0.002, 0.15), (0.008, 0.172), (0.016, 0.15), (0.02, 0.112),
            (0.06, 0.102), (0.094, 0.104), (0.096, 0.135)]
BRAIN = [(0.084, 0.236), (0.074, 0.268), (0.04, 0.293), (-0.01, 0.298), (-0.055, 0.282),
         (-0.076, 0.245), (-0.072, 0.205), (-0.045, 0.192), (-0.01, 0.200), (0.025, 0.188),
         (0.05, 0.195), (0.07, 0.212)]
CEREBELLUM = [(-0.066, 0.196), (-0.04, 0.188), (-0.03, 0.172), (-0.05, 0.164), (-0.07, 0.172)]
BRAIN_C = (0.0, 0.24)

LUNG = [(0.06, 0.505), (0.0, 0.49), (-0.055, 0.45), (-0.075, 0.38), (-0.075, 0.30),
        (-0.058, 0.252), (0.0, 0.272), (0.06, 0.285), (0.12, 0.295), (0.158, 0.34),
        (0.162, 0.40), (0.14, 0.46), (0.10, 0.50)]
HEART = [(0.075, 0.395), (0.112, 0.408), (0.148, 0.39), (0.166, 0.355), (0.158, 0.318),
         (0.128, 0.292), (0.10, 0.30), (0.074, 0.325), (0.062, 0.362)]
LIVER = [(0.0, 0.262), (0.05, 0.286), (0.11, 0.29), (0.17, 0.272), (0.188, 0.235),
         (0.172, 0.20), (0.12, 0.178), (0.06, 0.185), (0.012, 0.21), (-0.01, 0.24)]
STOMACH = [(0.06, 0.25), (0.12, 0.255), (0.16, 0.225), (0.155, 0.185), (0.12, 0.17),
           (0.085, 0.19), (0.065, 0.22)]
BOWEL = [(0.02, 0.17), (0.09, 0.172), (0.15, 0.16), (0.172, 0.11), (0.16, 0.04),
         (0.12, 0.0), (0.05, 0.0), (0.0, 0.04), (-0.02, 0.10)]
KIDNEY = [(-0.045, 0.27), (-0.025, 0.262), (-0.022, 0.23), (-0.03, 0.21), (-0.05, 0.198),
          (-0.068, 0.21), (-0.07, 0.245)]
SPINE = [(-0.085, 0.03), (-0.062, 0.075), (-0.048, 0.115), (-0.042, 0.155), (-0.045, 0.195),
         (-0.052, 0.232), (-0.058, 0.268), (-0.062, 0.302), (-0.064, 0.335), (-0.062, 0.368),
         (-0.057, 0.40), (-0.048, 0.432), (-0.036, 0.462), (-0.022, 0.49), (-0.005, 0.515)]
PELVIS = [(-0.09, 0.105), (-0.03, 0.152), (0.045, 0.125), (0.075, 0.09), (0.06, 0.045),
          (0.042, 0.012), (0.085, -0.03), (0.098, -0.065), (0.06, -0.08), (0.02, -0.06),
          (-0.035, -0.085), (-0.055, -0.05), (-0.04, -0.01), (-0.068, 0.03), (-0.095, 0.06)]
SACRUM = [(-0.07, 0.065), (-0.095, 0.03), (-0.112, -0.02), (-0.118, -0.05), (-0.108, -0.04),
          (-0.09, 0.0), (-0.075, 0.03)]
STERNUM = [(0.142, 0.488), (0.158, 0.492), (0.172, 0.40), (0.18, 0.31), (0.176, 0.292),
           (0.164, 0.31), (0.155, 0.40), (0.14, 0.47)]
SCAPULA = [(-0.072, 0.505), (-0.03, 0.49), (-0.06, 0.43), (-0.095, 0.37), (-0.105, 0.42),
           (-0.098, 0.48)]


def rib_curves(rig, xray_defl=True):
    """Side-view rib arcs: posterior end high at the spine, sloping down to
    the sternum (true ribs) or the costal margin (false ribs)."""
    ribs = []
    for i in range(10):
        sv = 0.500 - i * 0.0235
        su = -0.064 + 0.003 * abs(i - 5)
        if i < 7:
            ev = 0.455 - i * 0.026
            eu = 0.150 + i * 0.004
        else:
            ev = 0.272 - (i - 7) * 0.024
            eu = 0.168 - (i - 7) * 0.022
        mu = su + (eu - su) * 0.35
        mv = sv + 0.012
        pts = []
        for k in range(13):
            t = k / 12
            u = (1 - t) ** 2 * su + 2 * (1 - t) * t * mu + t * t * eu
            v = (1 - t) ** 2 * sv + 2 * (1 - t) * t * mv + t * t * ev
            pts.append(rig.T(u, v, xray_defl))
        ribs.append(pts)
    return ribs


# ------------------------------------------------------------------ palette
SKIN = hexc('#d9a283')
SKIN_D = hexc('#a9725a')
HAIRC = hexc('#2e2119')
SHIRT = hexc('#4c6a8c')
SHIRT_D = hexc('#2f4560')
JEANS = hexc('#2f3d58')
JEANS_D = hexc('#1d2638')
SHOE = hexc('#262220')
BONE = (0.93, 0.92, 0.86)
BONE_X = (0.86, 0.93, 1.0)


def fill_grad(ctx, a, b, c1, c2, alpha=1.0):
    g = cairo.LinearGradient(a[0], a[1], b[0], b[1])
    g.add_color_stop_rgba(0, *c1, alpha)
    g.add_color_stop_rgba(1, *c2, alpha)
    ctx.set_source(g)


def outline(ctx, col, w, a=1.0):
    ctx.set_source_rgba(*col, a)
    ctx.set_line_width(w)
    ctx.stroke()


# ------------------------------------------------------------------ cabin
def seat_shapes():
    r0 = Rig(rest_pose())
    back = r0.Tl([(-0.115, -0.05), (-0.098, 0.10), (-0.112, 0.30), (-0.112, 0.50), (-0.098, 0.615),
                  (-0.15, 0.655), (-0.245, 0.64), (-0.262, 0.30), (-0.245, -0.03)], defl=False)
    hb = r0.Hd(-0.108, 0.215)
    head_rest = [(hb[0] - 0.035, hb[1] - 0.085), (hb[0] - 0.02, hb[1] + 0.06), (hb[0] - 0.06, hb[1] + 0.10),
                 (hb[0] - 0.14, hb[1] + 0.085), (hb[0] - 0.145, hb[1] - 0.07), (hb[0] - 0.10, hb[1] - 0.10)]
    cushion = [(-0.33, -0.095), (0.0, -0.105), (0.25, -0.075), (0.355, -0.05), (0.375, -0.10),
               (0.33, -0.18), (-0.20, -0.23), (-0.31, -0.19)]
    return back, head_rest, cushion, hb


SEAT_BACK, HEAD_REST, CUSHION, HEAD_BACK0 = seat_shapes()
D_RING = (-0.30, 0.655)
LAP_ANCHOR = (-0.19, -0.13)


def draw_seat(ctx, xray=False, alpha=1.0):
    if xray:
        for shape in (CUSHION, SEAT_BACK, HEAD_REST):
            catmull(ctx, shape, tension=0.7)
            ctx.set_source_rgba(0.5, 0.75, 1.0, 0.05 * alpha)
            ctx.fill_preserve()
            outline(ctx, (0.5, 0.75, 1.0), 0.0025, 0.35 * alpha)
        return
    # headrest posts
    ctx.set_source_rgba(0.55, 0.57, 0.6, alpha)
    ctx.set_line_width(0.012)
    for dx in (-0.07, -0.10):
        ctx.move_to(HEAD_BACK0[0] + dx, HEAD_BACK0[1] - 0.09)
        ctx.line_to(HEAD_BACK0[0] + dx - 0.02, HEAD_BACK0[1] - 0.17)
    ctx.stroke()
    for shape, c1, c2 in ((CUSHION, hexc('#3a3d44'), hexc('#1c1e22')),
                          (SEAT_BACK, hexc('#3d4048'), hexc('#1d1f24')),
                          (HEAD_REST, hexc('#43464e'), hexc('#202227'))):
        catmull(ctx, shape, tension=0.7)
        xs = [p[0] for p in shape]
        zs = [p[1] for p in shape]
        fill_grad(ctx, (min(xs), max(zs)), (max(xs), min(zs)), c1, c2, alpha)
        ctx.fill_preserve()
        outline(ctx, (0.08, 0.08, 0.1), 0.003, alpha)
    # stitching
    ctx.set_source_rgba(0.55, 0.55, 0.58, 0.35 * alpha)
    ctx.set_line_width(0.0015)
    ctx.set_dash([0.008, 0.006])
    r0 = Rig(rest_pose())
    for v in (0.12, 0.30, 0.48):
        a = r0.T(-0.12, v, False)
        b = r0.T(-0.235, v, False)
        ctx.move_to(*a)
        ctx.line_to(*b)
    ctx.stroke()
    ctx.set_dash([])


def wheel_pts(shift):
    (bx, bz), (tx, tz) = P.WHEEL_BOTTOM, P.WHEEL_TOP
    return (bx - shift, bz), (tx - shift, tz), (P.WHEEL_HUB[0] - shift, P.WHEEL_HUB[1])


def draw_dash_and_floor(ctx, pose, xray=False, alpha=1.0):
    ws, ks, fs = pose.wheel_shift, pose.knee_shift, pose.foot_shift
    dash = [(0.50, 0.475), (0.70, 0.49), (0.93, 0.485), (1.05, 0.40), (1.08, 0.10), (1.0, -0.10),
            (0.72 - ks * 0.8, -0.09), (0.61 - ks, -0.02), (0.615 - ks, 0.15), (0.57 - ws * 0.8, 0.27),
            (0.535 - ws * 0.6, 0.40)]
    floor = [(-1.2, -0.30), (0.80 - fs, -0.30), (0.98 - fs, 0.0), (1.10 - fs * 0.6, 0.05),
             (1.10, -0.40), (-1.2, -0.40)]
    if xray:
        for shp in (dash, floor):
            poly(ctx, shp)
            ctx.set_source_rgba(0.5, 0.75, 1.0, 0.04 * alpha)
            ctx.fill_preserve()
            outline(ctx, (0.5, 0.75, 1.0), 0.0025, 0.3 * alpha)
        return
    poly(ctx, floor)
    fill_grad(ctx, (0, -0.3), (0, -0.4), hexc('#2a2c31'), hexc('#121316'), alpha)
    ctx.fill()
    catmull(ctx, dash, tension=0.5)
    fill_grad(ctx, (0.5, 0.49), (1.0, -0.1), hexc('#3b3e45'), hexc('#17181b'), alpha)
    ctx.fill_preserve()
    outline(ctx, (0.06, 0.06, 0.07), 0.003, alpha)
    # instrument hood highlight
    ctx.move_to(0.50, 0.475)
    ctx.curve_to(0.60, 0.50, 0.80, 0.495, 0.93, 0.485)
    outline(ctx, (0.6, 0.62, 0.68), 0.004, 0.5 * alpha)
    # pedal
    ped = (0.80 - fs, -0.16 + fs * 0.3)
    ctx.move_to(0.93 - fs * 0.7, 0.18)
    ctx.line_to(*ped)
    outline(ctx, (0.25, 0.26, 0.28), 0.014, alpha)
    ctx.save()
    ctx.translate(*ped)
    ctx.rotate(math.radians(62))
    ctx.rectangle(-0.045, -0.012, 0.09, 0.024)
    ctx.restore()
    ctx.set_source_rgba(0.15, 0.15, 0.16, alpha)
    ctx.fill()


def draw_wheel(ctx, pose, xray=False, alpha=1.0, part='all'):
    b, t, hub = wheel_pts(pose.wheel_shift)
    if part in ('all', 'column'):
        col_end = (0.74 - pose.wheel_shift * 0.4, 0.17)
        ctx.move_to(*hub)
        ctx.line_to(*col_end)
        if xray:
            outline(ctx, (0.5, 0.75, 1.0), 0.06, 0.12 * alpha)
        else:
            ctx.set_line_cap(cairo.LINE_CAP_ROUND)
            outline(ctx, (0.16, 0.17, 0.19), 0.075, alpha)
            ctx.set_line_cap(cairo.LINE_CAP_BUTT)
    if part in ('all', 'rim'):
        mid = ((b[0] + t[0]) / 2, (b[1] + t[1]) / 2)
        ang = math.atan2(t[1] - b[1], t[0] - b[0])
        L = math.hypot(t[0] - b[0], t[1] - b[1])
        ellipse(ctx, mid[0], mid[1], L / 2, 0.035, ang)
        if xray:
            outline(ctx, (0.6, 0.8, 1.0), 0.010, 0.45 * alpha)
        else:
            outline(ctx, (0.07, 0.07, 0.08), 0.030, alpha)
            ellipse(ctx, mid[0], mid[1], L / 2, 0.035, ang)
            outline(ctx, (0.35, 0.36, 0.40), 0.006, 0.6 * alpha)
        # hub / airbag module
        ctx.save()
        ctx.translate(*hub)
        ctx.rotate(ang - math.pi / 2)
        ctx.rectangle(-0.035, -0.055, 0.03, 0.11)
        ctx.restore()
        if xray:
            outline(ctx, (0.6, 0.8, 1.0), 0.004, 0.4 * alpha)
        else:
            ctx.set_source_rgba(0.13, 0.13, 0.15, alpha)
            ctx.fill()


def draw_cabin_shell(ctx, pose, xray=False, alpha=1.0):
    """Far-side door / window, roof, pillars, windshield (behind driver)."""
    ws = pose.wheel_shift
    roof = [(-1.25, 0.905), (0.20 - ws * 0.3, 0.885), (0.24 - ws * 0.3, 0.95), (-1.25, 0.97)]
    windshield = [(0.21 - ws * 0.3, 0.885), (0.95 - ws * 0.2, 0.48)]
    if xray:
        poly(ctx, roof)
        outline(ctx, (0.5, 0.75, 1.0), 0.0025, 0.3 * alpha)
        ctx.move_to(*windshield[0])
        ctx.line_to(*windshield[1])
        outline(ctx, (0.5, 0.75, 1.0), 0.004, 0.3 * alpha)
        return
    # far door panel
    door = [(-0.36, -0.12), (0.80, -0.12), (0.85, 0.30), (0.60, 0.42), (-0.36, 0.43)]
    poly(ctx, door)
    fill_grad(ctx, (0, 0.43), (0, -0.12), hexc('#2c2f35'), hexc('#18191c'), alpha)
    ctx.fill()
    # arm rest + handle
    ctx.move_to(-0.30, 0.17)
    ctx.line_to(0.35, 0.17)
    outline(ctx, (0.12, 0.12, 0.14), 0.035, alpha)
    ctx.move_to(0.40, 0.30)
    ctx.line_to(0.52, 0.30)
    outline(ctx, (0.45, 0.46, 0.5), 0.012, alpha)
    # far window (lab visible through it)
    win = [(-0.30, 0.44), (0.62, 0.44), (0.20 - ws * 0.3, 0.86), (-0.30, 0.87)]
    poly(ctx, win)
    fill_grad(ctx, (0, 0.87), (0, 0.44), hexc('#24313f'), hexc('#121820'), alpha)
    ctx.fill()
    # a few soft lab lights seen through the far window
    for x in (-0.15, 0.25):
        g = cairo.RadialGradient(x, 0.80, 0, x, 0.80, 0.12)
        g.add_color_stop_rgba(0, 0.9, 0.95, 1.0, 0.25 * alpha)
        g.add_color_stop_rgba(1, 0.9, 0.95, 1.0, 0)
        ctx.set_source(g)
        poly(ctx, win)
        ctx.fill()
    # rear compartment behind B-pillar
    poly(ctx, [(-1.25, -0.12), (-0.36, -0.12), (-0.36, 0.90), (-1.25, 0.90)])
    fill_grad(ctx, (-0.4, 0.9), (-1.2, -0.1), hexc('#1d1f24'), hexc('#0f1013'), alpha)
    ctx.fill()
    # roof + headliner
    poly(ctx, roof)
    fill_grad(ctx, (0, 0.97), (0, 0.885), hexc('#50535a'), hexc('#2a2c31'), alpha)
    ctx.fill()
    # windshield glass
    ctx.move_to(*windshield[0])
    ctx.line_to(*windshield[1])
    outline(ctx, (0.55, 0.75, 0.85), 0.012, 0.35 * alpha)
    # B-pillar (far side)
    poly(ctx, [(-0.36, -0.12), (-0.29, -0.12), (-0.29, 0.89), (-0.36, 0.89)])
    fill_grad(ctx, (-0.36, 0), (-0.29, 0), hexc('#34363c'), hexc('#24262a'), alpha)
    ctx.fill()


def draw_cut_frame(ctx, pose, alpha=1.0):
    """Near-side door opening edges (door removed for visibility)."""
    ws = pose.wheel_shift
    ctx.save()
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    pts = [(-0.95, -0.30), (0.86 - pose.foot_shift * 0.5, -0.30), (0.96 - ws * 0.2, 0.46),
           (0.24 - ws * 0.3, 0.915), (-0.95, 0.93)]
    poly(ctx, pts, closed=False)
    outline(ctx, (0.75, 0.78, 0.82), 0.012, 0.55 * alpha)
    # sill
    poly(ctx, [(-1.25, -0.30), (0.86 - pose.foot_shift * 0.5, -0.30), (0.86 - pose.foot_shift * 0.5, -0.38), (-1.25, -0.38)])
    fill_grad(ctx, (0, -0.30), (0, -0.38), hexc('#8b9099'), hexc('#4b4f56'), alpha)
    ctx.fill()
    ctx.restore()


# ------------------------------------------------------------------ airbag
def body_front_profile(rig):
    pts = rig.Hl(HEAD_SKIN) + rig.Tl(TORSO)
    a = rig.Hd(0.06, 0.075)
    b = rig.T(0.10, 0.535)
    pts += [(lerp(a[0], b[0], s), lerp(a[1], b[1], s)) for s in np.linspace(0, 1, 6)]
    pts = np.array(pts)
    zs = np.linspace(-0.2, 1.0, 121)
    front = np.full_like(zs, -9.0)
    for i in range(len(pts)):
        p1 = pts[i]
        p2 = pts[(i + 1) % len(pts)]
        for s in np.linspace(0, 1, 6):
            x = p1[0] + (p2[0] - p1[0]) * s
            z = p1[1] + (p2[1] - p1[1]) * s
            k = int(round((z + 0.2) / 0.01))
            if 0 <= k < len(zs):
                front[k] = max(front[k], x)
    # fill gaps
    for k in range(1, len(front) - 1):
        if front[k] < -5:
            front[k] = max(front[k - 1], front[k + 1])
    return zs, front


def airbag_path_pts(pose, rig, n=40):
    if pose.bag is None:
        return None
    cx, cz, rx, rz, vent, f = pose.bag
    zs, front = body_front_profile(rig)
    pts = []
    wob = 0.0 if vent >= 0.999 else (1 - vent) * 0.03
    for k in range(n):
        a = 2 * math.pi * k / n
        r = 1.0 + wob * math.sin(5 * a + 1.3) + (0.04 * (1 - f) * math.sin(3 * a))
        x = cx + rx * r * math.cos(a)
        z = cz + rz * r * math.sin(a) * (0.92 + 0.08 * math.cos(a))
        if x < cx:
            fx = np.interp(z, zs, front)
            lim = cx - 0.42 * rx * abs(math.cos(a))
            if fx > -5 and x < fx + 0.004:
                x = min(fx + 0.004, lim)
        pts.append((x, z))
    return pts


def draw_airbag(ctx, pose, rig, xray=False, alpha=1.0):
    pts = airbag_path_pts(pose, rig)
    if pts is None:
        return
    cx, cz, rx, rz, vent, f = pose.bag
    catmull(ctx, pts, tension=0.9)
    if xray:
        ctx.set_source_rgba(0.95, 0.97, 1.0, 0.10 * alpha)
        ctx.fill_preserve()
        outline(ctx, (0.95, 0.97, 1.0), 0.003, 0.55 * alpha)
        return
    g = cairo.RadialGradient(cx + rx * 0.3, cz + rz * 0.35, 0.01, cx, cz, max(rx, rz) * 1.1)
    g.add_color_stop_rgba(0, 0.97, 0.97, 0.95, alpha)
    g.add_color_stop_rgba(0.7, 0.86, 0.86, 0.84, alpha)
    g.add_color_stop_rgba(1, 0.66, 0.67, 0.66, alpha)
    ctx.set_source(g)
    ctx.fill_preserve()
    outline(ctx, (0.55, 0.56, 0.56), 0.003, alpha)
    # seam + folds
    ctx.save()
    catmull(ctx, pts, tension=0.9)
    ctx.clip()
    ctx.set_source_rgba(0.5, 0.5, 0.5, 0.35 * alpha)
    ctx.set_line_width(0.002)
    ellipse(ctx, cx + rx * 0.1, cz, rx * 0.55, rz * 0.6)
    ctx.stroke()
    for k in range(4):
        y = cz - rz * 0.6 + k * rz * 0.4
        ctx.move_to(cx - rx, y)
        ctx.curve_to(cx - rx * 0.3, y + 0.02 * (1 - vent + 0.3), cx + rx * 0.3, y - 0.015, cx + rx, y + 0.01)
    ctx.set_source_rgba(0.45, 0.45, 0.45, (0.10 + 0.25 * (1 - vent)) * alpha)
    ctx.stroke()
    ctx.restore()


# ------------------------------------------------------------------ belts
def shoulder_belt_pts(rig):
    return [D_RING, rig.T(-0.03, 0.548, False), rig.T(0.08, 0.53), rig.T(0.165, 0.465),
            rig.T(0.203, 0.37), rig.T(0.20, 0.27), rig.T(0.182, 0.16), rig.T(0.13, 0.05),
            rig.T(0.07, -0.01, False)]


def lap_belt_pts(rig):
    return [LAP_ANCHOR, rig.T(-0.06, -0.075, False), rig.T(0.03, -0.065, False),
            rig.T(0.105, -0.045, False), rig.T(0.142, -0.015, False)]


def belt_color(F, xray):
    k = clamp(F / 5000.0)
    if xray:
        return lerpc((0.55, 0.65, 0.75), (1.0, 0.45, 0.15), k), 0.45 + 0.5 * k
    return lerpc((0.22, 0.23, 0.25), (0.22, 0.23, 0.25), k), 1.0


def draw_belts(ctx, pose, rig, xray=False, alpha=1.0):
    for pts, F in ((lap_belt_pts(rig), pose.F_lap), (shoulder_belt_pts(rig), pose.F_sb)):
        col, a = belt_color(F, xray)
        ctx.set_line_join(cairo.LINE_JOIN_ROUND)
        ctx.set_line_cap(cairo.LINE_CAP_ROUND)
        catmull(ctx, pts, closed=False, tension=0.8)
        if xray:
            k = clamp(F / 5000.0)
            for w, aa in ((0.075, 0.08 * k), (0.06, 0.12 * k)):
                ctx.set_source_rgba(*col, aa * alpha)
                ctx.set_line_width(w)
                ctx.stroke_preserve()
            outline(ctx, col, 0.044, a * 0.55 * alpha)
        else:
            ctx.set_source_rgba(0.10, 0.10, 0.11, alpha)
            ctx.set_line_width(0.044)
            ctx.stroke_preserve()
            outline(ctx, col, 0.037, alpha)
            catmull(ctx, pts, closed=False, tension=0.8)
            ctx.set_source_rgba(0.42, 0.43, 0.46, 0.5 * alpha)
            ctx.set_line_width(0.004)
            ctx.stroke()
        ctx.set_line_cap(cairo.LINE_CAP_BUTT)
    if not xray:
        # D-ring + buckle
        ctx.rectangle(D_RING[0] - 0.03, D_RING[1] - 0.012, 0.06, 0.03)
        ctx.set_source_rgba(0.55, 0.56, 0.6, alpha)
        ctx.fill()
        bk = rig.T(0.09, -0.005, False)
        ctx.rectangle(bk[0] - 0.025, bk[1] - 0.015, 0.05, 0.035)
        ctx.set_source_rgba(0.7, 0.71, 0.74, alpha)
        ctx.fill()


# ------------------------------------------------------------------ clothed
def head_shapes(rig):
    return rig.Hl(HEAD_SKIN)


def neck_shape(rig):
    a1 = rig.Hd(0.065, 0.078)
    a2 = rig.Hd(-0.058, 0.12)
    b2 = rig.T(-0.045, 0.548, False)
    b1 = rig.T(0.10, 0.535)
    m1 = ((a1[0] + b1[0]) / 2 + 0.005, (a1[1] + b1[1]) / 2)
    m2 = ((a2[0] + b2[0]) / 2 - 0.004, (a2[1] + b2[1]) / 2)
    return [a1, m1, b1, b2, m2, a2]


def arm_shapes(rig, far=False):
    sh, el, gr = rig.shoulder, rig.elbow, rig.grip
    off = (0.0, 0.0)
    upper = capsule(sh, el, 0.105, 0.082)
    fore = capsule(el, gr, 0.078, 0.058)
    ang = math.atan2(gr[1] - el[1], gr[0] - el[0])
    hand = frame_pts(gr, ang, [(-0.03, -0.028), (0.03, -0.032), (0.065, -0.02), (0.075, 0.0),
                               (0.06, 0.025), (0.02, 0.03), (-0.03, 0.026)])
    return upper, fore, hand


def leg_shapes(rig):
    hip = (rig.hip[0] - 0.015, rig.hip[1] - 0.025)
    thigh = capsule(hip, rig.knee, 0.175, 0.118)
    shank = capsule(rig.knee, rig.ankle, 0.112, 0.072)
    fang = math.radians(28 + 60 * min(rig.p.foot_shift, 0.25))
    shoe = frame_pts(rig.ankle, fang, [(-0.06, 0.035), (-0.075, -0.02), (-0.055, -0.07),
                                       (0.17, -0.06), (0.205, -0.04), (0.19, -0.01),
                                       (0.10, 0.02), (0.02, 0.045)])
    return thigh, shank, shoe


def draw_skin_shape(ctx, pts, c1, c2, a, b, alpha, tension=1.0, line=(0.2, 0.12, 0.08), lw=0.0025):
    catmull(ctx, pts, tension=tension)
    fill_grad(ctx, a, b, c1, c2, alpha)
    ctx.fill_preserve()
    outline(ctx, line, lw, 0.6 * alpha)


def draw_driver_clothed(ctx, pose, rig, alpha=1.0, layer='body'):
    """layer: 'far' (far limbs), 'body' (torso/head/near leg), 'arm' (near arm)."""
    if layer == 'far':
        thigh, shank, shoe = leg_shapes(rig)
        off = lambda pts: [(x + 0.03, z + 0.01) for x, z in pts]
        for shp, c in ((off(shank), JEANS_D), (off(thigh), JEANS_D), (off(shoe), (0.08, 0.07, 0.07))):
            catmull(ctx, shp, tension=0.8)
            ctx.set_source_rgba(*c, alpha)
            ctx.fill()
        upper, fore, hand = arm_shapes(rig)
        for shp, c in ((off(upper), SHIRT_D), (off(fore), SHIRT_D), (off(hand), SKIN_D)):
            catmull(ctx, shp, tension=0.8)
            ctx.set_source_rgba(*c, alpha)
            ctx.fill()
        return
    if layer == 'body':
        # neck
        catmull(ctx, neck_shape(rig), tension=0.6)
        ctx.set_source_rgba(*SKIN_D, alpha)
        ctx.fill()
        # torso (shirt)
        tor = rig.Tl(TORSO)
        a = rig.T(-0.1, 0.5)
        b = rig.T(0.2, 0.0)
        catmull(ctx, tor, tension=0.9)
        fill_grad(ctx, a, b, SHIRT, SHIRT_D, alpha)
        ctx.fill_preserve()
        outline(ctx, (0.1, 0.14, 0.2), 0.003, alpha)
        # shirt folds
        ctx.set_source_rgba(0.12, 0.18, 0.26, 0.45 * alpha)
        ctx.set_line_width(0.003)
        for (u1, v1, u2, v2) in ((0.05, 0.12, 0.17, 0.10), (0.03, 0.22, 0.16, 0.25), (-0.06, 0.30, 0.02, 0.36)):
            p1, p2 = rig.T(u1, v1), rig.T(u2, v2)
            ctx.move_to(*p1)
            ctx.curve_to(p1[0] + 0.03, p1[1] + 0.01, p2[0] - 0.03, p2[1] - 0.01, *p2)
        ctx.stroke()
        # collar
        col = [rig.T(-0.05, 0.53, False), rig.T(0.02, 0.575, False), rig.T(0.11, 0.55),
               rig.T(0.13, 0.515), rig.T(0.06, 0.53), rig.T(-0.02, 0.515, False)]
        catmull(ctx, col, tension=0.7)
        ctx.set_source_rgba(*lerpc(SHIRT, (1, 1, 1), 0.1), alpha)
        ctx.fill_preserve()
        outline(ctx, (0.1, 0.14, 0.2), 0.002, alpha)
        # head
        hs = rig.Hl(HEAD_SKIN)
        draw_skin_shape(ctx, hs, SKIN, SKIN_D, rig.Hd(0.1, 0.3), rig.Hd(-0.1, 0.1), alpha)
        # ear
        e = rig.Hd(-0.018, 0.196)
        ellipse(ctx, e[0], e[1], 0.017, 0.029, -rig.ps)
        ctx.set_source_rgba(*SKIN_D, alpha)
        ctx.fill_preserve()
        outline(ctx, (0.45, 0.28, 0.2), 0.002, alpha)
        # hair
        catmull(ctx, rig.Hl(HAIR), tension=0.8)
        fill_grad(ctx, rig.Hd(0.0, 0.35), rig.Hd(-0.1, 0.15), lerpc(HAIRC, (0.4, 0.3, 0.2), 0.3), HAIRC, alpha)
        ctx.fill()
        # face details
        eye = rig.Hd(0.099, 0.207)
        ellipse(ctx, eye[0], eye[1], 0.008, 0.0045, -rig.ps)
        ctx.set_source_rgba(0.95, 0.93, 0.9, alpha)
        ctx.fill()
        ellipse(ctx, eye[0] + 0.003 * math.cos(rig.ps), eye[1] - 0.003 * math.sin(rig.ps), 0.004, 0.0042, -rig.ps)
        ctx.set_source_rgba(0.18, 0.12, 0.08, alpha)
        ctx.fill()
        brow = rig.Hl([(0.082, 0.222), (0.097, 0.228), (0.112, 0.226)])
        catmull(ctx, brow, closed=False)
        outline(ctx, HAIRC, 0.004, alpha)
        lid = rig.Hl([(0.090, 0.212), (0.100, 0.214), (0.108, 0.210)])
        catmull(ctx, lid, closed=False)
        outline(ctx, (0.35, 0.2, 0.15), 0.0018, alpha)
        mouth = rig.Hl([(0.118, 0.133), (0.106, 0.132), (0.098, 0.134)])
        catmull(ctx, mouth, closed=False)
        outline(ctx, (0.45, 0.22, 0.2), 0.0022, alpha)
        n = rig.Hd(0.125, 0.161)
        ellipse(ctx, n[0], n[1], 0.006, 0.003, -rig.ps)
        ctx.set_source_rgba(0.42, 0.25, 0.2, 0.8 * alpha)
        ctx.fill()
        # near leg (thigh over torso bottom)
        thigh, shank, shoe = leg_shapes(rig)
        for shp, c1, c2 in ((shank, JEANS, JEANS_D), (thigh, JEANS, JEANS_D)):
            catmull(ctx, shp, tension=0.8)
            xs = [p[0] for p in shp]
            zs = [p[1] for p in shp]
            fill_grad(ctx, (min(xs), max(zs)), (max(xs), min(zs)), lerpc(c1, (1, 1, 1), 0.08), c2, alpha)
            ctx.fill_preserve()
            outline(ctx, (0.08, 0.1, 0.15), 0.0025, alpha)
        catmull(ctx, shoe, tension=0.7)
        ctx.set_source_rgba(*SHOE, alpha)
        ctx.fill_preserve()
        outline(ctx, (0.0, 0.0, 0.0), 0.002, alpha)
        return
    if layer == 'arm':
        upper, fore, hand = arm_shapes(rig)
        for shp in (upper, fore):
            catmull(ctx, shp, tension=0.8)
            xs = [p[0] for p in shp]
            zs = [p[1] for p in shp]
            fill_grad(ctx, (min(xs), max(zs)), (max(xs), min(zs)), lerpc(SHIRT, (1, 1, 1), 0.08), SHIRT_D, alpha)
            ctx.fill_preserve()
            outline(ctx, (0.1, 0.14, 0.2), 0.0025, alpha)
        # cuff
        el, gr = rig.elbow, rig.grip
        c = (lerp(el[0], gr[0], 0.86), lerp(el[1], gr[1], 0.86))
        ang = math.atan2(gr[1] - el[1], gr[0] - el[0])
        ctx.save()
        ctx.translate(*c)
        ctx.rotate(ang)
        ctx.rectangle(-0.012, -0.031, 0.024, 0.062)
        ctx.restore()
        ctx.set_source_rgba(*lerpc(SHIRT, (1, 1, 1), 0.15), alpha)
        ctx.fill()
        catmull(ctx, hand, tension=0.8)
        fill_grad(ctx, hand[0], hand[3], SKIN, SKIN_D, alpha)
        ctx.fill_preserve()
        outline(ctx, (0.3, 0.18, 0.12), 0.002, alpha)


# ------------------------------------------------------------------ x-ray
def silhouette_paths(ctx, rig):
    """Add all body part paths to ctx (for xray skin)."""
    shapes = [rig.Tl(TORSO), neck_shape(rig), rig.Hl(HEAD_SKIN)]
    thigh, shank, shoe = leg_shapes(rig)
    upper, fore, hand = arm_shapes(rig)
    shapes += [thigh, shank, shoe, upper, fore, hand]
    return shapes


def draw_skin_xray(ctx, rig, alpha=1.0, col=(0.45, 0.78, 1.0)):
    shapes = silhouette_paths(ctx, rig)
    ctx.push_group()
    for shp in shapes:
        catmull(ctx, shp, tension=0.85)
        ctx.set_source_rgba(*col, 1.0)
        ctx.set_line_width(0.010)
        ctx.stroke()
    for shp in shapes:
        catmull(ctx, shp, tension=0.85)
        ctx.set_source_rgba(0.06, 0.14, 0.24, 1.0)
        ctx.fill()
    ctx.pop_group_to_source()
    ctx.paint_with_alpha(0.55 * alpha)


def bone_fill(ctx, pts, alpha, xray=True, tension=0.8, lw=0.0025):
    catmull(ctx, pts, tension=tension)
    c = BONE_X if xray else BONE
    ctx.set_source_rgba(*c, 0.55 * alpha)
    ctx.fill_preserve()
    outline(ctx, (0.95, 0.98, 1.0), lw, 0.9 * alpha)


def bone_line(ctx, pts, width, alpha, closed=False):
    catmull(ctx, pts, closed=closed, tension=0.9)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_source_rgba(*BONE_X, 0.25 * alpha)
    ctx.set_line_width(width * 1.8)
    ctx.stroke_preserve()
    ctx.set_source_rgba(*BONE_X, 0.85 * alpha)
    ctx.set_line_width(width)
    ctx.stroke()
    ctx.set_line_cap(cairo.LINE_CAP_BUTT)


def long_bone(ctx, a, b, w, alpha, head_r=None):
    shp = capsule(a, b, w * 1.5, w * 1.5)
    # waist the shaft
    catmull(ctx, shp, tension=0.6)
    ctx.set_source_rgba(*BONE_X, 0.50 * alpha)
    ctx.fill_preserve()
    outline(ctx, (0.95, 0.98, 1.0), 0.0022, 0.9 * alpha)
    for p, r in ((a, w * 1.25), (b, w * 1.25)):
        ellipse(ctx, p[0], p[1], r, r)
        ctx.set_source_rgba(*BONE_X, 0.45 * alpha)
        ctx.fill_preserve()
        outline(ctx, (0.95, 0.98, 1.0), 0.002, 0.8 * alpha)
    # medullary line
    ctx.move_to(lerp(a[0], b[0], 0.15), lerp(a[1], b[1], 0.15))
    ctx.line_to(lerp(a[0], b[0], 0.85), lerp(a[1], b[1], 0.85))
    outline(ctx, (0.6, 0.75, 0.9), w * 0.35, 0.35 * alpha)


def organ(ctx, pts, col, alpha, glow=True, lw=0.0025):
    catmull(ctx, pts, tension=0.9)
    if glow:
        ctx.set_source_rgba(*col, 0.12 * alpha)
        ctx.set_line_width(0.012)
        ctx.stroke_preserve()
    ctx.set_source_rgba(*col, 0.62 * alpha)
    ctx.fill_preserve()
    outline(ctx, lerpc(col, (1, 1, 1), 0.35), lw, 0.95 * alpha)


ORG_COL = {
    'brain': (0.98, 0.62, 0.70),
    'heart': (0.95, 0.20, 0.28),
    'lungs': (0.98, 0.55, 0.58),
    'liver': (0.72, 0.20, 0.18),
    'stomach': (0.98, 0.62, 0.42),
    'bowel': (0.95, 0.70, 0.50),
    'kidney': (0.80, 0.30, 0.28),
    'aorta': (0.92, 0.18, 0.25),
    'cord': (1.0, 0.86, 0.35),
}


def disp_local(pose, name):
    return pose.org.get(name, (0.0, 0.0))


def organ_local(rig, pts, d, rot=0.0, pivot=(0.0, 0.0)):
    c, s = math.cos(rot), math.sin(rot)
    out = []
    for u, v in pts:
        if rot:
            du, dv = u - pivot[0], v - pivot[1]
            u, v = pivot[0] + du * c - dv * s, pivot[1] + du * s + dv * c
        out.append(rig.T(u + d[0], v + d[1], True))
    return out


def anchor_points(rig, pose):
    """World positions used for labels."""
    b = disp_local(pose, 'brain')
    return {
        'brain': rig.Hd(0.01 + b[0], 0.265 + b[1]),
        'skull': rig.Hd(0.05, 0.31),
        'neck': rig.Hd(-0.02, 0.06),
        'heart': rig.T(0.13 + disp_local(pose, 'heart')[0], 0.36 + disp_local(pose, 'heart')[1]),
        'lungs': rig.T(0.02 + disp_local(pose, 'lungs')[0], 0.44 + disp_local(pose, 'lungs')[1]),
        'liver': rig.T(0.15 + disp_local(pose, 'liver')[0], 0.215 + disp_local(pose, 'liver')[1]),
        'ribs': rig.T(0.17, 0.42),
        'pelvis': rig.T(0.05, 0.10),
        'belt': rig.T(0.20, 0.30),
        'bowel': rig.T(0.12 + disp_local(pose, 'bowel')[0], 0.08 + disp_local(pose, 'bowel')[1]),
    }


def draw_skeleton_and_organs(ctx, pose, rig, alpha=1.0, detail=True):
    a = alpha
    # --- spine (lumbar/thoracic) + cord
    spine = [rig.T(u, v, False) for u, v in SPINE]
    catmull(ctx, spine, closed=False)
    outline(ctx, ORG_COL['cord'], 0.006, 0.45 * a)
    for i in range(len(spine) - 1):
        p, q = spine[i], spine[i + 1]
        mx, mz = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
        ang = math.atan2(q[1] - p[1], q[0] - p[0])
        h = 0.040 if i < 5 else 0.034
        ctx.save()
        ctx.translate(mx, mz)
        ctx.rotate(ang)
        from common import rrect
        rrect(ctx, -0.011, -h / 2 + 0.006, 0.022, h, 0.005)
        ctx.restore()
        ctx.set_source_rgba(*BONE_X, 0.45 * a)
        ctx.fill_preserve()
        outline(ctx, (0.95, 0.98, 1.0), 0.0018, 0.8 * a)
        if detail:
            # spinous process
            sp = rig.T(SPINE[i][0] - 0.03, SPINE[i][1] - 0.004, False)
            ctx.move_to(mx, mz)
            ctx.line_to(*sp)
            outline(ctx, BONE_X, 0.006, 0.5 * a)
    # --- pelvis + sacrum
    bone_fill(ctx, rig.Tl(PELVIS, defl=False), a)
    if detail:
        of = rig.T(0.035, -0.045, False)
        ellipse(ctx, of[0], of[1], 0.016, 0.011, -rig.th)
        ctx.set_source_rgba(0.04, 0.1, 0.18, 0.8 * a)
        ctx.fill()
    bone_fill(ctx, rig.Tl(SACRUM, defl=False), a)
    # --- organs (abdomen first)
    d = disp_local(pose, 'bowel')
    bw = organ_local(rig, BOWEL, d)
    organ(ctx, bw, ORG_COL['bowel'], a * 0.8)
    if detail:
        ctx.save()
        catmull(ctx, bw)
        ctx.clip()
        ctx.set_source_rgba(0.75, 0.42, 0.3, 0.5 * a)
        ctx.set_line_width(0.003)
        for k in range(5):
            v0 = 0.02 + k * 0.03
            pts = [rig.T(0.0 + d[0] + j * 0.03, v0 + d[1] + 0.012 * math.sin(j * 2.1 + k), True) for j in range(7)]
            catmull(ctx, pts, closed=False)
            ctx.stroke()
        ctx.restore()
    organ(ctx, organ_local(rig, KIDNEY, disp_local(pose, 'kidney')), ORG_COL['kidney'], a)
    d = disp_local(pose, 'stomach')
    organ(ctx, organ_local(rig, STOMACH, d), ORG_COL['stomach'], a * 0.85)
    d = disp_local(pose, 'liver')
    organ(ctx, organ_local(rig, LIVER, d, rot=d[0] * 2.5, pivot=(0.0, 0.26)), ORG_COL['liver'], a)
    # diaphragm
    dl = disp_local(pose, 'liver')
    dia = [rig.T(-0.065, 0.255, True), rig.T(0.02 + dl[0] * 0.5, 0.29 + dl[1] * 0.5, True), rig.T(0.12, 0.30, True),
           rig.T(0.175, 0.278, True)]
    catmull(ctx, dia, closed=False)
    outline(ctx, (0.9, 0.7, 0.7), 0.003, 0.5 * a)
    # lungs
    d = disp_local(pose, 'lungs')
    lung = organ_local(rig, LUNG, d)
    organ(ctx, lung, ORG_COL['lungs'], a * 0.75)
    if detail:
        ctx.save()
        catmull(ctx, lung)
        ctx.clip()
        ctx.set_source_rgba(0.98, 0.8, 0.8, 0.35 * a)
        ctx.set_line_width(0.0025)
        root = rig.T(0.04 + d[0], 0.42 + d[1], True)
        for ang_u, ang_v in ((-0.07, -0.08), (-0.05, 0.05), (0.08, -0.09), (0.09, 0.04), (0.0, -0.13), (-0.08, -0.02)):
            tip = rig.T(0.04 + d[0] + ang_u, 0.42 + d[1] + ang_v, True)
            ctx.move_to(*root)
            ctx.line_to(*tip)
        ctx.stroke()
        ctx.restore()
    # aorta + heart
    dh = disp_local(pose, 'heart')
    ao = [rig.T(0.11 + dh[0], 0.40 + dh[1]), rig.T(0.10 + dh[0] * 0.7, 0.445 + dh[1] * 0.7),
          rig.T(0.05 + dh[0] * 0.4, 0.465), rig.T(-0.01, 0.44, False), rig.T(-0.022, 0.38, False),
          rig.T(-0.024, 0.25, False), rig.T(-0.02, 0.12, False)]
    catmull(ctx, ao, closed=False)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    outline(ctx, ORG_COL['aorta'], 0.016, 0.55 * a)
    ctx.set_line_cap(cairo.LINE_CAP_BUTT)
    hp = organ_local(rig, HEART, dh, rot=dh[0] * 3.0, pivot=(0.10, 0.40))
    organ(ctx, hp, ORG_COL['heart'], a)
    # --- rib cage
    ribs = rib_curves(rig)
    for i, pts in enumerate(ribs):
        n = len(pts)
        bone_line(ctx, pts[:int(n * 0.80)], 0.0065, a * 0.75)
        catmull(ctx, pts[int(n * 0.76):], closed=False)
        outline(ctx, (0.7, 0.85, 0.95), 0.005, 0.40 * a)
    bone_fill(ctx, rig.Tl(STERNUM), a)
    # scapula + clavicle
    bone_fill(ctx, rig.Tl(SCAPULA, defl=False), a * 0.6)
    bone_line(ctx, [rig.T(0.148, 0.49), rig.T(0.09, 0.515, False), rig.T(0.03, 0.505, False), rig.T(-0.01, 0.515, False)], 0.010, a)
    # --- limbs
    long_bone(ctx, rig.T(0.0, 0.0, False), rig.knee, 0.019, a)
    long_bone(ctx, rig.knee, rig.ankle, 0.017, a)
    pk = (rig.knee[0] + 0.035, rig.knee[1] + 0.005)
    ellipse(ctx, pk[0], pk[1], 0.016, 0.022, 0.4)
    ctx.set_source_rgba(*BONE_X, 0.5 * a)
    ctx.fill()
    # foot bones
    fang = math.radians(28 + 60 * min(pose.foot_shift, 0.25))
    foot = frame_pts(rig.ankle, fang, [(-0.045, 0.0), (-0.05, -0.04), (0.06, -0.05), (0.16, -0.04),
                                       (0.17, -0.02), (0.06, -0.01), (0.0, 0.015)])
    bone_fill(ctx, foot, a * 0.8)
    long_bone(ctx, rig.shoulder, rig.elbow, 0.014, a)
    long_bone(ctx, rig.elbow, rig.grip, 0.012, a)
    ellipse(ctx, rig.shoulder[0], rig.shoulder[1], 0.026, 0.026)
    ctx.set_source_rgba(*BONE_X, 0.4 * a)
    ctx.fill()
    # --- cervical spine
    draw_cervical(ctx, rig, a)
    # --- skull + brain
    draw_skull_brain(ctx, pose, rig, a, detail)


def draw_cervical(ctx, rig, a):
    p0 = rig.T(-0.005, 0.515, False)
    p3 = rig.Hd(0.0, 0.135)
    t0 = (rig.st, rig.ct)
    t3 = (rig.sp, rig.cp)
    L = math.hypot(p3[0] - p0[0], p3[1] - p0[1])
    p1 = (p0[0] + t0[0] * L * 0.4, p0[1] + t0[1] * L * 0.4)
    p2 = (p3[0] - t3[0] * L * 0.4, p3[1] - t3[1] * L * 0.4)

    def bez(t):
        mt = 1 - t
        return (mt ** 3 * p0[0] + 3 * mt * mt * t * p1[0] + 3 * mt * t * t * p2[0] + t ** 3 * p3[0],
                mt ** 3 * p0[1] + 3 * mt * mt * t * p1[1] + 3 * mt * t * t * p2[1] + t ** 3 * p3[1])
    pts = [bez(k / 7) for k in range(8)]
    ctx.move_to(*pts[0])
    for p in pts[1:]:
        ctx.line_to(*p)
    outline(ctx, ORG_COL['cord'], 0.006, 0.5 * a)
    from common import rrect
    for i in range(7):
        p, q = pts[i], pts[i + 1]
        mx, mz = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
        ang = math.atan2(q[1] - p[1], q[0] - p[0])
        ctx.save()
        ctx.translate(mx, mz)
        ctx.rotate(ang)
        rrect(ctx, -0.007, -0.010, 0.014, 0.025, 0.004)
        ctx.restore()
        ctx.set_source_rgba(*BONE_X, 0.5 * a)
        ctx.fill_preserve()
        outline(ctx, (0.95, 0.98, 1.0), 0.0016, 0.85 * a)
        # spinous process
        nx, nz = math.cos(ang + math.pi / 2), math.sin(ang + math.pi / 2)
        ctx.move_to(mx, mz)
        ctx.line_to(mx - nx * 0.022, mz - nz * 0.022)
        outline(ctx, BONE_X, 0.005, 0.5 * a)
    return pts


def draw_skull_brain(ctx, pose, rig, a, detail=True):
    # skull
    sk = rig.Hl(SKULL)
    catmull(ctx, sk, tension=0.85)
    ctx.set_source_rgba(*BONE_X, 0.30 * a)
    ctx.fill_preserve()
    outline(ctx, (0.95, 0.98, 1.0), 0.004, 0.95 * a)
    md = rig.Hl(MANDIBLE)
    catmull(ctx, md, tension=0.8)
    ctx.set_source_rgba(*BONE_X, 0.35 * a)
    ctx.fill_preserve()
    outline(ctx, (0.95, 0.98, 1.0), 0.0025, 0.9 * a)
    if detail:
        o = rig.Hd(0.076, 0.206)
        ellipse(ctx, o[0], o[1], 0.021, 0.017, -rig.ps)
        ctx.set_source_rgba(0.03, 0.08, 0.15, 0.85 * a)
        ctx.fill_preserve()
        outline(ctx, BONE_X, 0.002, 0.7 * a)
        # teeth
        for k in range(5):
            tp = rig.Hd(0.1 - k * 0.011, 0.137)
            ellipse(ctx, tp[0], tp[1], 0.0045, 0.007, -rig.ps)
        ctx.set_source_rgba(*BONE_X, 0.7 * a)
        ctx.fill()
        # zygomatic arch
        catmull(ctx, rig.Hl([(0.075, 0.185), (0.04, 0.18), (0.0, 0.178)]), closed=False)
        outline(ctx, BONE_X, 0.004, 0.6 * a)
    # cranial cavity + brain (clipped)
    cav = rig.Hl(CRANIAL)
    ctx.save()
    catmull(ctx, cav, tension=0.85)
    ctx.set_source_rgba(0.2, 0.45, 0.7, 0.30 * a)  # CSF
    ctx.fill_preserve()
    ctx.clip()
    d = disp_local(pose, 'brain')
    br = rig.Hl(BRAIN, off=d, rot=pose.brain_rot, centre=BRAIN_C)
    organ(ctx, br, ORG_COL['brain'], a, glow=False)
    if detail:
        ctx.save()
        catmull(ctx, br)
        ctx.clip()
        ctx.set_source_rgba(0.72, 0.32, 0.42, 0.55 * a)
        ctx.set_line_width(0.0022)
        sulci = [[(0.06, 0.27), (0.04, 0.25), (0.05, 0.225)],
                 [(0.02, 0.29), (0.01, 0.26), (0.03, 0.235), (0.015, 0.21)],
                 [(-0.02, 0.292), (-0.03, 0.265), (-0.01, 0.24)],
                 [(-0.05, 0.275), (-0.045, 0.25), (-0.06, 0.225)],
                 [(0.07, 0.218), (0.03, 0.212), (-0.02, 0.215), (-0.05, 0.21)],
                 [(0.075, 0.25), (0.06, 0.24)], [(-0.035, 0.23), (-0.02, 0.215)]]
        for s in sulci:
            catmull(ctx, rig.Hl(s, off=d, rot=pose.brain_rot, centre=BRAIN_C), closed=False)
            ctx.stroke()
        ctx.restore()
    organ(ctx, rig.Hl(CEREBELLUM, off=(d[0] * 0.8, d[1] * 0.8), rot=pose.brain_rot * 0.6, centre=BRAIN_C),
          (0.95, 0.55, 0.62), a, glow=False)
    ctx.restore()
    # brain stem
    bs = rig.Hl([(0.0 + d[0] * 0.6, 0.195 + d[1] * 0.5), (0.002, 0.165), (0.0, 0.14)])
    catmull(ctx, bs, closed=False)
    outline(ctx, ORG_COL['brain'], 0.010, 0.6 * a)
    # contact highlight (brain pressing on skull)
    mag = math.hypot(*d)
    lim = P.ORGAN_PARAMS['brain'][3]
    k = clamp((mag / lim - 0.35) / 0.6)
    if k > 0:
        dirx, diry = d[0] / (mag + 1e-9), d[1] / (mag + 1e-9)
        cpt = rig.Hd(BRAIN_C[0] + dirx * 0.085, BRAIN_C[1] + diry * 0.06)
        g = cairo.RadialGradient(cpt[0], cpt[1], 0, cpt[0], cpt[1], 0.045)
        g.add_color_stop_rgba(0, 1.0, 0.85, 0.3, 0.75 * k * a)
        g.add_color_stop_rgba(1, 1.0, 0.85, 0.3, 0)
        ctx.set_source(g)
        ellipse(ctx, cpt[0], cpt[1], 0.045, 0.045)
        ctx.fill()


def draw_driver_xray(ctx, pose, rig, alpha=1.0, detail=True):
    draw_skin_xray(ctx, rig, alpha)
    draw_skeleton_and_organs(ctx, pose, rig, alpha, detail)
