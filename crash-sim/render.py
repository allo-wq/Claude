"""Compose all scenes and render the video (frames piped into ffmpeg)."""
import math
import os
import subprocess
import sys
import time
from multiprocessing import Pool

import cairo
import numpy as np

import physics as P
import body as B
import car as C
from common import *

SIMS = {k: P.simulate(k) for k in P.SPEEDS}
DEBRIS = {k: C.make_debris(k) for k in P.SPEEDS}
METRICS = {k: SIMS[k]['metrics'] for k in P.SPEEDS}
TEST_NO = {20: 1, 40: 2, 80: 3, 100: 4}

DISCLAIMER = "Educational illustration · not a scientifically validated prediction of specific injuries"


# ====================================================================== HUD
def speed_badge(ctx, kmh, alpha=1.0, x=1880, y=40, small=False):
    col = SPEED_COL[kmh]
    s = 64 if not small else 44
    label = f"{kmh} km/h"
    w = text_width(ctx, label, s, True) + 48
    h = s + 46
    ctx.save()
    ctx.identity_matrix()
    rrect(ctx, x - w, y, w, h, 12)
    ctx.set_source_rgba(0.03, 0.05, 0.08, 0.78 * alpha)
    ctx.fill_preserve()
    ctx.set_source_rgba(*col, 0.9 * alpha)
    ctx.set_line_width(3)
    ctx.stroke()
    ctx.restore()
    text(ctx, f"TEST {TEST_NO[kmh]} OF 4", x - w + 24, y + 26, 17, GREY, alpha, bold=True, spacing=1.5)
    text(ctx, label, x - w + 24, y + h - 16, s, col, alpha, bold=True)


