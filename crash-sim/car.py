"""Exterior: generic modern compact car (side view), crash lab, rigid barrier."""
import math
import cairo
import numpy as np

import body as B
from common import (catmull, poly, ellipse, lerp, lerpc, clamp, smooth, hexc, noise_pattern,
                    rrect)

H_POINT = (2.30, 0.55)          # driver hip joint in car-local coords
X_F = 3.15                      # start of front crush structure
L_F = 1.35                      # length of front structure
CAR_LEN = 4.50
FRONT_AXLE = (3.55, 0.33)
REAR_AXLE = (0.85, 0.33)
TIRE_R = 0.33

PAINT_L = hexc('#b8c4d2')
PAINT_M = hexc('#7f8fa3')
PAINT_D = hexc('#3d4756')


def _arc(c, r, a0, a1, n=10):
    return [(c[0] + r * math.cos(a0 + (a1 - a0) * k / n), c[1] + r * math.sin(a0 + (a1 - a0) * k / n))
            for k in range(n + 1)]


def _densify(pts, step=0.06):
    out = []
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / step))
        for k in range(n):
            out.append((lerp(a[0], b[0], k / n), lerp(a[1], b[1], k / n)))
    out.append(pts[-1])
    return out


BODY = _densify(
    [(0.10, 0.30), (0.02, 0.38), (0.0, 0.52), (0.03, 0.70), (0.08, 0.86), (0.22, 0.96), (0.55, 1.00),
     (0.80, 1.06), (1.20, 1.36), (1.55, 1.45), (2.20, 1.47), (2.55, 1.43), (2.85, 1.25), (3.20, 1.04),
     (3.60, 0.985), (4.05, 0.925), (4.32, 0.865), (4.46, 0.78), (4.50, 0.62), (4.48, 0.42), (4.42, 0.30)]
    + _arc(FRONT_AXLE, 0.43, math.radians(-4), math.radians(184), 14)
    + [(2.95, 0.25), (1.30, 0.25)]
    + _arc(REAR_AXLE, 0.43, math.radians(-4), math.radians(184), 14)
    + [(0.10, 0.30)])

WIN_FRONT = [(2.07, 1.085), (2.07, 1.385), (2.47, 1.385), (2.99, 1.085)]
WIN_REAR = [(1.34, 1.085), (1.53, 1.37), (1.99, 1.385), (1.99, 1.085)]
WIN_QTR = [(0.93, 1.09), (1.20, 1.31), (1.27, 1.09)]


class Deformer:
    def __init__(self, deform, intr):
        self.d = deform
        self.i = min(intr, 0.30)

    def __call__(self, x, z):
        d, i = self.d, self.i
        if x <= 2.55 or d <= 0:
            return (x, z)
        if x <= X_F:
            w = (x - 2.55) / (X_F - 2.55)
            zz = z
            if z > 1.0:
                zz += i * 0.22 * math.sin(math.pi * w)
            return (x - i * w, zz)
        s = (x - X_F) / L_F
        crush = d - i
        comp = (L_F - crush) / L_F
        xx = (X_F - i) + (x - X_F) * comp
        zz = z
        if z > 0.78:
            zz += crush * 0.30 * math.sin(math.pi * min(s * 1.1, 1.0)) ** 0.8
            zz += 0.018 * crush * math.sin(17 * s)
        elif z < 0.45:
            zz -= 0.04 * crush * math.sin(math.pi * s)
        else:
            xx += 0.03 * crush * math.sin(16 * s + z * 9)
        return (xx, zz)


