"""Simplified crash physics for an educational frontal rigid-barrier comparison.

Everything here is a deliberately simple, physically-motivated model:
  * vehicle: bilinear crush stiffness (crumple zone, then stiffer structure),
    elastic unloading -> small rebound
  * occupant: 3-DOF planar model (pelvis translation, torso pitch, head pitch)
    in the vehicle frame, loaded by the crash pulse, lap belt, elasto-plastic
    shoulder belt with pretensioner + load limiter, knee bolster, airbag
    (ellipse, inflating/venting) and steering-wheel rim (hard contact)
  * organs: damped oscillators driven by the acceleration of their housing
    (brain in skull, heart/lungs/liver/... in thorax/abdomen)

It is NOT a validated injury model. Numbers are illustrative.
"""
import math
import numpy as np

G = 9.81
DT = 2.0e-5          # integration step [s]
T_END = 0.240        # simulated duration [s]
SAMPLE_DT = 0.0005   # stored sample spacing [s]

# ---------------------------------------------------------------- geometry
# Vehicle-interior frame, metres. Origin = driver's hip joint (H-point) at t=0,
# x forward (toward barrier), z up.
L_T = 0.52           # hip joint -> T1 (base of neck) along torso axis
L_H = 0.20           # T1 -> head centre of mass
THETA0 = math.radians(-22.0)   # torso axis from vertical (negative = reclined)
PSI0 = math.radians(12.0)      # T1->head line from vertical
STERNUM_LOCAL = (0.20, 0.36)   # torso-local (u forward, v along axis)
CHEST_PTS = [(0.205, 0.40), (0.21, 0.31), (0.195, 0.20)]
FACE_PTS = [(0.125, 0.20), (0.105, 0.27), (0.105, 0.09), (0.06, 0.315), (-0.01, 0.335)]   # head-local
HEAD_R = 0.10

WHEEL_HUB = (0.42, 0.35)
WHEEL_BOTTOM = (0.485, 0.165)
WHEEL_TOP = (0.355, 0.535)
ANKLE0 = (0.78, -0.22)
KNEE_GAP = 0.105


def torso_to_world(q, u, v):
    xp, th = q[0], q[1]
    s, c = math.sin(th), math.cos(th)
    return (xp + v * s + u * c, v * c - u * s)


def t1_world(q):
    return torso_to_world(q, 0.0, L_T)


def head_to_world(q, x, y):
    tx, tz = t1_world(q)
    ps = q[2]
    s, c = math.sin(ps), math.cos(ps)
    return (tx + x * c + y * s, tz - x * s + y * c)


# ------------------------------------------------------------- vehicle
class VehicleModel:
    M = 1500.0
    K1 = 850e3
    C1 = 0.65
    K2 = 1.5 * 850e3
    KU = 50 * 850e3
    DAMP = 6.0e3


def simulate_vehicle(v0):
    """Return arrays t, decel (m/s^2, +ve = slowing), vel, deformation, position.

    position = forward travel of the vehicle body since first contact;
    deformation = current front-end crush (stays after separation).
    """
    vm = VehicleModel
    n = int(T_END / DT) + 1
    t = np.arange(n) * DT
    a = np.zeros(n)
    vel = np.zeros(n)
    deform = np.zeros(n)
    pos = np.zeros(n)
    s, v = 0.0, v0
    loading, cmax, fmax, contact, c_sep = True, 0.0, 0.0, True, 0.0
    for i in range(n):
        f = 0.0
        if contact:
            c = s
            if loading:
                if c <= vm.C1:
                    f = vm.K1 * c
                else:
                    f = vm.K1 * vm.C1 + vm.K2 * (c - vm.C1)
                f = max(f + vm.DAMP * v, 0.0)
                if v <= 0.0:
                    loading = False
                    cmax, fmax = c, f
            if not loading:
                f = fmax - vm.KU * (cmax - c)
                if f <= 0.0:
                    f = 0.0
                    contact = False
                    c_sep = c
        acc = f / vm.M
        a[i], vel[i], pos[i] = acc, v, s
        deform[i] = s if contact else c_sep
        v -= acc * DT
        s += v * DT
    return t, a, vel, deform, pos


