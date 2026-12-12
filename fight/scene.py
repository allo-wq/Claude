"""Fight choreography, arena, cameras and hit effects (uses fighters.py)."""
import bpy, math, random
from mathutils import Vector, Euler, Matrix

R = math.radians
scene = bpy.context.scene
random.seed(3)


def clean():
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in list(D.objects):
        D.objects.remove(o, do_unlink=True)
    for coll in (D.meshes, D.materials, D.armatures, D.cameras, D.lights, D.actions):
        for x in list(coll):
            coll.remove(x)
    scene.timeline_markers.clear()


# =================================================================== fighter
class Fighter:
    LOC = {"torso": "torso", "hl": "hand_ik.L", "hr": "hand_ik.R",
           "fl": "foot_ik.L", "fr": "foot_ik.R", "el": "elbow_pole.L", "er": "elbow_pole.R"}
    ROT = {"trot": "torso", "spine": "spine", "chest": "chest", "neck": "neck",
           "head": "head", "flrot": "foot_ik.L", "frrot": "foot_ik.R"}

    def __init__(self, rig, mats, x0, facing):
        self.rig, self.mats = rig, mats
        rig.location = (x0, 0, 0)
        rig.rotation_euler = (0, 0, R(90 if facing > 0 else -90))
        self.keys, self.state = {}, {}
        for k, b in self.LOC.items():
            h = rig.data.bones[b].head_local
            self.state[k] = (h.x, -h.y, h.z)
        for k in self.ROT:
            self.state[k] = (0, 0, 0)

    def at(self, f, **kw):
        self.state.update(kw)
        self.keys[int(round(f))] = dict(self.state)

    # keep each ankle target within leg reach so feet never detach
    def _clamp(self, st):
        st = dict(st)
        T = F(*st["torso"])
        Rt = Euler([R(a) for a in st["trot"]]).to_matrix()
        for key, sx in (("fl", 1), ("fr", -1)):
            hip = T + Rt @ Vector((0.11 * sx, 0, -0.02))
            a = F(*st[key])
            if (a - hip).length > 0.815:
                a = hip + (a - hip).normalized() * 0.815
                st[key] = (a.x, -a.y, a.z)
        return st

    def bake(self):
        pb = self.rig.pose.bones
        for f in sorted(self.keys):
            self.key_frame(f)

    def key_frame(self, f, only=None):
        pb = self.rig.pose.bones
        st = self._clamp(self.keys[f])
        for k, b in self.LOC.items():
            if only and k not in only:
                continue
            pb[b].location = F(*st[k]) - self.rig.data.bones[b].head_local
            pb[b].keyframe_insert("location", frame=f)
        for k, b in self.ROT.items():
            if only and k not in only:
                continue
            pb[b].rotation_euler = Euler([R(a) for a in st[k]])
            pb[b].keyframe_insert("rotation_euler", frame=f)

    # ---- evaluated positions (world space) ----
    def ev(self):
        return self.rig.evaluated_get(bpy.context.evaluated_depsgraph_get())

    def world(self, bone, t=0.5):
        e = self.ev()
        b = e.pose.bones[bone]
        return e.matrix_world @ b.head.lerp(b.tail, t)

    def world_to_chest_rest(self, p):
        e = self.ev()
        Dm = e.pose.bones["chest"].matrix @ self.rig.data.bones["chest"].matrix_local.inverted()
        q = Dm.inverted() @ (self.rig.matrix_world.inverted() @ p)
        return (q.x, -q.y, q.z)

    def world_to_local(self, p):
        q = self.rig.matrix_world.inverted() @ p
        return (q.x, -q.y, q.z)


# ---------------------------------------------------------------- poses
def guard(b, u=0.0, side=0.0):
    return dict(torso=(side, b, 0.88 + u), trot=(6, 0, -25), spine=(0, 0, 0), chest=(4, 0, 0),
                neck=(0, 0, 0), head=(-8, 25, 0), hl=(0.10, 0.32, 1.42), hr=(-0.12, 0.24, 1.38),
                el=(0.55, -0.5, 1.2), er=(-0.55, -0.5, 1.2))


def feet(b, lf=0.0, rf=0.0):
    return dict(fl=(0.13, b + 0.28 + lf, 0.10), fr=(-0.14, b - 0.30 + rf, 0.10),
                flrot=(0, 0, -20), frrot=(0, 0, -35))


def stance(b, u=0.0):
    return {**guard(b, u), **feet(b)}


def bounce(fi, f0, f1, b, step=6, amp=0.025, keep_feet=False):
    for i, f in enumerate(range(f0, f1 + 1, step)):
        pose = guard(b, -amp if i % 2 else 0.0) if keep_feet else stance(b, -amp if i % 2 else 0.0)
        fi.at(f, **pose)


def step(fi, t, b0, s, dur=12):
    fi.at(t, **stance(b0))
    fi.at(t + dur * 0.3, torso=(0, b0 + s * 0.45, 0.86), fl=(0.13, b0 + 0.28 + s * 0.6, 0.17))
    fi.at(t + dur * 0.55, torso=(0, b0 + s * 0.7, 0.88), fl=(0.13, b0 + 0.28 + s, 0.10))
    fi.at(t + dur * 0.8, torso=(0, b0 + s * 0.9, 0.87), fr=(-0.14, b0 - 0.30 + s * 0.6, 0.15))
    fi.at(t + dur, **stance(b0 + s))


def limp_feet(torso, trot, spread=0.14, reach=0.74, bend=(0.10, -0.05)):
    """Feet that hang from the body (airborne / lying)."""
    T, Rt = F(*torso), Euler([R(a) for a in trot]).to_matrix()
    out = {}
    for key, sx, fb in (("fl", 1, bend[0]), ("fr", -1, bend[1])):
        p = T + Rt @ Vector((spread * sx, -fb, -reach))
        out[key] = (p.x, -p.y, p.z)
    out["flrot"] = out["frrot"] = tuple(trot)
    return out