def draw_wheel_ext(ctx, c, angle, alpha=1.0):
    cx, cz = c
    ellipse(ctx, cx, cz, TIRE_R, TIRE_R)
    ctx.set_source_rgba(0.07, 0.07, 0.08, alpha)
    ctx.fill()
    ellipse(ctx, cx, cz, TIRE_R - 0.03, TIRE_R - 0.03)
    ctx.set_source_rgba(0.13, 0.13, 0.14, alpha)
    ctx.set_line_width(0.012)
    ctx.stroke()
    g = cairo.RadialGradient(cx - 0.05, cz + 0.05, 0.01, cx, cz, 0.22)
    g.add_color_stop_rgba(0, 0.85, 0.87, 0.9, alpha)
    g.add_color_stop_rgba(1, 0.45, 0.47, 0.5, alpha)
    ellipse(ctx, cx, cz, 0.215, 0.215)
    ctx.set_source(g)
    ctx.fill()
    # spokes
    ctx.set_source_rgba(0.18, 0.19, 0.21, alpha)
    for k in range(5):
        a = angle + k * 2 * math.pi / 5
        ctx.move_to(cx + 0.045 * math.cos(a + 0.35), cz + 0.045 * math.sin(a + 0.35))
        ctx.line_to(cx + 0.19 * math.cos(a + 0.18), cz + 0.19 * math.sin(a + 0.18))
        ctx.line_to(cx + 0.19 * math.cos(a + 0.62), cz + 0.19 * math.sin(a + 0.62))
        ctx.close_path()
        ctx.fill()
    ellipse(ctx, cx, cz, 0.045, 0.045)
    ctx.set_source_rgba(0.6, 0.62, 0.66, alpha)
    ctx.fill()


def target_marker(ctx, x, z, r=0.055, alpha=1.0):
    for k in range(4):
        ctx.move_to(x, z)
        ctx.arc(x, z, r, k * math.pi / 2, (k + 1) * math.pi / 2)
        ctx.close_path()
        ctx.set_source_rgba(*((1.0, 0.85, 0.1) if k % 2 == 0 else (0.05, 0.05, 0.05)), alpha)
        ctx.fill()
    ellipse(ctx, x, z, r, r)
    ctx.set_source_rgba(0.05, 0.05, 0.05, alpha)
    ctx.set_line_width(0.006)
    ctx.stroke()