def hud_camera(ctx, view, rate, frame, alpha=1.0):
    ctx.save()
    ctx.identity_matrix()
    panel(ctx, 36, 40, 800, 92, 0.72 * alpha)
    if (frame // 15) % 2 == 0:
        ctx.arc(66, 72, 9, 0, 2 * math.pi)
        ctx.set_source_rgba(0.95, 0.2, 0.2, alpha)
        ctx.fill()
    ctx.restore()
    text(ctx, "HIGH-SPEED CAMERA", 86, 80, 22, WHITE, alpha, bold=True, spacing=1.2)
    text(ctx, view, 58, 116, 19, ACCENT, alpha, bold=True)
    text(ctx, rate, 816, 80, 19, GREY, alpha, align='right', mono=True)


def hud_timecode(ctx, t_sim, alpha=1.0, x=40, y=1032):
    ms = t_sim * 1000
    sgn = '+' if ms >= 0 else '-'
    panel(ctx, x - 4, y - 46, 330, 62, 0.72 * alpha)
    text(ctx, "t =", x + 14, y, 24, GREY, alpha, mono=True)
    text(ctx, f"{sgn}{abs(ms):05.1f} ms", x + 70, y, 34, WHITE, alpha, bold=True, mono=True)


def hud_disclaimer(ctx, alpha=1.0):
    text(ctx, DISCLAIMER, 1890, 1058, 15, GREY, 0.75 * alpha, align='right', shadow=True)


def fade_overlay(ctx, a, col=(0, 0, 0)):
    if a <= 0:
        return
    ctx.save()
    ctx.identity_matrix()
    ctx.set_source_rgba(*col, clamp(a))
    ctx.paint()
    ctx.restore()


def seg_fade(ctx, lt, dur, fin=0.25, fout=0.25, col=(0, 0, 0)):
    a = 0.0
    if fin > 0 and lt < fin:
        a = 1 - smooth(lt / fin)
    if fout > 0 and lt > dur - fout:
        a = max(a, smooth((lt - (dur - fout)) / fout))
    fade_overlay(ctx, a, col)


def bar_gauge(ctx, x, y, w, label, value, vmax, unit, col, alpha=1.0, fmt="{:.0f}", peak=None):
    text(ctx, label, x, y, 18, GREY, alpha, bold=True)
    text(ctx, fmt.format(value) + " " + unit, x + w, y, 20, WHITE, alpha, bold=True, align='right', mono=True)
    ctx.save()
    ctx.identity_matrix()
    rrect(ctx, x, y + 10, w, 14, 7)
    ctx.set_source_rgba(1, 1, 1, 0.10 * alpha)
    ctx.fill()
    f = clamp(value / vmax)
    if f > 0.005:
        rrect(ctx, x, y + 10, max(14, w * f), 14, 7)
        ctx.set_source_rgba(*col, 0.95 * alpha)
        ctx.fill()
    if peak is not None and peak > 0:
        px = x + w * clamp(peak / vmax)
        ctx.set_source_rgba(1, 1, 1, 0.9 * alpha)
        ctx.rectangle(px - 2, y + 5, 4, 24)
        ctx.fill()
    ctx.restore()


def background(ctx, c1=(0.03, 0.05, 0.09), c2=(0.0, 0.01, 0.03), grid=True, alpha=1.0):
    ctx.save()
    ctx.identity_matrix()
    g = cairo.RadialGradient(W * 0.45, H * 0.4, 50, W * 0.5, H * 0.5, W * 0.75)
    g.add_color_stop_rgb(0, *c1)
    g.add_color_stop_rgb(1, *c2)
    ctx.set_source(g)
    ctx.paint()
    if grid:
        ctx.set_line_width(1)
        for x in range(0, W, 60):
            ctx.set_source_rgba(0.4, 0.7, 1.0, 0.035 * alpha)
            ctx.move_to(x + 0.5, 0)
            ctx.line_to(x + 0.5, H)
            ctx.stroke()
        for y in range(0, H, 60):
            ctx.move_to(0, y + 0.5)
            ctx.line_to(W, y + 0.5)
            ctx.stroke()
    ctx.restore()


def peak_upto(kmh, key, t_sim, scale=1.0):
    d = SIMS[kmh]
    if t_sim <= 0:
        return 0.0
    m = d['t'] <= t_sim
    return float(np.max(d[key][m]) * scale) if m.any() else 0.0


# ====================================================================== interior
def draw_cabin_scene(ctx, pose, rig, xray=False, alpha=1.0, detail=True, show_front=True):
    if show_front and not xray:
        draw_front_outside(ctx, pose)
    B.draw_cabin_shell(ctx, pose, xray, alpha)
    B.draw_dash_and_floor(ctx, pose, xray, alpha)
    B.draw_seat(ctx, xray, alpha)
    B.draw_wheel(ctx, pose, xray, alpha, 'column')
    if xray:
        B.draw_driver_xray(ctx, pose, rig, alpha, detail)
        B.draw_wheel(ctx, pose, True, alpha, 'rim')
        B.draw_belts(ctx, pose, rig, True, alpha)
        B.draw_airbag(ctx, pose, rig, True, alpha)
    else:
        B.draw_driver_clothed(ctx, pose, rig, alpha, 'far')
        B.draw_driver_clothed(ctx, pose, rig, alpha, 'body')
        B.draw_belts(ctx, pose, rig, False, alpha)
        B.draw_wheel(ctx, pose, False, alpha, 'rim')
        B.draw_airbag(ctx, pose, rig, False, alpha)
        B.draw_driver_clothed(ctx, pose, rig, alpha, 'arm')
        B.draw_cut_frame(ctx, pose, alpha)


def draw_front_outside(ctx, pose):
    """Front of the car + barrier visible to the right of the cabin (cabin coords)."""
    ctx.save()
    ctx.rectangle(0.93, -0.6, 2.0, 2.0)
    ctx.clip()
    ctx.translate(-C.H_POINT[0], -C.H_POINT[1])
    # barrier: car-local x = 4.5 - deform + (pos - deform) rebound gap
    bx = C.CAR_LEN - pose.deform + max(0.0, pose.deform - pose.pos) if pose.t > 0 else C.CAR_LEN + 0.02
    pat, _ = noise_pattern('concrete', 512, (0.56, 0.56, 0.54), 0.06, 3)
    ctx.save()
    ctx.rectangle(bx, -0.55, 3.0, 2.6)
    ctx.clip()
    ctx.set_source_rgba(0.42, 0.42, 0.41, 1)
    ctx.paint()
    ctx.restore()
    ctx.rectangle(bx, -0.55, 0.01, 2.6)
    ctx.set_source_rgba(1, 1, 1, 0.25)
    ctx.fill()
    rig = B.Rig(pose)
    C.draw_car(ctx, pose, rig, 0.0, 1.0, interior=False, shade=0.55)
    ctx.restore()


# ====================================================================== scenes
def scene_title(ctx, lt, dur, fi):
    background(ctx)
    a = fade(lt, 0.0, dur, 0.6, 0.5)
    text(ctx, "EDUCATIONAL CRASH SIMULATION", W / 2, 300, 24, ACCENT, a, bold=True, align='center', spacing=4)
    text(ctx, "Frontal Crash Test Comparison", W / 2, 400, 78, WHITE, a, bold=True, align='center')
    text(ctx, "Same driver · same car · same seating position · same rigid concrete barrier",
         W / 2, 470, 30, GREY, a, align='center')
    xs = [W / 2 - 450 + i * 300 for i in range(4)]
    for i, k in enumerate(P.SPEEDS):
        ai = a * smooth((lt - 0.8 - i * 0.25) / 0.4)
        ctx.save()
        rrect(ctx, xs[i] - 120, 540, 240, 96, 14)
        ctx.set_source_rgba(*SPEED_COL[k], 0.15 * ai)
        ctx.fill_preserve()
        ctx.set_source_rgba(*SPEED_COL[k], 0.9 * ai)
        ctx.set_line_width(3)
        ctx.stroke()
        ctx.restore()
        text(ctx, f"{k} km/h", xs[i], 605, 46, SPEED_COL[k], ai, bold=True, align='center')
    a2 = a * smooth((lt - 2.0) / 0.5)
    text(ctx, "Realistic slow motion · head & neck · chest · seatbelt · airbag · internal organs",
         W / 2, 720, 26, WHITE, a2, align='center')
    panel(ctx, W / 2 - 640, 800, 1280, 110, 0.6 * a2)
    text(ctx, "This is an educational illustration based on a simplified physics model.",
         W / 2, 845, 24, (1.0, 0.85, 0.5), a2, align='center', bold=True)
    text(ctx, "It is not a scientifically validated prediction of specific injuries.",
         W / 2, 885, 24, (1.0, 0.85, 0.5), a2, align='center', bold=True)


EXT_S, EXT_OX, EXT_GY = 230, 1380, 840


def ext_frame(ctx, kmh, pose, cam_x, S, ox, gy, t_sim, wheel_angle=0.0, blur=0.0, ghost=0.0,
              shake=(0, 0), show_debris=True):
    ctx.save()
    ctx.translate(*shake)
    C.draw_lab(ctx, cam_x, S, ox, gy, -10, 4, blur=blur)
    C.draw_barrier(ctx, cam_x, S, ox, gy, scuff=1.0 if t_sim > 0.01 else 0.0)
    rig = B.Rig(pose)
    rear = pose.pos - C.CAR_LEN if t_sim > 0 else kmh / 3.6 * t_sim - C.CAR_LEN - 0.0
    if ghost > 0:
        for k in (3, 2, 1):
            ctx.save()
            ctx.translate(ox + (rear - cam_x) * S - ghost * S * k / 3, gy)
            ctx.scale(S, -S)
            ctx.push_group()
            C.draw_car(ctx, pose, rig, wheel_angle, 1.0, interior=False)
            ctx.pop_group_to_source()
            ctx.paint_with_alpha(0.18)
            ctx.restore()
    ctx.save()
    ctx.translate(ox + (rear - cam_x) * S, gy)
    ctx.scale(S, -S)
    C.draw_car(ctx, pose, rig, wheel_angle)
    ctx.restore()
    if show_debris and t_sim > 0:
        X = lambda x: ox + (x - cam_x) * S
        Z = lambda z: gy - z * S
        C.draw_debris(ctx, DEBRIS[kmh], t_sim, X, Z, S)
        C.draw_dust(ctx, kmh, t_sim, X, Z, S)
    ctx.restore()


def callout(ctx, anchor, tx, ty, title, sub=None, alpha=1.0, col=ACCENT, align='left', w=None):
    ax, ay = anchor
    tw = max(text_width(ctx, title, 22, True), text_width(ctx, sub or '', 18)) + 28
    bx = tx if align == 'left' else tx - tw
    h = 40 if not sub else 66
    rx0, ry0, rx1, ry1 = bx - 6, ty - 34, bx - 6 + tw, ty - 34 + h
    ex, ey = clamp(ax, rx0, rx1), clamp(ay, ry0, ry1)
    ctx.save()
    ctx.identity_matrix()
    ctx.set_source_rgba(*col, 0.85 * alpha)
    ctx.set_line_width(2)
    ctx.move_to(ax, ay)
    ctx.line_to(ex, ey)
    ctx.stroke()
    ctx.arc(ax, ay, 5, 0, 2 * math.pi)
    ctx.fill()
    ctx.restore()
    panel(ctx, rx0, ry0, tw, h, 0.78 * alpha, r=8, border=col, border_a=0.5)
    text(ctx, title, bx + 8, ty - 6, 22, WHITE, alpha, bold=True)
    if sub:
        text(ctx, sub, bx + 8, ty + 21, 18, GREY, alpha)


def scene_setup(ctx, lt, dur, fi):
    d = SIMS[40]
    pose = B.rest_pose()
    pose.pos = -0.25
    z = lerp(1.0, 1.10, ease_in_out(lt / dur))
    S = EXT_S * z
    ox = EXT_OX - 120 * (z - 1) * 4
    gy = EXT_GY + 40 * (z - 1) * 4
    cam_x = 0.0
    ext_frame(ctx, 40, pose, cam_x, S, ox, gy, -0.01)
    a = fade(lt, 0.3, dur - 2.6, 0.4, 0.4)
    rear = -0.25 - C.CAR_LEN

    def W2P(x, zz):
        return (ox + (rear + x - cam_x) * S, gy - zz * S)
    callout(ctx, W2P(2.28, 1.27), 140, 170, "Adult male driver", "≈1.78 m · 78 kg · normal seated posture", a)
    callout(ctx, W2P(2.22, 1.11), 140, 290, "3-point seatbelt", "pretensioner + load limiter (≈5 kN)", a * smooth((lt - 0.4) / 0.4))
    callout(ctx, W2P(2.70, 1.12), 760, 170, "Frontal airbag", "in steering wheel hub", a * smooth((lt - 0.8) / 0.4))
    callout(ctx, (ox + 0.4 * S, gy - 1.6 * S), 1500, 130, "Rigid concrete barrier", "full-width, 100 % frontal overlap",
            a * smooth((lt - 1.2) / 0.4))
    callout(ctx, W2P(1.6, 0.7), 140, 420, "Modern compact car", "≈1,500 kg · crumple zone in front", a * smooth((lt - 1.6) / 0.4))
    # energy panel
    a2 = fade(lt, dur - 2.6, dur, 0.5, 0.4)
    if a2 > 0:
        panel(ctx, 1080, 90, 800, 420, 0.94 * a2)
        text(ctx, "Kinetic energy grows with the SQUARE of speed", 1110, 140, 26, WHITE, a2, bold=True)
        text(ctx, "E = ½ · m · v²   →   double the speed = 4× the energy", 1110, 178, 21, GREY, a2, mono=True)
        for i, k in enumerate(P.SPEEDS):
            m = METRICS[k]
            y = 230 + i * 66
            f = ease_out((lt - (dur - 2.4) - i * 0.15) / 0.6)
            text(ctx, f"{k} km/h", 1110, y + 28, 24, SPEED_COL[k], a2, bold=True)
            ww = 470 * m['energy_ratio'] / 25 * f
            ctx.save()
            rrect(ctx, 1240, y + 6, max(ww, 8), 30, 6)
            ctx.set_source_rgba(*SPEED_COL[k], 0.9 * a2)
            ctx.fill()
            ctx.restore()
            text(ctx, f"{m['energy_ratio']:.0f}×  ({m['energy_kj']:.0f} kJ)", 1240 + max(ww, 8) + 12, y + 30, 21, WHITE,
                 a2 * f, bold=True)
    hud_disclaimer(ctx)
    seg_fade(ctx, lt, dur, 0.4, 0.3)


def scene_approach(ctx, lt, dur, fi, kmh):
    v = kmh / 3.6
    t_imp = dur - 0.40
    d = SIMS[kmh]
    t_sim = lt - t_imp
    pose = B.pose_at(d, t_sim)
    front_x = (v * t_sim) if t_sim <= 0 else (pose.pos - pose.deform)
    car_c = front_x - 2.25
    track = car_c + 480 / EXT_S
    w = smooth((lt - (t_imp - 0.75)) / 0.75)
    cam_x = lerp(track, 0.0, w)
    # camera velocity for streaks
    cam_v = v * (1 - w) if t_sim < 0 else 0.0
    rel_v = (v - cam_v) if t_sim < 0 else 0.0
    shake = (0, 0)
    if t_sim > 0:
        amp = 4 + kmh * 0.12
        decay = math.exp(-t_sim * 18)
        shake = (amp * decay * math.sin(fi * 2.1), amp * decay * math.cos(fi * 2.9))
    wheel_angle = -front_x / C.TIRE_R
    ext_frame(ctx, kmh, pose, cam_x, EXT_S, EXT_OX, EXT_GY, t_sim, wheel_angle,
              blur=cam_v / 45.0, ghost=rel_v / 60.0 if rel_v > 1 else 0.0, shake=shake)
    # title card
    a = fade(lt, 0.0, t_imp - 0.15, 0.25, 0.3)
    if a > 0:
        col = SPEED_COL[kmh]
        panel(ctx, W / 2 - 330, 150, 660, 210, 0.75 * a, border=col, border_a=0.6)
        text(ctx, f"TEST {TEST_NO[kmh]} OF 4", W / 2, 205, 24, GREY, a, bold=True, align='center', spacing=3)
        text(ctx, f"{kmh} km/h", W / 2, 300, 96, col, a, bold=True, align='center')
        text(ctx, "approach · real time", W / 2, 342, 22, WHITE, a * 0.8, align='center')
    speed_badge(ctx, kmh, 1.0 - a)
    hud_disclaimer(ctx)
    # flash
    if t_sim > 0:
        fl = max(0.0, 0.85 * math.exp(-t_sim * 25))
        fade_overlay(ctx, fl, (1, 1, 1))
    seg_fade(ctx, lt, dur, 0.2, 0.18, col=(1, 1, 1))


def scene_ext_slow(ctx, lt, dur, fi, kmh):
    d = SIMS[kmh]
    T0, T1 = -0.004, 0.140
    run = dur - 0.25
    t_sim = T0 + (T1 - T0) * clamp(lt / run)
    pose = B.pose_at(d, t_sim)
    z = lerp(1.0, 1.18, ease_in_out(lt / dur))
    S = EXT_S * z
    ox = EXT_OX - 60 * (z - 1) * 5
    gy = EXT_GY + 10 * (z - 1) * 5
    A = pose.A / 9.81 if t_sim > 0 else 0
    shake = (0.0, min(6.0, A * 0.08) * math.sin(fi * 3.3))
    ext_frame(ctx, kmh, pose, 0.0, S, ox, gy, t_sim, shake=shake)
    rate = f"1,000 fps · ×1/{round(run / (T1 - T0))} speed"
    hud_camera(ctx, "EXTERIOR · SIDE VIEW", rate, fi)
    speed_badge(ctx, kmh)
    hud_timecode(ctx, t_sim)
    # crush readout
    cm = pose.deform * 100 if t_sim > 0 else 0
    panel(ctx, 1450, 900, 434, 96, 0.72)
    bar_gauge(ctx, 1472, 936, 390, "FRONT-END CRUSH", cm, 110, "cm", SPEED_COL[kmh])
    text(ctx, f"decel. now {pose.A / 9.81:3.0f} g · peak {peak_upto(kmh, 'A', t_sim, 1 / 9.81):3.0f} g", 1472, 984, 18, GREY, 1.0, mono=True)
    hud_disclaimer(ctx)
    fl = max(0.0, 1 - lt / 0.3)
    fade_overlay(ctx, fl, (1, 1, 1))
    seg_fade(ctx, lt, dur, 0.0, 0.22)


CAB_S, CAB_OX, CAB_OY = 760, 800, 750


def event_list(kmh):
    d = SIMS[kmh]
    t = d['t']
    ev = [(0.0, "Impact: the front structure begins to crush")]
    ev.append((0.008, "Pretensioner pulls the belt tight"))
    if d['t_deploy'] is not None:
        ev.append((d['t_deploy'], "Airbag fires and inflates in ≈30 ms"))
    else:
        ev.append((0.016, "Airbag not deployed: below the typical threshold for a belted driver (vehicle-dependent)"))
    i = np.argmax(d['F_sb'] >= 4990)
    if d['F_sb'][i] >= 4990:
        ev.append((t[i], "Load limiter lets the belt pay out to cap chest force (≈5 kN)"))
    i = np.argmax(d['foot_shift'] > 0.02)
    if d['foot_shift'][i] > 0.02:
        ev.append((t[i], "Footwell and dashboard are pushed into the cabin"))
    i = np.argmax(d['F_bag_h'] > 30)
    if d['F_bag_h'][i] > 30:
        ev.append((t[i], "Head meets the airbag"))
    i = np.argmax(d['F_hard'] > 500)
    if d['F_hard'][i] > 500:
        ev.append((t[i], "Airbag bottoms out: contact with the steering wheel"))
    i = int(np.argmax(d['head_exc']))
    ev.append((t[i], f"Maximum head travel: {d['head_exc'][i] * 100:.0f} cm forward"))
    ev.append((min(t[i] + 0.035, 0.175), "Rebound back into the seat"))
    ev.sort(key=lambda e: e[0])
    return ev


EVENTS = {k: event_list(k) for k in P.SPEEDS}


def event_chip(ctx, kmh, t_sim, lt):
    evs = [e for e in EVENTS[kmh] if e[0] <= t_sim + 1e-6]
    if not evs:
        return
    t_e, msg = evs[-1]
    age = t_sim - t_e
    a = smooth(age / 0.006)
    tw = text_width(ctx, msg, 25, True) + 40
    panel(ctx, 380, 984, tw, 62, 0.8 * a, border=SPEED_COL[kmh], border_a=0.7)
    text(ctx, f"{t_e * 1000:3.0f} ms", 400, 1003, 15, SPEED_COL[kmh], a, bold=True, mono=True)
    text(ctx, msg, 400, 1034, 25, WHITE, a, bold=True)


def scene_cabin(ctx, lt, dur, fi, kmh):
    d = SIMS[kmh]
    T0, T1 = -0.010, 0.190
    run = dur - 0.2
    t_sim = T0 + (T1 - T0) * clamp(lt / run)
    pose = B.pose_at(d, t_sim)
    rig = B.Rig(pose)
    background(ctx, (0.07, 0.08, 0.1), (0.02, 0.02, 0.03), grid=False)
    A = pose.A / 9.81 if t_sim > 0 else 0
    sh = min(5.0, A * 0.06)
    z = lerp(1.0, 1.06, ease_in_out(lt / dur))
    set_world(ctx, CAB_OX + sh * math.sin(fi * 2.7), CAB_OY + sh * math.cos(fi * 3.1), CAB_S * z)
    draw_cabin_scene(ctx, pose, rig, show_front=False)
    ctx.identity_matrix()
    hud_camera(ctx, "ON-BOARD SIDE VIEW · door removed for visibility",
               f"1,000 fps · ×1/{round(run / (T1 - T0))} speed", fi)
    speed_badge(ctx, kmh)
    hud_timecode(ctx, t_sim)
    # gauges
    panel(ctx, 1430, 760, 454, 244, 0.75)
    bar_gauge(ctx, 1452, 800, 410, "VEHICLE DECELERATION", A, 75, "g", SPEED_COL[kmh],
              peak=peak_upto(kmh, 'A', t_sim, 1 / 9.81))
    bar_gauge(ctx, 1452, 860, 410, "SEATBELT FORCE (CHEST)", pose.F_sb / 1000, 6, "kN", SPEED_COL[kmh], fmt="{:.1f}",
              peak=peak_upto(kmh, 'F_sb', t_sim, 1e-3))
    bar_gauge(ctx, 1452, 920, 410, "HEAD FORWARD TRAVEL", max(0.0, pose.head_exc * 100), 50, "cm", SPEED_COL[kmh],
              peak=peak_upto(kmh, 'head_exc', t_sim, 100))
    text(ctx, "white tick = peak so far", 1868, 990, 14, GREY, 0.8, align='right')
    event_chip(ctx, kmh, t_sim, lt)
    hud_disclaimer(ctx)
    seg_fade(ctx, lt, dur, 0.22, 0.22)


AN_S, AN_OX, AN_OY = 770, 720, 815
LABELS = [
    # key, title, sub, screen pos (x, y), appear (s)
    ('brain', "Brain", "keeps moving inside the skull", (60, 215), 0.3),
    ('neck', "Cervical spine", "flexes as the head whips forward", (60, 345), 0.6),
    ('lungs', "Lungs", "", (60, 460), 0.9),
    ('heart', "Heart & aorta", "swing on their attachments", (60, 565), 1.2),
    ('liver', "Liver", "heavy organ, lags behind the ribs", (60, 690), 1.5),
    ('belt', "Seatbelt load path", "ribcage, collarbone & pelvis", (60, 830), 1.8),
]


class HeadOnly:
    """Fake rig with identity head frame for the skull-fixed brain inset."""
    def __init__(self):
        self.ps = 0.0
        self.sp, self.cp = 0.0, 1.0

    def Hd(self, x, y):
        return (x, y)

    def Hl(self, pts, off=(0.0, 0.0), rot=0.0, centre=(0.0, 0.0)):
        c, s = math.cos(rot), math.sin(rot)
        out = []
        for x, y in pts:
            if rot:
                dx, dy = x - centre[0], y - centre[1]
                x, y = centre[0] + dx * c - dy * s, centre[1] + dx * s + dy * c
            out.append((x + off[0], y + off[1]))
        return out


def brain_inset(ctx, pose, cx, cy, r, kmh, alpha=1.0):
    ctx.save()
    ctx.identity_matrix()
    ctx.arc(cx, cy, r, 0, 2 * math.pi)
    ctx.set_source_rgba(0.01, 0.03, 0.07, 0.95 * alpha)
    ctx.fill_preserve()
    ctx.set_source_rgba(*SPEED_COL[kmh], 0.8 * alpha)
    ctx.set_line_width(3)
    ctx.stroke_preserve()
    ctx.clip()
    set_world(ctx, cx - 0.008 * 1450, cy + 0.228 * 1450, 1450)
    hp = B.Pose()
    hp.__dict__.update(pose.__dict__)
    bx, by = pose.org['brain']
    hp.org = dict(pose.org)
    hp.org['brain'] = (bx * 1.6, by * 1.6)
    hp.brain_rot = pose.brain_rot * 1.4
    B.draw_skull_brain(ctx, hp, HeadOnly(), alpha, True)
    ctx.restore()
    text(ctx, "BRAIN INSIDE SKULL", cx, cy - r - 44, 20, WHITE, alpha, bold=True, align='center', spacing=1)
    text(ctx, "skull-fixed view · motion exaggerated", cx, cy - r - 18, 16, GREY, alpha, align='center')
    mm = math.hypot(*pose.org['brain_raw']) * 1000 if 'brain_raw' in pose.org else None


CHARTS = [
    ('A', "Vehicle deceleration", "g", 75, lambda d: d['A'] / 9.81),
    ('head', "Head forward travel", "cm", 50, lambda d: np.maximum(d['head_exc'], 0) * 100),
    ('belt', "Seatbelt force", "kN", 6, lambda d: d['F_sb'] / 1000),
]


def mini_chart(ctx, x, y, w, h, title, unit, vmax, fn, kmh, t_sim, alpha=1.0):
    panel(ctx, x - 14, y - 40, w + 28, h + 66, 0.75 * alpha, r=10)
    text(ctx, title, x, y - 14, 19, WHITE, alpha, bold=True)
    text(ctx, f"0–{vmax} {unit}", x + w, y - 14, 15, GREY, alpha, align='right', mono=True)
    T_MAX = 0.18

    def P_(tt, vv):
        return (x + w * tt / T_MAX, y + h - h * clamp(vv / vmax))
    ctx.save()
    ctx.identity_matrix()
    ctx.set_source_rgba(1, 1, 1, 0.12 * alpha)
    ctx.set_line_width(1)
    for k in range(5):
        yy = y + h * k / 4
        ctx.move_to(x, yy + 0.5)
        ctx.line_to(x + w, yy + 0.5)
    ctx.stroke()
    # ghosts of earlier tests
    order = list(P.SPEEDS)
    for k in order[:order.index(kmh)]:
        dk = SIMS[k]
        vals = fn(dk)
        tt = dk['t']
        m = tt <= T_MAX
        ctx.move_to(*P_(tt[0], vals[0]))
        for a_, b_ in zip(tt[m][::2], vals[m][::2]):
            ctx.line_to(*P_(a_, b_))
        ctx.set_source_rgba(*SPEED_COL[k], 0.45 * alpha)
        ctx.set_line_width(2)
        ctx.stroke()
    d = SIMS[kmh]
    vals = fn(d)
    tt = d['t']
    m = tt <= min(max(t_sim, 0.0), T_MAX)
    if m.sum() > 1:
        ctx.move_to(*P_(tt[0], vals[0]))
        for a_, b_ in zip(tt[m], vals[m]):
            ctx.line_to(*P_(a_, b_))
        ctx.set_source_rgba(*SPEED_COL[kmh], alpha)
        ctx.set_line_width(3.5)
        ctx.stroke()
        cx, cy = P_(tt[m][-1], vals[m][-1])
        ctx.arc(cx, cy, 6, 0, 2 * math.pi)
        ctx.fill()
    ctx.restore()
    for k in range(0, 181, 60):
        text(ctx, f"{k} ms" if k == 180 else f"{k}", x + w * k / 180, y + h + 20, 13, GREY, alpha,
             align='right' if k == 180 else 'center', mono=True)


def scene_anatomy(ctx, lt, dur, fi, kmh):
    d = SIMS[kmh]
    T0, T1 = 0.0, 0.180
    run = 4.0
    t_sim = T0 + (T1 - T0) * clamp(lt / run)
    pose = B.pose_at(d, t_sim)
    rig = B.Rig(pose)
    background(ctx, (0.02, 0.06, 0.12), (0.0, 0.01, 0.03))
    ctx.save()
    ctx.rectangle(0, 0, 1290, H)
    ctx.clip()
    set_world(ctx, AN_OX, AN_OY, AN_S)
    draw_cabin_scene(ctx, pose, rig, xray=True)
    anchors = {k: ctx.user_to_device(*v) for k, v in B.anchor_points(rig, pose).items()}
    ctx.restore()
    ctx.identity_matrix()
    for key, title, sub, (tx, ty), t_app in LABELS:
        a = smooth((lt - t_app) / 0.35) * (1 - smooth((lt - 3.0) / 0.3))
        if a > 0:
            callout(ctx, anchors[key], tx, ty, title, sub or None, a, col=(0.6, 0.85, 1.0))
    # right column
    brain_inset(ctx, pose, 1600, 265, 172, kmh)
    for j, (key, title, unit, vmax, fn) in enumerate(CHARTS):
        mini_chart(ctx, 1340, 520 + j * 182, 520, 100, title, unit, vmax, fn, kmh, t_sim)
    hud_camera(ctx, "ANATOMICAL VIEW · transparent body", f"same impact · ×1/{round(run / (T1 - T0))} speed", fi)
    speed_badge(ctx, kmh, x=1278, y=24, small=True)
    # results
    a = smooth((lt - 3.1) / 0.4)
    if a > 0:
        m = METRICS[kmh]
        rows = [("Peak vehicle deceleration", f"{m['peak_decel_g']:.0f} g"),
                ("Front-end crush", f"{m['crush_m'] * 100:.0f} cm"),
                ("Head forward travel", f"{m['head_exc_cm']:.0f} cm"),
                ("Neck flexion (max)", f"{m['neck_flex_deg']:.0f}°"),
                ("Cabin intrusion (footwell)", "none" if m['foot_intr_cm'] < 1 else f"{m['foot_intr_cm']:.0f} cm"),
                ("Airbag", "deployed" if m['airbag'] else "not deployed"),
                ("Contact through airbag", "yes" if m['hard_contact'] else "no")]
        x0, y0 = 40, 300
        panel(ctx, x0, y0, 500, 52 + 36 * len(rows), 0.88 * a, border=SPEED_COL[kmh], border_a=0.8)
        text(ctx, f"RESULT · {kmh} km/h (model estimate)", x0 + 20, y0 + 36, 21, SPEED_COL[kmh], a, bold=True)
        for i, (k_, v_) in enumerate(rows):
            yy = y0 + 76 + i * 36
            text(ctx, k_, x0 + 20, yy, 19, GREY, a)
            text(ctx, v_, x0 + 480, yy, 21, WHITE, a, bold=True, align='right')
    hud_timecode(ctx, t_sim, x=1310 + 30, y=1032) if False else None
    text(ctx, f"t = {t_sim * 1000:+06.1f} ms", 1290 - 20, 1040, 26, WHITE, 1.0, mono=True, bold=True, align='right')
    text(ctx, "Organ motion relative to the skeleton is exaggerated for visibility", 40, 1040, 17, GREY, 0.9)
    seg_fade(ctx, lt, dur, 0.22, 0.25)


def scene_grid(ctx, lt, dur, fi):
    background(ctx, (0.02, 0.05, 0.1), (0.0, 0.01, 0.03))
    run = dur - 1.3
    t_sim = 0.15 * clamp((lt - 0.4) / run)
    S = 440
    for i, k in enumerate(P.SPEEDS):
        qx, qy = (i % 2) * 960, (i // 2) * 540
        pose = B.pose_at(SIMS[k], t_sim)
        rig = B.Rig(pose)
        ctx.save()
        ctx.identity_matrix()
        ctx.rectangle(qx + 6, qy + 6, 948, 528)
        ctx.clip()
        set_world(ctx, qx + 410, qy + 392, S)
        draw_cabin_scene(ctx, pose, rig, xray=True, detail=False)
        ctx.restore()
        ctx.save()
        ctx.identity_matrix()
        rrect(ctx, qx + 6, qy + 6, 948, 528, 12)
        ctx.set_source_rgba(*SPEED_COL[k], 0.7)
        ctx.set_line_width(3)
        ctx.stroke()
        ctx.restore()
        panel(ctx, qx + 20, qy + 26, 214, 58, 0.8, border=SPEED_COL[k], border_a=0.7)
        text(ctx, f"{k} km/h", qx + 127, qy + 67, 34, SPEED_COL[k], 1.0, bold=True, align='center')
        panel(ctx, qx + 650, qy + 26, 290, 90, 0.75)
        text(ctx, "max head travel", qx + 666, qy + 56, 16, GREY)
        text(ctx, f"{peak_upto(k, 'head_exc', t_sim, 100):3.0f} cm", qx + 924, qy + 58, 24, WHITE, bold=True,
             align='right', mono=True)
        text(ctx, "peak vehicle decel.", qx + 666, qy + 96, 16, GREY)
        text(ctx, f"{peak_upto(k, 'A', t_sim, 1 / 9.81):3.0f} g", qx + 924, qy + 98, 24, WHITE, bold=True,
             align='right', mono=True)
    panel(ctx, W / 2 - 215, H / 2 - 25, 430, 50, 0.9)
    text(ctx, "SAME MOMENT", W / 2 - 196, H / 2 + 7, 15, GREY, 1.0, bold=True, spacing=1.5)
    text(ctx, f"t = {t_sim * 1000:+06.1f} ms", W / 2 + 196, H / 2 + 10, 28, WHITE, 1.0, bold=True,
         align='right', mono=True)
    seg_fade(ctx, lt, dur, 0.3, 0.3)


def scene_chart(ctx, lt, dur, fi):
    background(ctx)
    a = fade(lt, 0, dur, 0.4, 0.4)
    text(ctx, "What changes with speed? (model estimates)", 80, 110, 46, WHITE, a, bold=True)
    text(ctx, "Same car, same driver, same barrier — only the impact speed differs", 80, 155, 24, GREY, a)
    metrics = [
        ("Kinetic energy", lambda m: m['energy_ratio'], 25, lambda v: f"{v:.0f}×"),
        ("Peak vehicle deceleration", lambda m: m['peak_decel_g'], 75, lambda v: f"{v:.0f} g"),
        ("Head forward travel", lambda m: m['head_exc_cm'], 50, lambda v: f"{v:.0f} cm"),
        ("Neck flexion", lambda m: m['neck_flex_deg'], 80, lambda v: f"{v:.0f}°"),
        ("Cabin intrusion (footwell)", lambda m: m['foot_intr_cm'], 30, lambda v: f"{v:.0f} cm"),
    ]
    x0, y0 = 80, 220
    colw = 350
    for j, (name, fn, vmax, fmt) in enumerate(metrics):
        cx = x0 + j * (colw + 2)
        aj = a * smooth((lt - 0.3 - j * 0.25) / 0.4)
        panel(ctx, cx, y0, colw - 16, 700, 0.6 * aj, r=12)
        lines = wrap(ctx, name, 24, colw - 50, True)
        for li, ln in enumerate(lines):
            text(ctx, ln, cx + 18, y0 + 44 + li * 30, 24, WHITE, aj, bold=True)
        base = y0 + 650
        maxh = 470
        for i, k in enumerate(P.SPEEDS):
            v = fn(METRICS[k])
            f = ease_out((lt - 0.6 - j * 0.25 - i * 0.12) / 0.7)
            bh = maxh * clamp(v / vmax) * f
            bx = cx + 22 + i * 76
            ctx.save()
            rrect(ctx, bx, base - max(bh, 4), 56, max(bh, 4), 6)
            ctx.set_source_rgba(*SPEED_COL[k], 0.92 * aj)
            ctx.fill()
            ctx.restore()
            text(ctx, fmt(v * f) if v > 0 else ("0" if 'intrusion' not in name else "none"), bx + 28,
                 base - max(bh, 4) - 10, 19, WHITE, aj * f if v > 0 else aj, bold=True, align='center')
            text(ctx, f"{k}", bx + 28, base + 30, 20, SPEED_COL[k], aj, bold=True, align='center')
        text(ctx, "km/h", cx + colw / 2 - 8, base + 56, 16, GREY, aj, align='center')
    a2 = a * smooth((lt - 2.8) / 0.5)
    text(ctx, "Airbag: not deployed at 20 km/h (belted) · deployed at 40, 80, 100 km/h      "
              "Contact through the airbag: only at 80 and 100 km/h", W / 2, 990, 22, (1.0, 0.85, 0.5), a2,
         align='center', bold=True)
    hud_disclaimer(ctx, a)


def scene_end(ctx, lt, dur, fi):
    background(ctx)
    a = fade(lt, 0, dur, 0.5, 0.6)
    text(ctx, "Key takeaways", 140, 180, 54, WHITE, a, bold=True)
    pts = [
        "Energy rises with the square of speed: 100 km/h carries 25× the energy of 20 km/h.",
        "Seatbelt and airbag work together: they spread the load over the strong ribcage and pelvis",
        "and slow the body over a longer distance and time.",
        "At higher speeds the restraints reach their limits: more forward travel, cabin intrusion",
        "and contact through the airbag.",
        "Organs and the brain keep moving after the skeleton is stopped; this relative motion is",
        "a key injury mechanism.",
    ]
    bullets = {0, 1, 3, 5}
    y = 280
    for i, s in enumerate(pts):
        ai = a * smooth((lt - 0.3 - i * 0.18) / 0.4)
        if i in bullets:
            y += 26
            ctx.save()
            ctx.arc(160, y - 9, 7, 0, 2 * math.pi)
            ctx.set_source_rgba(*ACCENT, ai)
            ctx.fill()
            ctx.restore()
        text(ctx, s, 190, y, 30, WHITE if i in bullets else lerpc(WHITE, GREY, 0.2), ai)
        y += 46
    a2 = a * smooth((lt - 1.6) / 0.5)
    panel(ctx, 140, 790, 1640, 150, 0.7 * a2, border=(1.0, 0.85, 0.5), border_a=0.6)
    text(ctx, "This is an educational illustration, not a scientifically validated prediction of specific injuries.",
         W / 2, 845, 26, (1.0, 0.85, 0.5), a2, bold=True, align='center')
    text(ctx, "Motion comes from a simplified physics model (vehicle crush, belt, airbag, body segments, organs);",
         W / 2, 885, 21, GREY, a2, align='center')
    text(ctx, "values are illustrative and vary widely between real vehicles, seat positions and people.",
         W / 2, 915, 21, GREY, a2, align='center')
    text(ctx, "Always wear your seatbelt · keep ≈25 cm between chest and steering wheel", W / 2, 1010, 24, ACCENT,
         a2, bold=True, align='center')


# ====================================================================== timeline
def build_timeline():
    segs = [(scene_title, 4.5, {}), (scene_setup, 6.0, {})]
    for k in P.SPEEDS:
        segs += [(scene_approach, 1.85, {'kmh': k}),
                 (scene_ext_slow, 2.6, {'kmh': k}),
                 (scene_cabin, 5.0, {'kmh': k}),
                 (scene_anatomy, 4.6, {'kmh': k})]
    segs += [(scene_grid, 7.0, {}), (scene_chart, 6.0, {}), (scene_end, 5.0, {})]
    out = []
    t = 0.0
    for fn, dur, kw in segs:
        out.append((t, dur, fn, kw))
        t += dur
    return out, t


TIMELINE, TOTAL = build_timeline()
NFRAMES = int(round(TOTAL * FPS))


def segment_at(t):
    for s0, dur, fn, kw in TIMELINE:
        if t < s0 + dur:
            return s0, dur, fn, kw
    return TIMELINE[-1]


def render_frame(i):
    t = (i + 0.5) / FPS
    s0, dur, fn, kw = segment_at(t)
    surf, ctx = new_surface()
    ctx.set_source_rgb(0, 0, 0)
    ctx.paint()
    fn(ctx, t - s0, dur, i, **kw)
    ctx.identity_matrix()
    post(ctx, i, vignette=0.45)
    surf.flush()
    return bytes(surf.get_data())


def main(out_path, audio_path=None, start=0, count=None, workers=4):
    count = NFRAMES - start if count is None else count
    cmd = ['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'bgra', '-s', f'{W}x{H}',
           '-r', str(FPS), '-i', '-']
    if audio_path:
        cmd += ['-i', audio_path, '-c:a', 'aac', '-b:a', '192k', '-shortest']
    cmd += ['-c:v', 'libx264', '-preset', 'medium', '-crf', '18', '-pix_fmt', 'yuv420p',
            '-movflags', '+faststart', out_path]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    t0 = time.time()
    with Pool(workers) as pool:
        for n, buf in enumerate(pool.imap(render_frame, range(start, start + count), chunksize=4)):
            proc.stdin.write(buf)
            if n % 150 == 0:
                print(f"frame {start + n}/{NFRAMES}  {time.time() - t0:.0f}s", flush=True)
    proc.stdin.close()
    proc.wait()
    print(f"done {count} frames in {time.time() - t0:.0f}s -> {out_path}")


if __name__ == '__main__':
    print(f"total {TOTAL:.1f}s, {NFRAMES} frames")
    if len(sys.argv) > 1 and sys.argv[1] == 'stills':
        outdir = sys.argv[2]
        os.makedirs(outdir, exist_ok=True)
        for tt in [float(x) for x in sys.argv[3:]]:
            i = int(tt * FPS)
            buf = render_frame(i)
            s = cairo.ImageSurface.create_for_data(bytearray(buf), cairo.FORMAT_ARGB32, W, H)
            s.write_to_png(os.path.join(outdir, f"f_{tt:05.1f}.png"))
        sys.exit(0)
    out = sys.argv[1] if len(sys.argv) > 1 else 'out.mp4'
    audio = sys.argv[2] if len(sys.argv) > 2 else None
    main(out, audio)