# ------------------------------------------------------------- occupant
class Occ:
    m_p, m_t, m_h = 30.0, 30.0, 4.8
    l_c = 0.28
    I_t, I_h = 1.0, 0.022
    k_lap, c_lap = 190e3, 1500.0
    k_knee, c_knee = 260e3, 1500.0
    k_sb, c_sb = 70e3, 500.0
    sb_limit = 5.0e3
    k_back, c_back = 9000.0, 300.0
    k_hip, c_hip = 300.0, 30.0
    k_neck, c_neck = 80.0, 7.0
    k_bag_c, F_bag_c = 32e3, 2.6e3
    k_bag_h, F_bag_h = 11e3, 1.7e3
    c_bag = 350.0
    k_hard = 450e3
    k_chin = 2600.0
    seat_damp = 350.0


def airbag_state(t, t_deploy, t_now_wheel_shift):
    """Airbag ellipse (cx, cz, rx, rz, venting factor) in interior frame."""
    if t_deploy is None or t < t_deploy:
        return None
    tau = t - t_deploy
    T_INF = 0.028
    f = min(1.0, tau / T_INF)
    f = f * f * (3 - 2 * f)
    vent = 1.0
    if tau > 0.060:
        vent = max(0.35, 1.0 - (tau - 0.060) / 0.180 * 0.65)
    size = f * (0.75 + 0.25 * vent) if tau > 0.060 else f
    hx, hz = WHEEL_HUB
    hx -= t_now_wheel_shift
    rx = 0.17 * size
    rz = 0.23 * size + 0.02 * f
    cx = hx - 0.15 * size - 0.01
    cz = hz + 0.09 * size
    return (cx, cz, max(rx, 1e-4), max(rz, 1e-4), vent, f)


def bag_penetration(bag, px, pz, r=0.0):
    cx, cz, rx, rz = bag[:4]
    dz = (pz - cz) / rz
    if abs(dz) >= 1.0:
        return 0.0
    xs = cx - rx * math.sqrt(1.0 - dz * dz)
    return px + r - xs


def wheel_rim_x(z, shift):
    (bx, bz), (tx, tz) = WHEEL_BOTTOM, WHEEL_TOP
    if z < bz - 0.02 or z > tz + 0.03:
        return None
    s = (z - bz) / (tz - bz)
    return bx + (tx - bx) * min(max(s, 0.0), 1.0) - shift


class Scenario:
    def __init__(self, kmh):
        self.kmh = kmh
        self.v0 = kmh / 3.6
        # belted driver: airbags typically use a higher threshold, so the
        # 20 km/h case is shown without deployment (vehicle dependent!)
        self.t_deploy = None if kmh < 25 else {40: 0.016, 80: 0.012, 100: 0.010}.get(kmh, 0.014)
        self.t_pretension = 0.008


def _headrest_x():
    q0 = (0.0, THETA0, PSI0)
    return head_to_world(q0, -0.108, 0.215)[0] - 0.035


HEADREST_X = None


def intrusion(crush):
    wheel = 0.30 * max(crush - 0.74, 0.0)
    knee = 0.55 * max(crush - 0.70, 0.0)
    foot = 0.75 * max(crush - 0.66, 0.0)
    return wheel, knee, foot