def draw_car(ctx, pose, rig, wheel_angle=0.0, alpha=1.0, interior=True, shade=1.0, clip_x=None):
    """Draw car in car-local coordinates (ctx already transformed)."""
    D = Deformer(pose.deform, pose.foot_shift)
    body = [D(x, z) for x, z in BODY]
    fa = D(*FRONT_AXLE)
    fa = (fa[0], FRONT_AXLE[1] + (fa[1] - FRONT_AXLE[1]) * 0.3)
    # shadow under car
    g = cairo.LinearGradient(0, 0.0, 0, 0.12)
    g.add_color_stop_rgba(0, 0, 0, 0, 0.55 * alpha)
    g.add_color_stop_rgba(1, 0, 0, 0, 0)
    ctx.set_source(g)
    ctx.rectangle(-0.2, 0.0, body[-1][0] + 4.9, 0.12)
    ctx.fill()
    # wheels (behind body arches)
    draw_wheel_ext(ctx, REAR_AXLE, wheel_angle, alpha)
    draw_wheel_ext(ctx, fa, wheel_angle, alpha)
    # interior seen through windows
    if interior:
        ctx.save()
        for w in (WIN_FRONT, WIN_REAR, WIN_QTR):
            poly(ctx, [D(*p) for p in w])
        ctx.clip()
        ctx.set_source_rgba(0.10, 0.11, 0.13, alpha)
        ctx.paint()
        ctx.save()
        ctx.translate(*H_POINT)
        B.draw_cabin_shell(ctx, pose, False, alpha)
        B.draw_seat(ctx, False, alpha)
        B.draw_driver_clothed(ctx, pose, rig, alpha, 'far')
        B.draw_driver_clothed(ctx, pose, rig, alpha, 'body')
        B.draw_belts(ctx, pose, rig, False, alpha)
        B.draw_wheel(ctx, pose, False, alpha, 'rim')
        B.draw_airbag(ctx, pose, rig, False, alpha)
        B.draw_driver_clothed(ctx, pose, rig, alpha, 'arm')
        ctx.restore()
        # glass tint + reflection
        ctx.set_source_rgba(0.35, 0.45, 0.55, 0.28 * alpha)
        ctx.paint()
        g = cairo.LinearGradient(1.2, 1.4, 2.4, 1.0)
        g.add_color_stop_rgba(0, 1, 1, 1, 0.0)
        g.add_color_stop_rgba(0.45, 1, 1, 1, 0.16 * alpha)
        g.add_color_stop_rgba(0.55, 1, 1, 1, 0.0)
        ctx.set_source(g)
        ctx.paint()
        ctx.restore()
    # body with window holes (even-odd)
    ctx.save()
    ctx.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    catmull(ctx, body, tension=0.5)
    for w in (WIN_FRONT, WIN_REAR, WIN_QTR):
        poly(ctx, [D(*p) for p in w])
    g = cairo.LinearGradient(0, 1.47, 0, 0.25)
    g.add_color_stop_rgba(0.00, *lerpc(PAINT_M, (0, 0, 0), 1 - shade), alpha)
    g.add_color_stop_rgba(0.30, *lerpc(PAINT_L, (0, 0, 0), 1 - shade), alpha)
    g.add_color_stop_rgba(0.42, *lerpc(PAINT_M, (0, 0, 0), 1 - shade), alpha)
    g.add_color_stop_rgba(0.62, *lerpc(PAINT_L, (0, 0, 0), (1 - shade) * 0.9), alpha)
    g.add_color_stop_rgba(1.00, *lerpc(PAINT_D, (0, 0, 0), 1 - shade), alpha)
    ctx.set_source(g)
    ctx.fill_preserve()
    ctx.set_source_rgba(0.12, 0.14, 0.17, alpha)
    ctx.set_line_width(0.012)
    ctx.stroke()
    ctx.restore()
    # window frames / pillars
    ctx.set_source_rgba(0.06, 0.06, 0.07, alpha)
    ctx.set_line_width(0.035)
    for w in (WIN_FRONT, WIN_REAR, WIN_QTR):
        poly(ctx, [D(*p) for p in w])
        ctx.stroke()
    poly(ctx, [D(1.99, 1.08), D(2.07, 1.08), D(2.07, 1.39), D(1.99, 1.39)])
    ctx.fill()
    # door seams, character line, handles
    ctx.set_source_rgba(0.15, 0.17, 0.2, 0.9 * alpha)
    ctx.set_line_width(0.008)
    for seam in ([(2.03, 0.30), (2.03, 1.06)], [(1.30, 0.30), (1.31, 1.06)],
                 [(3.06, 0.33), (3.10, 0.75), (3.12, 1.05)]):
        catmull(ctx, [D(*p) for p in seam], closed=False)
        ctx.stroke()
    char = [D(x, 0.86 - 0.02 * math.sin(x / 4.5 * math.pi)) for x in np.linspace(0.12, 4.30, 30)]
    catmull(ctx, char, closed=False)
    ctx.set_source_rgba(1, 1, 1, 0.35 * alpha)
    ctx.set_line_width(0.010)
    ctx.stroke()
    for hx in (2.20, 1.45):
        p = D(hx, 0.93)
        rrect(ctx, p[0] - 0.08, p[1] - 0.015, 0.16, 0.03, 0.012)
        ctx.set_source_rgba(0.25, 0.27, 0.3, alpha)
        ctx.fill()
    # side skirt shadow
    sk = [D(x, 0.31) for x in np.linspace(1.32, 2.93, 10)]
    catmull(ctx, sk, closed=False)
    ctx.set_source_rgba(0.05, 0.06, 0.08, 0.6 * alpha)
    ctx.set_line_width(0.05)
    ctx.stroke()
    # mirror
    m = D(3.02, 1.07)
    ctx.save()
    ctx.translate(*m)
    rrect(ctx, -0.02, -0.02, 0.16, 0.09, 0.03)
    ctx.restore()
    ctx.set_source_rgba(*PAINT_M, alpha)
    ctx.fill()
    # lights
    hl = [D(4.18, 0.80), D(4.42, 0.79), D(4.47, 0.72), D(4.25, 0.735)]
    poly(ctx, hl)
    ctx.set_source_rgba(0.85, 0.9, 0.95, alpha)
    ctx.fill()
    tl = [D(0.04, 0.80), D(0.16, 0.86), D(0.18, 0.80), D(0.06, 0.74)]
    poly(ctx, tl)
    ctx.set_source_rgba(0.75, 0.08, 0.08, alpha)
    ctx.fill()
    # bumper lower grille / plate
    gr = [D(4.30, 0.50), D(4.49, 0.50), D(4.48, 0.40), D(4.32, 0.38)]
    poly(ctx, gr)
    ctx.set_source_rgba(0.08, 0.08, 0.09, alpha)
    ctx.fill()
    # crash-test target markers
    for (mx, mz) in ((0.55, 0.78), (1.65, 0.70), (2.55, 0.70), (3.75, 0.78), (2.03, 1.47)):
        p = D(mx, mz)
        target_marker(ctx, p[0], p[1], 0.05, alpha)
    # crumple shading / fold lines in the front structure
    if pose.deform > 0.02:
        crush = pose.deform - min(pose.foot_shift, 0.3)
        k = clamp(crush / 0.9)
        ctx.save()
        catmull(ctx, body, tension=0.5)
        ctx.clip()
        x0 = D(X_F, 0.6)[0]
        x1 = CAR_LEN - pose.deform
        n = int(3 + 6 * k)
        for j in range(n):
            xx = lerp(x0 + 0.05, x1 - 0.04, (j + 0.5) / n)
            pts = [(xx + 0.025 * k * math.sin(zz * 13 + j * 2.3), zz) for zz in np.linspace(0.32, 1.02, 9)]
            catmull(ctx, pts, closed=False)
            ctx.set_source_rgba(0.10, 0.11, 0.13, 0.25 + 0.3 * k)
            ctx.set_line_width(0.010 + 0.006 * k)
            ctx.stroke_preserve()
            ctx.set_source_rgba(1, 1, 1, 0.10 * k)
            ctx.set_line_width(0.004)
            ctx.stroke()
        g = cairo.LinearGradient(x0, 0, x1, 0)
        g.add_color_stop_rgba(0, 0, 0, 0, 0.0)
        g.add_color_stop_rgba(1, 0.05, 0.05, 0.06, 0.45 * k)
        ctx.set_source(g)
        ctx.paint()
        ctx.restore()


# ------------------------------------------------------------------ lab
def draw_lab(ctx, cam_x, S, ox, gy, x_min, x_max, blur=0.0, alpha=1.0):
    """Background in world metres; ctx in device pixels. cam_x: world X at px ox.

    Barrier face at world X=0. blur: streak length in metres (motion blur)."""
    def X(xw):
        return ox + (xw - cam_x) * S

    # wall
    g = cairo.LinearGradient(0, 0, 0, gy)
    g.add_color_stop_rgb(0, 0.07, 0.08, 0.10)
    g.add_color_stop_rgb(0.6, 0.13, 0.15, 0.18)
    g.add_color_stop_rgb(1, 0.10, 0.11, 0.13)
    ctx.set_source(g)
    ctx.rectangle(0, 0, 1920, gy)
    ctx.fill()
    # wall panels (parallax 0.7)
    par = 0.7
    pw = 2.0
    cx_w = cam_x * par
    k0 = int(math.floor((cx_w + (0 - ox) / S) / pw)) - 1
    k1 = int(math.ceil((cx_w + (1920 - ox) / S) / pw)) + 1
    for k in range(k0, k1):
        xp = ox + (k * pw - cx_w) * S
        ctx.set_source_rgba(0, 0, 0, 0.35)
        ctx.rectangle(xp, gy - 3.2 * S, max(2, blur * S * par), 3.2 * S)
        ctx.fill()
        ctx.set_source_rgba(1, 1, 1, 0.035)
        ctx.rectangle(xp + 3, gy - 3.2 * S, max(2, blur * S * par), 3.2 * S)
        ctx.fill()
    # hazard stripe band on the wall
    yb = gy - 0.55 * S
    ctx.set_source_rgba(0.95, 0.75, 0.1, 0.55)
    ctx.rectangle(0, yb, 1920, 0.06 * S)
    ctx.fill()
    # ceiling lights
    for k in range(k0, k1):
        xp = ox + (k * pw + 1.0 - cx_w) * S
        g = cairo.RadialGradient(xp, gy - 3.5 * S, 0, xp, gy - 3.5 * S, 1.6 * S)
        g.add_color_stop_rgba(0, 0.85, 0.9, 1.0, 0.18)
        g.add_color_stop_rgba(1, 0.85, 0.9, 1.0, 0.0)
        ctx.set_source(g)
        ctx.rectangle(xp - 1.6 * S, 0, 3.2 * S, gy)
        ctx.fill()
        ctx.set_source_rgba(0.95, 0.97, 1.0, 0.9)
        rrect(ctx, xp - 0.5 * S - blur * S * par / 2, gy - 3.62 * S, 1.0 * S + blur * S * par, 0.05 * S, 3)
        ctx.fill()
    # scale board near barrier (world-locked)
    bx0, bx1 = X(-5.0), X(-0.05)
    if bx1 > 0 and bx0 < 1920:
        top = gy - 2.6 * S
        ctx.set_source_rgba(0.86, 0.87, 0.86, 0.10)
        ctx.rectangle(bx0, top, bx1 - bx0, 2.6 * S)
        ctx.fill()
        ctx.set_line_width(1)
        for j in range(0, 51):
            xx = X(-5.0 + j * 0.1)
            a = 0.16 if j % 5 == 0 else 0.06
            ctx.set_source_rgba(1, 1, 1, a)
            ctx.move_to(xx, top)
            ctx.line_to(xx, gy)
            ctx.stroke()
        for j in range(0, 27):
            yy = gy - j * 0.1 * S
            a = 0.16 if j % 5 == 0 else 0.06
            ctx.set_source_rgba(1, 1, 1, a)
            ctx.move_to(bx0, yy)
            ctx.line_to(bx1, yy)
            ctx.stroke()
        # checker scale strip
        for j in range(25):
            ctx.set_source_rgba(*((0.9, 0.9, 0.9) if j % 2 else (0.1, 0.1, 0.1)), 0.8)
            ctx.rectangle(X(-5.0 + j * 0.2), top - 0.07 * S, 0.2 * S, 0.07 * S)
            ctx.fill()
    # floor
    g = cairo.LinearGradient(0, gy, 0, 1080)
    g.add_color_stop_rgb(0, 0.20, 0.21, 0.22)
    g.add_color_stop_rgb(1, 0.09, 0.09, 0.10)
    ctx.set_source(g)
    ctx.rectangle(0, gy, 1920, 1080 - gy)
    ctx.fill()
    pat, _ = noise_pattern('floor', 256, (0.5, 0.5, 0.5), 0.10, 7, alpha=40)
    m = cairo.Matrix(x0=-(X(0) % 256))
    pat.set_matrix(m)
    ctx.set_source(pat)
    ctx.rectangle(0, gy, 1920, 1080 - gy)
    ctx.fill()
    # floor distance ticks (every 1 m), streaked by blur
    i0 = int(math.floor(cam_x + (0 - ox) / S)) - 1
    i1 = int(math.ceil(cam_x + (1920 - ox) / S)) + 1
    for i in range(i0, i1):
        if i > 0:
            continue
        xp = X(i)
        ctx.set_source_rgba(1, 1, 1, 0.55 if i % 5 == 0 else 0.25)
        ctx.rectangle(xp, gy + 6, max(3, blur * S), 18 if i % 5 == 0 else 10)
        ctx.fill()
        if i % 5 == 0 and blur < 0.2 and -30 < i < 0:
            ctx.save()
            from common import font
            font(ctx, 15, True)
            ctx.move_to(xp + 4, gy + 44)
            ctx.set_source_rgba(1, 1, 1, 0.5)
            ctx.show_text(f"{-i} m")
            ctx.restore()
    # track edge line
    ctx.set_source_rgba(0.95, 0.8, 0.2, 0.35)
    ctx.rectangle(0, gy + 60, X(0), 4)
    ctx.fill()