def simulate(kmh):
    global HEADREST_X
    if HEADREST_X is None:
        HEADREST_X = _headrest_x()
    sc = Scenario(kmh)
    tv, av, vv, cv, pv = simulate_vehicle(sc.v0)
    o = Occ
    n = len(tv)
    q = np.array([0.0, THETA0, PSI0])
    qd = np.zeros(3)
    sb_payout = 0.0
    sb_ref = torso_to_world(q, *STERNUM_LOCAL)[0]
    phi0 = PSI0 - THETA0

    face0 = [head_to_world(q, *p) for p in FACE_PTS]

    stride = int(round(SAMPLE_DT / DT))
    rec = {k: [] for k in (
        't', 'A', 'vel', 'crush', 'pos', 'xp', 'th', 'ps', 'F_sb', 'F_lap', 'F_bag_h',
        'F_bag_c', 'F_hard', 'bag', 'wheel_shift', 'knee_shift', 'foot_shift',
        'head_ax', 'head_az', 'chest_ax', 'chest_az', 'psidd', 'chest_defl',
        'neck_tau', 'qd_th', 'qd_ps')}

    prev_qd = qd.copy()
    for i in range(n):
        t = tv[i]
        A = av[i]
        crush = cv[i]
        w_sh, k_sh, f_sh = intrusion(crush)
        xp, th, ps = q
        xpd, thd, psd = qd
        sth, cth = math.sin(th), math.cos(th)
        sps, cps = math.sin(ps), math.cos(ps)

        # Jacobians (x row, z row) for inertial points
        J_p = np.array([[1.0, 0.0, 0.0], [0.0, 0.0, 0.0]])
        J_t = np.array([[1.0, o.l_c * cth, 0.0], [0.0, -o.l_c * sth, 0.0]])
        J_h = np.array([[1.0, L_T * cth, L_H * cps], [0.0, -L_T * sth, -L_H * sps]])
        jd_t = np.array([-o.l_c * sth * thd ** 2, -o.l_c * cth * thd ** 2])
        jd_h = np.array([-L_T * sth * thd ** 2 - L_H * sps * psd ** 2,
                         -L_T * cth * thd ** 2 - L_H * cps * psd ** 2])
        Mm = (o.m_p * J_p.T @ J_p + o.m_t * J_t.T @ J_t + o.m_h * J_h.T @ J_h)
        Mm[1, 1] += o.I_t
        Mm[2, 2] += o.I_h

        Q = np.zeros(3)
        # crash pulse pseudo-force (vehicle frame) + velocity terms
        Q += J_p.T @ np.array([o.m_p * A, 0.0])
        Q += J_t.T @ (np.array([o.m_t * A, 0.0]) - o.m_t * jd_t)
        Q += J_h.T @ (np.array([o.m_h * A, 0.0]) - o.m_h * jd_h)

        # lap belt + seat
        s_lap = 0.012 if t < sc.t_pretension else max(0.0, 0.012 - (t - sc.t_pretension) / 0.006 * 0.018)
        F_lap = 0.0
        if xp > s_lap:
            F_lap = o.k_lap * (xp - s_lap) + o.c_lap * max(xpd, 0.0)
            if xpd < 0:
                F_lap *= 0.35
        F_lap += o.seat_damp * xpd
        F_knee = 0.0
        if xp > KNEE_GAP - k_sh:
            F_knee = o.k_knee * (xp - (KNEE_GAP - k_sh)) + o.c_knee * max(xpd, 0.0)
        Q[0] -= F_lap + F_knee
        if xp < 0.0:   # seat back / cushion stops the pelvis on rebound
            Q[0] += -150e3 * xp - 1500.0 * min(xpd, 0.0)

        # shoulder belt (elasto-plastic with pretensioner + load limiter)
        sx, sz = torso_to_world(q, *STERNUM_LOCAL)
        J_s = np.array([1.0, STERNUM_LOCAL[1] * cth - STERNUM_LOCAL[0] * sth, 0.0])
        sxd = J_s @ qd
        slack = 0.022 if t < sc.t_pretension else max(-0.012, 0.022 - (t - sc.t_pretension) / 0.007 * 0.034)
        stretch = (sx - sb_ref) - slack - sb_payout
        F_sb = 0.0
        if stretch > 0:
            F_sb = o.k_sb * stretch + o.c_sb * max(sxd, 0.0)
            if F_sb > o.sb_limit:
                sb_payout += (F_sb - o.sb_limit) / o.k_sb
                F_sb = o.sb_limit
            if sxd < 0:
                F_sb *= 0.4
        Q -= J_s * F_sb

        # seat back / hip
        tau_t = -o.k_hip * (th - THETA0) - o.c_hip * thd
        if th < THETA0:
            tau_t += o.k_back * (THETA0 - th) - o.c_back * thd
        Q[1] += tau_t

        # neck (flexion positive), stiffening, chin-to-chest stop
        phi = ps - th
        phid = psd - thd
        dphi = phi - phi0
        k_eff = o.k_neck * (1.0 + 2.5 * min(abs(dphi), 1.2) ** 2)
        tau_n = -k_eff * dphi - o.c_neck * phid
        if dphi > math.radians(52):
            tau_n -= o.k_chin * (dphi - math.radians(52)) + 6.0 * max(phid, 0.0)
        if dphi < -math.radians(30):
            tau_n += o.k_chin * (-math.radians(30) - dphi)
        Q[2] += tau_n
        Q[1] -= tau_n

        # airbag + steering wheel contacts
        bag = airbag_state(t, sc.t_deploy, w_sh)
        F_bag_h = F_bag_c = F_hard = 0.0
        for (u, v) in CHEST_PTS:
            px, pz = torso_to_world(q, u, v)
            Jc = np.array([1.0, v * cth - u * sth, 0.0])
            vx = Jc @ qd
            f = 0.0
            if bag is not None:
                pen = bag_penetration(bag, px, pz)
                if pen > 0:
                    fb = min(o.k_bag_c * pen, o.F_bag_c * bag[4]) / 3.0 + o.c_bag * max(vx, 0) / 3
                    if vx < 0:
                        fb *= 0.3
                    f += fb
                    F_bag_c += fb
            rim = wheel_rim_x(pz, w_sh)
            if rim is not None:
                gap = 0.045 if bag is not None else 0.0
                pen2 = px - (rim - gap)
                if pen2 > 0:
                    fh = o.k_hard * pen2 + 2500 * max(vx, 0)
                    if vx < 0:
                        fh *= 0.3
                    f += fh
                    F_hard += fh
            Q -= Jc * f
        for (hx, hz) in FACE_PTS:
            px, pz = head_to_world(q, hx, hz)
            Jf = np.array([1.0, L_T * cth, -hx * sps + hz * cps])
            vx = Jf @ qd
            f = 0.0
            if bag is not None:
                pen = bag_penetration(bag, px, pz)
                if pen > 0:
                    fb = min(o.k_bag_h * pen, o.F_bag_h * bag[4]) / 3.0 + 0.4 * o.c_bag * max(vx, 0) / 3
                    if vx < 0:
                        fb *= 0.3
                    f += fb
                    F_bag_h += fb
            rim = wheel_rim_x(pz, w_sh)
            if rim is not None:
                gap = 0.05 if bag is not None else 0.0
                pen2 = px - (rim - gap)
                if pen2 > 0:
                    fh = 0.35 * o.k_hard * pen2 + 800 * max(vx, 0)
                    if vx < 0:
                        fh *= 0.3
                    f += fh
                    F_hard += fh
            Q -= Jf * f

        # head restraint (rebound)
        hbx, hbz = head_to_world(q, -0.108, 0.215)
        if hbx < HEADREST_X:
            Jb = np.array([1.0, L_T * cth, 0.108 * sps + 0.215 * cps])
            vb = Jb @ qd
            fr = 25e3 * (HEADREST_X - hbx) - 120.0 * min(vb, 0.0)
            Q += Jb * fr

        qdd = np.linalg.solve(Mm, Q)

        if i % stride == 0:
            # inertial (ground-frame) accelerations of head and chest
            a_h = J_h @ qdd + jd_h
            chest_a = J_t @ qdd + jd_t
            rec['t'].append(t)
            rec['A'].append(A)
            rec['vel'].append(vv[i])
            rec['crush'].append(crush)
            rec['pos'].append(pv[i])
            rec['xp'].append(xp)
            rec['th'].append(th)
            rec['ps'].append(ps)
            rec['F_sb'].append(F_sb)
            rec['F_lap'].append(F_lap + F_knee)
            rec['F_bag_h'].append(F_bag_h)
            rec['F_bag_c'].append(F_bag_c)
            rec['F_hard'].append(F_hard)
            rec['bag'].append(bag)
            rec['wheel_shift'].append(w_sh)
            rec['knee_shift'].append(k_sh)
            rec['foot_shift'].append(f_sh)
            rec['head_ax'].append(a_h[0] - A)
            rec['head_az'].append(a_h[1])
            rec['chest_ax'].append(chest_a[0] - A)
            rec['chest_az'].append(chest_a[1])
            rec['psidd'].append(qdd[2])
            rec['chest_defl'].append(min(0.070, F_sb / 190e3 + F_bag_c / 240e3 + F_hard / 300e3))
            rec['neck_tau'].append(tau_n)
            rec['qd_th'].append(thd)
            rec['qd_ps'].append(psd)

        qd = qd + qdd * DT
        q = q + qd * DT

    out = {k: (np.array(v) if k != 'bag' else v) for k, v in rec.items()}
    out['kmh'] = kmh
    out['t_deploy'] = sc.t_deploy
    out['face0'] = face0
    _organs(out)
    _metrics(out)
    return out