def draw_barrier(ctx, cam_x, S, ox, gy, scuff=0.0):
    x0 = ox + (0 - cam_x) * S
    if x0 > 1920:
        return
    h = 2.1 * S
    pat, _ = noise_pattern('concrete', 512, (0.56, 0.56, 0.54), 0.06, 3)
    pat.set_matrix(cairo.Matrix(x0=-x0, y0=-(gy - h)))
    ctx.set_source(pat)
    ctx.rectangle(x0, gy - h, 1920 - x0 + 10, h)
    ctx.fill()
    g = cairo.LinearGradient(x0, 0, x0 + 1.5 * S, 0)
    g.add_color_stop_rgba(0, 0, 0, 0, 0.0)
    g.add_color_stop_rgba(0.04, 0, 0, 0, 0.25)
    g.add_color_stop_rgba(1, 0, 0, 0, 0.45)
    ctx.set_source(g)
    ctx.rectangle(x0, gy - h, 1920 - x0 + 10, h)
    ctx.fill()
    # lit face edge
    ctx.set_source_rgba(1, 1, 1, 0.20)
    ctx.rectangle(x0, gy - h, 4, h)
    ctx.fill()
    ctx.set_source_rgba(0, 0, 0, 0.5)
    ctx.rectangle(x0 + 4, gy - h, 3, h)
    ctx.fill()
    # top cap
    ctx.set_source_rgba(0.75, 0.75, 0.73, 1)
    ctx.rectangle(x0, gy - h - 0.05 * S, 1920 - x0 + 10, 0.05 * S)
    ctx.fill()
    # stencil
    from common import font
    ctx.save()
    font(ctx, max(9, 0.10 * S), True)
    ctx.set_source_rgba(0.18, 0.18, 0.18, 0.6)
    for j, line in enumerate(("RIGID", "CONCRETE", "BARRIER")):
        ctx.move_to(x0 + 0.30 * S, gy - (1.55 - 0.14 * j) * S)
        ctx.show_text(line)
    ctx.restore()
    if scuff > 0:
        ctx.set_source_rgba(0.12, 0.12, 0.12, 0.5 * scuff)
        for k in range(6):
            yy = gy - (0.35 + 0.08 * k) * S
            ctx.rectangle(x0, yy, (0.05 + 0.03 * (k % 3)) * S, 0.012 * S)
            ctx.fill()


# ------------------------------------------------------------------ debris
def make_debris(kmh, seed=0):
    rng = np.random.default_rng(100 + kmh + seed)
    v0 = kmh / 3.6
    n = {20: 8, 40: 22, 80: 60, 100: 90}[kmh]
    parts = []
    for i in range(n):
        glass = kmh >= 80 and rng.random() < 0.35
        parts.append(dict(
            x0=-rng.uniform(0.0, 0.25), z0=rng.uniform(0.32, 0.95),
            vx=-rng.uniform(0.04, 0.30) * v0, vz=rng.uniform(-0.05, 0.40) * v0,
            t0=rng.uniform(0.0, 0.02), size=rng.uniform(0.012, 0.04) * (1.4 if not glass else 0.8),
            rot=rng.uniform(0, 6.28), w=rng.uniform(-60, 60),
            col=(0.75, 0.88, 1.0) if glass else ((0.12, 0.12, 0.13) if rng.random() < 0.6 else (0.65, 0.68, 0.72)),
            a=0.8 if glass else 1.0))
    return parts


def draw_debris(ctx, parts, t, X, Z, S):
    for p in parts:
        tt = t - p['t0']
        if tt <= 0:
            continue
        x = p['x0'] + p['vx'] * tt
        z = p['z0'] + p['vz'] * tt - 4.9 * tt * tt
        if z < 0.01:
            z = 0.01
        px, pz = X(x), Z(z)
        r = p['size'] * S
        ctx.save()
        ctx.translate(px, pz)
        ctx.rotate(p['rot'] + p['w'] * tt)
        ctx.move_to(-r, -r * 0.4)
        ctx.line_to(r * 0.7, -r * 0.6)
        ctx.line_to(r, r * 0.5)
        ctx.line_to(-r * 0.5, r * 0.6)
        ctx.close_path()
        ctx.set_source_rgba(*p['col'], p['a'])
        ctx.fill()
        ctx.restore()


def draw_dust(ctx, kmh, t, X, Z, S):
    if t <= 0:
        return
    k = {20: 0.25, 40: 0.45, 80: 0.8, 100: 1.0}[kmh]
    rng = np.random.default_rng(kmh)
    for j in range(10):
        ang = rng.uniform(0.2, 2.6)
        sp = rng.uniform(0.6, 2.2) * k
        r = (0.15 + sp * t * 3.0) * S
        x = X(-0.05 - math.cos(ang) * 0.1 - sp * t * math.cos(ang) * 0.5)
        z = Z(0.6 + sp * t * math.sin(ang) * 0.6 + rng.uniform(-0.15, 0.2))
        a = 0.22 * k * max(0.0, 1 - t / 0.5)
        g = cairo.RadialGradient(x, z, 0, x, z, r)
        g.add_color_stop_rgba(0, 0.75, 0.74, 0.72, a)
        g.add_color_stop_rgba(1, 0.75, 0.74, 0.72, 0)
        ctx.set_source(g)
        ctx.arc(x, z, r, 0, 2 * math.pi)
        ctx.fill()