# ------------------------------------------------------------- organs
ORGAN_PARAMS = {
    # name: (natural frequency Hz, damping ratio, visual gain, visual clamp m)
    'brain': (45.0, 0.22, 2.2, 0.011),
    'heart': (16.0, 0.25, 0.9, 0.030),
    'lungs': (20.0, 0.30, 0.7, 0.018),
    'liver': (12.0, 0.22, 0.9, 0.038),
    'stomach': (11.0, 0.25, 0.8, 0.034),
    'bowel': (9.0, 0.30, 0.8, 0.036),
    'kidney': (18.0, 0.30, 0.8, 0.018),
}


def _oscillate(ax, az, rot, dt, f, zeta):
    w = 2 * math.pi * f
    n = len(ax)
    ux = uz = vx = vz = 0.0
    out = np.zeros((n, 2))
    sub = 20
    h = dt / sub
    for i in range(n):
        c, s = math.cos(rot[i]), math.sin(rot[i])
        # housing acceleration expressed in housing-local axes
        lx = ax[i] * c - az[i] * s
        lz = ax[i] * s + az[i] * c
        for _ in range(sub):
            axr = -lx - w * w * ux - 2 * zeta * w * vx
            azr = -lz - w * w * uz - 2 * zeta * w * vz
            vx += axr * h
            vz += azr * h
            ux += vx * h
            uz += vz * h
        out[i] = (ux, uz)
    return out


def _soft(u, gain, clamp):
    m = np.linalg.norm(u, axis=1, keepdims=True) + 1e-12
    mm = clamp * np.tanh(gain * m / clamp)
    return u / m * mm


def _organs(d):
    dt = SAMPLE_DT
    org = {}
    for name, (f, z, gain, clamp) in ORGAN_PARAMS.items():
        if name == 'brain':
            ax, az, rot = d['head_ax'], d['head_az'], d['ps']
        else:
            ax, az, rot = d['chest_ax'], d['chest_az'], d['th']
        raw = _oscillate(ax, az, rot, dt, f, z)
        org[name] = _soft(raw, gain, clamp)
        org[name + '_raw'] = raw
    # brain rotational lag relative to skull
    w = 2 * math.pi * 22.0
    zeta = 0.25
    b = bd = 0.0
    rot = np.zeros(len(dt * d['psidd']))
    for i, pdd in enumerate(d['psidd']):
        for _ in range(20):
            bdd = -pdd - w * w * b - 2 * zeta * w * bd
            bd += bdd * dt / 20
            b += bd * dt / 20
        rot[i] = b
    org['brain_rot'] = np.radians(10.0) * np.tanh(rot * 1.6 / np.radians(10.0))
    d['organs'] = org


def _metrics(d):
    q0 = np.array([0.0, THETA0, PSI0])
    hx0, hz0 = head_to_world(q0, 0.02, 0.20)
    hx = []
    cx = []
    for xp, th, ps in zip(d['xp'], d['th'], d['ps']):
        q = (xp, th, ps)
        hx.append(head_to_world(q, 0.02, 0.20)[0] - hx0)
        cx.append(torso_to_world(q, *STERNUM_LOCAL)[0])
    d['head_exc'] = np.array(hx)
    d['chest_exc'] = np.array(cx) - torso_to_world(q0, *STERNUM_LOCAL)[0]
    head_acc = np.hypot(d['head_ax'], d['head_az'])
    # light smoothing (simulated accelerometer filter)
    k = np.ones(5) / 5
    head_acc_f = np.convolve(head_acc, k, mode='same')
    m = {
        'kmh': d['kmh'],
        'energy_ratio': (d['kmh'] / 20.0) ** 2,
        'energy_kj': 0.5 * VehicleModel.M * (d['kmh'] / 3.6) ** 2 / 1000,
        'peak_decel_g': float(d['A'].max() / G),
        'crush_m': float(d['crush'].max()),
        'intrusion_cm': float(max(d['wheel_shift'].max(), d['foot_shift'].max()) * 100),
        'wheel_intr_cm': float(d['wheel_shift'].max() * 100),
        'foot_intr_cm': float(d['foot_shift'].max() * 100),
        'head_exc_cm': float(d['head_exc'].max() * 100),
        'chest_exc_cm': float(d['chest_exc'].max() * 100),
        'neck_flex_deg': float(math.degrees((d['ps'] - d['th']).max() - (PSI0 - THETA0))),
        'belt_kN': float(d['F_sb'].max() / 1000),
        'head_g': float(head_acc_f.max() / G),
        'chest_defl_mm': float(d['chest_defl'].max() * 1000),
        'hard_contact': bool(d['F_hard'].max() > 500),
        'airbag': d['t_deploy'] is not None,
        'stop_ms': float(d['t'][np.argmax(d['vel'] <= 0)] * 1000),
    }
    d['metrics'] = m


SPEEDS = (20, 40, 80, 100)


def run_all():
    return {k: simulate(k) for k in SPEEDS}


if __name__ == '__main__':
    import time
    for k in SPEEDS:
        t0 = time.time()
        d = simulate(k)
        m = d['metrics']
        print(f"{k:3d} km/h  ({time.time()-t0:.1f}s)  " + "  ".join(
            f"{a}={b:.1f}" if isinstance(b, float) else f"{a}={b}" for a, b in m.items() if a != 'kmh'))
