# Robot boxing fight - paste into Blender Text Editor and press Run Script.
# Deletes everything in the current scene first.
"""Builds two robot boxers with a simple IK rig (no weight painting: every
body part follows exactly one bone)."""
import bpy, bmesh, math
from mathutils import Vector, Matrix, Euler

D = bpy.data


def F(side, fwd, up):
    """Fighter-local coordinates -> armature space (fighter faces -Y, left is +X)."""
    return Vector((side, -fwd, up))


# ---------------------------------------------------------------- materials
def material(name, color, rough=0.45, metal=0.0, emit=None, strength=0.0):
    m = D.materials.new(name)
    m.diffuse_color = (*color, 1)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
        m.diffuse_color = (*emit, 1)
    return m


# ---------------------------------------------------------------- mesh parts
class Body:
    """Collects primitive parts into one mesh; each part is bound to one bone."""

    def __init__(self):
        self.bm = bmesh.new()
        self.groups = {}

    def _add(self, tmp, bone, mat, matrix, smooth=True):
        bmesh.ops.transform(tmp, matrix=matrix, verts=tmp.verts)
        start = len(self.bm.verts)
        vmap = {v: self.bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = self.bm.faces.new([vmap[v] for v in f.verts])
            nf.material_index = mat
            nf.smooth = smooth
        self.groups.setdefault(bone, []).extend(range(start, start + len(tmp.verts)))
        tmp.free()

    @staticmethod
    def _place(center, direction=None, scale=(1, 1, 1)):
        rot = Matrix.Identity(4)
        if direction is not None:
            rot = Vector(direction).to_track_quat("Z", "Y").to_matrix().to_4x4()
        return Matrix.Translation(center) @ rot @ Matrix.Diagonal((*scale, 1))

    def sphere(self, bone, mat, center, radius, scale=(1, 1, 1), segs=(16, 10)):
        t = bmesh.new()
        bmesh.ops.create_uvsphere(t, u_segments=segs[0], v_segments=segs[1], radius=radius)
        self._add(t, bone, mat, self._place(Vector(center), None, scale))

    def capsule(self, bone, mat, a, b, radius):
        a, b = Vector(a), Vector(b)
        length = (b - a).length
        t = bmesh.new()
        bmesh.ops.create_uvsphere(t, u_segments=14, v_segments=10, radius=radius)
        for v in t.verts:
            v.co.z += length / 2 if v.co.z > -1e-6 else -length / 2
        self._add(t, bone, mat, self._place((a + b) / 2, b - a))

    def box(self, bone, mat, center, size, bevel=0.03, direction=None):
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1.0)
        for v in t.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        bmesh.ops.bevel(t, geom=list(t.verts) + list(t.edges), offset=bevel,
                        segments=3, profile=0.5, affect="EDGES")
        self._add(t, bone, mat, self._place(Vector(center), direction))

    def cylinder(self, bone, mat, center, r, depth, direction=(0, 0, 1), segs=16):
        t = bmesh.new()
        bmesh.ops.create_cone(t, cap_ends=True, segments=segs, radius1=r, radius2=r, depth=depth)
        self._add(t, bone, mat, self._place(Vector(center), direction))

    def build(self, name, mats, rig):
        for e in self.bm.edges:
            if e.calc_face_angle(0) > math.radians(40):
                e.smooth = False
        me = D.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = D.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for m in mats:
            me.materials.append(m)
        for bone, idx in self.groups.items():
            ob.vertex_groups.new(name=bone).add(idx, 1.0, "REPLACE")
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = rig
        ob.parent = rig
        return ob


# ---------------------------------------------------------------- skeleton
# name: (head, tail, parent, connected)  -- built for the left side, mirrored for .R
BONES = {
    "root":   ((0, 0, 0), (0, 0.3, 0), None, False),
    "torso":  ((0, 0, 0.95), (0, 0.3, 0.95), "root", False),
    "pelvis": ((0, 0, 0.95), (0, 0, 1.05), "torso", False),
    "spine":  ((0, 0, 1.05), (0, 0, 1.30), "torso", False),
    "chest":  ((0, 0, 1.30), (0, 0, 1.55), "spine", True),
    "neck":   ((0, 0, 1.55), (0, 0, 1.65), "chest", True),
    "head":   ((0, 0, 1.65), (0, 0, 1.90), "neck", True),
}
SIDE_BONES = {
    "upper_arm":  ((0.22, 0.02, 1.50), (0.24, 0.06, 1.22), "chest", False),
    "forearm":    ((0.24, 0.06, 1.22), (0.24, 0.02, 0.96), "upper_arm", True),
    "hand":       ((0.24, 0.02, 0.96), (0.24, 0.01, 0.84), "forearm", True),
    "thigh":      ((0.11, 0.0, 0.93), (0.11, -0.03, 0.52), "pelvis", False),
    "shin":       ((0.11, -0.03, 0.52), (0.11, 0.0, 0.10), "thigh", True),
    "foot_ik":    ((0.11, 0.0, 0.10), (0.11, 0.25, 0.10), "root", False),
    "foot":       ((0.11, 0.0, 0.10), (0.11, -0.18, 0.04), "foot_ik", False),
    "hand_ik":    ((0.24, 0.02, 0.96), (0.24, 0.27, 0.96), "chest", False),
    "elbow_pole": ((0.55, 0.50, 1.20), (0.55, 0.65, 1.20), "chest", False),
    "knee_pole":  ((0.11, -0.90, 0.55), (0.11, -0.75, 0.55), "foot_ik", False),
}
CONTROLS = ["root", "torso", "foot_ik.L", "foot_ik.R", "hand_ik.L", "hand_ik.R",
            "elbow_pole.L", "elbow_pole.R", "knee_pole.L", "knee_pole.R"]
ARM_POLE_ANGLE = 90.0   # elbows point down and out
LEG_POLE_ANGLE = -90.0  # knees point forward


def all_bones():
    out = dict(BONES)
    for n, (h, t, p, c) in SIDE_BONES.items():
        for s, sx in (("L", 1), ("R", -1)):
            par = p if p in BONES else f"{p}.{s}"
            out[f"{n}.{s}"] = ((h[0] * sx, h[1], h[2]), (t[0] * sx, t[1], t[2]), par, c)
    return out


def make_rig(name):
    arm = D.armatures.new(name + "Rig")
    rig = D.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    spec = all_bones()
    for n, (h, t, p, c) in spec.items():
        eb = arm.edit_bones.new(n)
        eb.head, eb.tail, eb.roll = h, t, 0.0
    for n, (h, t, p, c) in spec.items():
        eb = arm.edit_bones[n]
        if p:
            eb.parent = arm.edit_bones[p]
            eb.use_connect = c
    bpy.ops.object.mode_set(mode="OBJECT")
    for n in spec:
        arm.bones[n].use_deform = not (n in CONTROLS or n.startswith(("foot_ik", "hand_ik", "elbow_pole", "knee_pole")))
    for pb in rig.pose.bones:
        pb.rotation_mode = "XYZ"
    for s in "LR":
        for chain, tgt, pole, ang in (("forearm", "hand_ik", "elbow_pole", ARM_POLE_ANGLE),
                                      ("shin", "foot_ik", "knee_pole", LEG_POLE_ANGLE)):
            c = rig.pose.bones[f"{chain}.{s}"].constraints.new("IK")
            c.target, c.subtarget = rig, f"{tgt}.{s}"
            c.pole_target, c.pole_subtarget = rig, f"{pole}.{s}"
            c.pole_angle = math.radians(ang)
            c.chain_count = 2
    arm.display_type = "STICK"
    rig.show_in_front = True
    return rig


# ---------------------------------------------------------------- the robot
def make_fighter(name, body_col, trim_col, glove_col, glow_col):
    rig = make_rig(name)
    mats = [
        material(name + "Armor", body_col, 0.3, 0.2),           # 0
        material(name + "Suit", (0.035, 0.037, 0.045), 0.6),     # 1
        material(name + "Trim", trim_col, 0.4),                  # 2
        material(name + "Gloves", glove_col, 0.35),              # 3
        material(name + "Glow", glow_col, 0.3, emit=glow_col, strength=6.0),  # 4
    ]
    ARMOR, SUIT, TRIM, GLOVE, GLOW = range(5)
    b = Body()
    # torso
    b.box("pelvis", TRIM, (0, 0, 0.97), (0.34, 0.22, 0.20), 0.05)
    b.box("pelvis", GLOW, (0, -0.005, 1.075), (0.355, 0.235, 0.035), 0.012)     # glowing belt
    b.capsule("spine", SUIT, (0, 0, 1.04), (0, 0, 1.28), 0.12)
    b.box("chest", ARMOR, (0, 0.0, 1.41), (0.44, 0.25, 0.30), 0.07)
    b.cylinder("chest", GLOW, F(0, 0.125, 1.43), 0.055, 0.02, direction=(0, -1, 0))  # chest core
    b.box("chest", TRIM, F(0, -0.06, 1.53), (0.30, 0.16, 0.06), 0.025)            # collar
    # head
    b.cylinder("neck", SUIT, (0, 0, 1.60), 0.05, 0.12)
    b.box("head", ARMOR, (0, 0, 1.77), (0.23, 0.25, 0.25), 0.08)
    b.box("head", GLOW, F(0, 0.112, 1.785), (0.19, 0.05, 0.055), 0.02)            # visor
    b.box("head", TRIM, (0, 0.01, 1.905), (0.06, 0.20, 0.05), 0.02)              # crest
    for sx in (1, -1):
        b.cylinder("head", TRIM, (0.125 * sx, 0, 1.77), 0.05, 0.03, direction=(1, 0, 0))
    # limbs
    for s, sx in (("L", 1), ("R", -1)):
        P = lambda x, y, z: (x * sx, y, z)
        b.sphere(f"upper_arm.{s}", ARMOR, P(0.25, 0.01, 1.50), 0.10)            # shoulder pad
        b.capsule(f"upper_arm.{s}", SUIT, P(0.22, 0.02, 1.48), P(0.24, 0.06, 1.24), 0.055)
        b.sphere(f"forearm.{s}", SUIT, P(0.24, 0.06, 1.22), 0.06)               # elbow
        b.capsule(f"forearm.{s}", ARMOR, P(0.24, 0.055, 1.19), P(0.24, 0.025, 1.00), 0.058)
        b.sphere(f"hand.{s}", GLOVE, P(0.24, 0.0, 0.885), 0.095, scale=(1.0, 1.05, 1.2))  # glove
        b.cylinder(f"hand.{s}", TRIM, P(0.24, 0.018, 0.965), 0.062, 0.05)                # cuff
        b.sphere(f"thigh.{s}", SUIT, P(0.11, 0.0, 0.92), 0.08)
        b.capsule(f"thigh.{s}", SUIT, P(0.11, 0.0, 0.90), P(0.11, -0.03, 0.54), 0.075)
        b.sphere(f"shin.{s}", ARMOR, P(0.11, -0.04, 0.52), 0.075)                # knee pad
        b.capsule(f"shin.{s}", ARMOR, P(0.11, -0.025, 0.48), P(0.11, 0.0, 0.15), 0.065)
        b.box(f"foot.{s}", SUIT, P(0.11, -0.055, 0.055), (0.12, 0.27, 0.10), 0.04)
        b.box(f"foot.{s}", TRIM, P(0.11, -0.17, 0.04), (0.125, 0.06, 0.08), 0.025)
    mesh = b.build(name + "Body", mats, rig)
    return rig, mesh, mats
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
"""Choreography: who does what, frame by frame (24 fps)."""
clean()
scene.render.fps = 24
scene.frame_start, scene.frame_end = 1, 264

red_rig, red_body, red_mats = make_fighter(
    "Red", (0.62, 0.035, 0.02), (0.09, 0.012, 0.01), (0.95, 0.62, 0.10), (1.0, 0.42, 0.05))
blue_rig, blue_body, blue_mats = make_fighter(
    "Blue", (0.02, 0.12, 0.62), (0.01, 0.02, 0.09), (0.86, 0.88, 0.92), (0.10, 0.75, 1.0))
red = Fighter(red_rig, red_mats, -1.6, +1)      # faces +X
blue = Fighter(blue_rig, blue_mats, 1.6, -1)    # faces -X

HITS = []   # (frame, hold, attacker, limb, victim, kind)

# ------------------------------------------------ 1. intro: square up (1-46)
bounce(red, 1, 12, 0.0)
step(red, 13, 0.0, 0.45)
bounce(red, 25, 32, 0.45)
step(red, 33, 0.45, 0.40)
bounce(blue, 1, 8, 0.0)
step(blue, 9, 0.0, 0.45)
bounce(blue, 21, 28, 0.45)
step(blue, 29, 0.45, 0.40)
bounce(blue, 41, 46, 0.85)
blue.at(46, **stance(0.85, -0.02))

# ------------------------------------------------ 2. blue jab -> red blocks (46-62)
blue.at(49, torso=(0, 1.12, 0.86), trot=(10, 0, -38), fl=(0.13, 1.38, 0.10))
HITS.append((49, 2, blue, "hl", red, "block"))
blue.at(51)
blue.at(55, **guard(1.10), fl=(0.13, 1.38, 0.10))
blue.at(58, **stance(1.10))
bounce(blue, 58, 60, 1.10)

bounce(red, 45, 46, 0.85)
red.at(48, torso=(0, 0.85, 0.86), hl=(0.10, 0.22, 1.60), hr=(-0.10, 0.20, 1.58), head=(5, 25, 0))
red.at(49)
red.at(51)
red.at(54, torso=(0, 0.70, 0.87), trot=(-6, 0, -25), head=(-8, 25, 0))
red.at(57, **{**stance(0.72), "hl": (0.10, 0.22, 1.60), "hr": (-0.10, 0.20, 1.58)})
red.at(60, **stance(0.72))

# ------------------------------------------------ 3. blue hook, red ducks under (60-80)
blue.at(64, torso=(0, 1.12, 0.87), trot=(5, 0, -45), hr=(-0.45, 0.0, 1.45), er=(-0.70, -0.1, 1.55))
blue.at(68, torso=(0, 1.22, 0.86), trot=(10, 0, 5), hr=(-0.42, 0.45, 1.50))
blue.at(70, trot=(14, 0, 35), hr=(-0.10, 0.62, 1.48), head=(-8, -10, 0))
blue.at(73, torso=(0, 1.28, 0.84), trot=(18, 0, 60), hr=(0.30, 0.40, 1.42), head=(-5, -45, 0))
blue.at(78, torso=(0, 1.30, 0.86), trot=(12, 0, 25), head=(-6, -10, 0))
blue.at(83, **stance(1.30))

red.at(65, torso=(0, 0.70, 0.74), trot=(16, 0, -25))
red.at(69, torso=(0.14, 0.66, 0.58), trot=(28, -12, -15), head=(-25, 15, 0))
red.at(73, torso=(-0.06, 0.70, 0.60), trot=(26, 10, -30), head=(-25, 25, 0))
red.at(77, torso=(0, 0.78, 0.80), trot=(10, 0, -25), head=(-8, 25, 0))
red.at(80, **guard(0.82))

# ------------------------------------------------ 4. red jab + cross (80-106)
red.at(83, torso=(0, 0.96, 0.88), trot=(8, 0, -35), fl=(0.13, 1.26, 0.10))
HITS.append((83, 2, red, "hl", blue, "head"))
red.at(85)
red.at(88, **guard(0.96), fl=(0.13, 1.26, 0.10))
red.at(91, torso=(0, 1.0, 0.88), trot=(12, 0, 25), head=(-8, -15, 0),
       fr=(-0.12, 0.70, 0.13), frrot=(25, 0, -10))
HITS.append((91, 3, red, "hr", blue, "head"))
red.at(94)
red.at(99, **guard(0.98), fl=(0.13, 1.26, 0.10), fr=(-0.12, 0.70, 0.10), frrot=(0, 0, -35))
red.at(103, **stance(0.98))
bounce(red, 103, 112, 0.98)

blue.at(85, head=(-32, 25, 8), torso=(0, 1.24, 0.89), trot=(-6, 0, -25))
blue.at(89, head=(-10, 25, 0), torso=(0, 1.27, 0.88), trot=(4, 0, -25))
blue.at(91)
blue.at(94, head=(-38, 55, 12), torso=(0, 1.08, 0.88), trot=(-14, 0, 5),
        hr=(-0.30, 0.15, 1.30), hl=(0.25, 0.25, 1.35))
blue.at(100, torso=(0, 0.98, 0.86), trot=(-4, 0, -15), head=(-12, 30, 0), **feet(1.0))
blue.at(106, **stance(1.0))

# ------------------------------------------------ 5. blue front kick to red's body (106-130)
blue.at(110, torso=(0, 1.06, 0.90), trot=(-8, 0, -10), fr=(-0.12, 1.05, 0.55), frrot=(-30, 0, 0),
        hr=(-0.25, 0.10, 1.30))
blue.at(113, torso=(0, 1.23, 0.92), trot=(-18, 0, -5), frrot=(-65, 0, 0), fl=(0.13, 1.46, 0.10))
HITS.append((113, 2, blue, "fr", red, "body"))
blue.at(115)
blue.at(118, torso=(0, 1.16, 0.90), trot=(-6, 0, -15), fr=(-0.12, 1.20, 0.45), frrot=(-20, 0, 0))
blue.at(122, **stance(1.14))
bounce(blue, 122, 130, 1.14)

red.at(113, **stance(0.98))
red.at(115)
red.at(118, torso=(0, 0.80, 0.84), trot=(30, 0, -20), spine=(15, 0, 0), chest=(10, 0, 0),
       head=(-20, 25, 0), hl=(0.12, 0.25, 1.25), hr=(-0.12, 0.22, 1.22))
red.at(124, torso=(0, 0.64, 0.84), **feet(0.64))
red.at(130, **stance(0.62))

# ------------------------------------------------ 6. red charges in: uppercut KO (130-160)
red.at(132, torso=(0, 0.84, 0.80), trot=(15, 0, -30), fl=(0.13, 1.20, 0.18))
red.at(135, torso=(0, 1.10, 0.70), fl=(0.13, 1.45, 0.10), fr=(-0.14, 0.68, 0.12))
red.at(138, torso=(0.10, 1.16, 0.56), trot=(25, 0, -40), fr=(-0.14, 1.02, 0.10),
       hr=(-0.16, 0.28, 1.02), er=(-0.45, 0.1, 0.95), hl=(0.10, 0.20, 1.50), head=(-22, 40, 0))
red.at(141, torso=(0.04, 1.32, 0.84), trot=(5, 0, -5), hr=(-0.12, 0.40, 1.25), head=(-12, 10, 0))
red.at(144, torso=(0, 1.42, 0.98), trot=(-8, 0, 25), head=(-10, -15, 0),
       fr=(-0.14, 1.02, 0.17), frrot=(30, 0, -10))
HITS.append((144, 4, red, "hr", blue, "uppercut"))
red.at(148)
red.at(153, torso=(0, 1.44, 1.0), trot=(-12, 0, 32), hr=(-0.05, 0.38, 1.98))
red.at(162, torso=(0, 1.40, 0.92), trot=(0, 0, 10), hr=(-0.12, 0.30, 1.60),
       fr=(-0.14, 1.02, 0.10), frrot=(0, 0, -35), head=(-8, 0, 0))
red.at(172, **guard(1.36), fl=(0.13, 1.45, 0.10), fr=(-0.14, 1.02, 0.10))

blue.at(133, **stance(1.14))
blue.at(137, torso=(0, 1.18, 0.90), trot=(10, 0, -35), hl=(0.05, 0.70, 1.64))
blue.at(140, hl=(0.08, 0.45, 1.52), trot=(10, 0, -30))
blue.at(144, hl=(0.10, 0.35, 1.42), head=(-12, 25, 0))
blue.at(148)

# ------------------------------------------------ 7. blue flies back, KO (148-200)
def fly(f, torso, trot, head=(-30, 0, 0), **kw):
    blue.at(f, torso=torso, trot=trot, head=head, **limp_feet(torso, trot), **kw)

blue.at(151, torso=(0, 0.96, 1.05), trot=(-25, 0, -20), head=(-45, 25, 0),
        hl=(0.35, 0.10, 1.65), hr=(-0.40, 0.05, 1.70), fl=(0.13, 1.40, 0.16))
fly(157, (0, 0.45, 1.55), (-50, 0, -10), (-35, 10, 0), hl=(0.45, 0.05, 1.80), hr=(-0.45, 0.0, 1.82))
fly(164, (0, 0.10, 1.70), (-75, 0, 0), (-25, 0, 0))
fly(171, (0, -0.15, 1.00), (-92, 0, 8), (-15, 0, 0), hl=(0.55, 0.05, 1.85), hr=(-0.50, -0.05, 1.80))
fly(175, (0, -0.25, 0.14), (-90, 0, 10), (-5, 0, 0))
fly(179, (0, -0.33, 0.30), (-80, 0, 14), (-20, 10, 0))
fly(184, (0, -0.37, 0.14), (-90, 0, 15), (0, 20, 0))
fly(196, (0, -0.37, 0.14), (-90, 0, 15), (0, 35, 0))

# ------------------------------------------------ 8. red wins (172-264)
bounce(red, 172, 196, 1.36, keep_feet=True)
win = dict(torso=(0, 1.36, 0.92), trot=(-8, 0, 0), chest=(-6, 0, 0), head=(-18, 0, 0),
           hr=(-0.22, 0.05, 2.12), er=(-0.70, 0.0, 1.90), hl=(0.20, 0.15, 1.10))
red.at(203, **win)
for i, f in enumerate(range(209, 260, 6)):
    red.at(f, hr=(-0.22, 0.05, 2.12 if i % 2 else 1.98), torso=(0, 1.36, 0.92 if i % 2 else 0.90))
red.at(264)
blue.at(264)

red.bake()
blue.bake()
"""Aim every hit, then add sparks, camera shake, arena, lights and cameras."""
import bmesh

# ------------------------------------------------ aim each punch / kick so it really lands
IMPACTS = []
for f, hold, att, limb, vic, kind in HITS:
    scene.frame_set(f)
    target = vic.world("head", 0.5) if kind != "body" else vic.world("spine", 0.6)
    if limb in ("hl", "hr"):
        sh = att.world(f"upper_arm.{limb[1].upper()}", 0.0)
        if kind == "uppercut":
            contact = target + Vector((0, 0, -0.13)) + (sh - target).normalized() * 0.03
            wrist = contact - Vector((0, 0, 0.16))
        else:
            d = (target - sh).normalized()
            contact = target - d * (0.12 if kind == "head" else 0.30)
            wrist = contact - d * 0.16
        val, reach = att.world_to_chest_rest(wrist), (wrist - sh).length
        limit = 0.547
    else:
        hip = att.world(f"thigh.{limb[1].upper()}", 0.0)
        d = (target - hip).normalized()
        contact = target - d * 0.15
        ankle = contact - d * 0.05
        val, reach, limit = att.world_to_local(ankle), (ankle - hip).length, 0.815
    print(f"hit {kind:8s} f{f}: reach {reach:.2f} / {limit:.2f}{'  <-- TOO FAR' if reach > limit + 0.01 else ''}")
    for ff in range(f, f + hold + 1):
        if ff in att.keys:
            att.keys[ff][limb] = val
            att.key_frame(ff, only=[limb])
    IMPACTS.append((f, hold, contact, kind))


# ------------------------------------------------ helpers
def glow_mat(name, color, strength):
    m = material(name, color, emit=color, strength=strength)
    return m


def keyscale(ob, pairs):
    for f, s in pairs:
        ob.scale = (s, s, s) if not isinstance(s, tuple) else s
        ob.keyframe_insert("scale", frame=f)


def link(ob):
    scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------ hit sparks
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.06)
for i in range(16):
    d = Vector([random.gauss(0, 1) for _ in range(3)]).normalized()
    c = bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.03, radius2=0.0,
                              depth=random.uniform(0.25, 0.42))
    bmesh.ops.transform(bm, matrix=Matrix.Translation(d * 0.16) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4(),
                        verts=c["verts"])
spark_me = D.meshes.new("Spark")
bm.to_mesh(spark_me)
bm.free()
spark_me.materials.append(glow_mat("SparkGlow", (1.0, 0.85, 0.45), 30))

SIZE = {"block": 0.5, "head": 0.7, "body": 0.8, "uppercut": 1.3}
for f, hold, p, kind in IMPACTS:
    s = SIZE[kind]
    ob = link(D.objects.new(f"HitSpark_{f}", spark_me))
    ob.location = p
    ob.rotation_euler = [random.uniform(0, 6.28) for _ in range(3)]
    keyscale(ob, [(f - 1, 0.0), (f, s), (f + 1, s * 1.2), (f + hold + 1, s * 0.9), (f + hold + 3, 0.0)])

# uppercut shockwave ring
up_f, up_hold, up_p, _ = [i for i in IMPACTS if i[3] == "uppercut"][0]
bpy.ops.mesh.primitive_torus_add(major_radius=0.3, minor_radius=0.025, major_segments=48, minor_segments=8,
                                 location=up_p)
ring = bpy.context.active_object
ring.name = "Shockwave"
ring.data.materials.append(glow_mat("ShockGlow", (0.7, 0.85, 1.0), 12))
keyscale(ring, [(up_f - 1, 0.0), (up_f, 0.5), (up_f + up_hold, 1.4), (up_f + up_hold + 3, 2.6),
                (up_f + up_hold + 4, 0.0)])

# ------------------------------------------------ glows: red powers up, blue powers down
def glow_key(mats, pairs):
    node = mats[4].node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"]
    for f, v in pairs:
        node.default_value = v
        node.keyframe_insert("default_value", frame=f)

glow_key(red_mats, [(124, 6), (141, 22), (153, 22), (176, 6)])
glow_key(blue_mats, [(172, 6), (176, 1.0), (178, 5), (181, 0.4), (184, 2.5), (190, 0.15)])

# ------------------------------------------------ arena
floor_mat = material("Floor", (0.02, 0.022, 0.03), 0.7)
floor_mat.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.25
bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=4.6, depth=0.3, location=(0, 0, -0.15))
arena = bpy.context.active_object
arena.name = "Arena"
arena.data.materials.append(floor_mat)
for r, minor, strength, nm in ((4.6, 0.045, 5, "EdgeLight"), (1.25, 0.012, 2.5, "CenterRing")):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=minor, major_segments=128,
                                     minor_segments=8, location=(0, 0, 0.0))
    t = bpy.context.active_object
    t.name = nm
    t.data.materials.append(glow_mat(nm + "Glow", (1.0, 0.78, 0.55), strength))
bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -0.3))
bpy.context.active_object.name = "Ground"
bpy.context.active_object.data.materials.append(material("Ground", (0.01, 0.01, 0.014), 0.6))

# landing dust ring under blue
scene.frame_set(175)
lp = blue.world("spine", 0.0)
bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.035, major_segments=48, minor_segments=8,
                                 location=(lp.x, lp.y, 0.02))
dust = bpy.context.active_object
dust.name = "DustRing"
dust.data.materials.append(material("Dust", (0.22, 0.21, 0.2), 1.0))
keyscale(dust, [(174, (0, 0, 0)), (175, (0.6, 0.6, 0.6)), (178, (1.7, 1.7, 0.6)),
                (183, (2.4, 2.4, 0.2)), (184, (0, 0, 0))])

# ------------------------------------------------ world + lights
world = D.worlds.get("FightWorld") or D.worlds.new("FightWorld")
scene.world = world
world.color = (0.004, 0.005, 0.009)
try:
    world.use_nodes = True
except Exception:
    pass
bg = world.node_tree.nodes.get("Background")
if bg:
    bg.inputs["Color"].default_value = (0.004, 0.005, 0.009, 1)


def light(name, kind, loc, target, energy, color=(1, 1, 1), size=1.0):
    ld = D.lights.new(name, kind)
    ld.energy, ld.color = energy, color
    if kind == "AREA":
        ld.size = size
    if kind == "SPOT":
        ld.spot_size, ld.spot_blend = R(70), 0.4
    ob = link(D.objects.new(name, ld))
    ob.location = loc
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return ob

light("Key", "AREA", (0.5, -4.0, 5.0), (0, 0, 1.0), 900, (1.0, 0.96, 0.92), 5)
light("RimRed", "AREA", (-4.5, 3.0, 3.2), (0, 0, 1.4), 1100, (1.0, 0.32, 0.12), 2)
light("RimBlue", "AREA", (4.5, 3.0, 3.2), (0, 0, 1.4), 1100, (0.15, 0.45, 1.0), 2)
light("Top", "SPOT", (0, 0, 7.5), (0, 0, 0), 1200, (1.0, 0.9, 0.8))

# ------------------------------------------------ cameras
shake = link(D.objects.new("CamShake", None))
AMP = {"block": 0.02, "head": 0.035, "body": 0.05, "uppercut": 0.12}
events = [(f, AMP[k]) for f, h, p, k in IMPACTS] + [(175, 0.07)]
for f, a in events:
    for df, (x, z) in enumerate([(0, 0), (1, -0.6), (-0.8, 0.5), (0.5, 0.7), (-0.3, -0.4), (0.12, 0.1), (0, 0)]):
        shake.location = (x * a, 0, z * a)
        shake.keyframe_insert("location", frame=f + df)


def camera(name, lens, keys, target_keys):
    cd = D.cameras.new(name)
    cd.lens = lens
    cam = link(D.objects.new(name, cd))
    cam.parent = shake
    tgt = link(D.objects.new(name + "Target", None))
    tgt.parent = shake                 # shake the aim point too, so hits jolt the picture
    tgt.empty_display_size = 0.2
    for f, p in keys:
        cam.location = p
        cam.keyframe_insert("location", frame=f)
    for f, p in target_keys:
        tgt.location = p
        tgt.keyframe_insert("location", frame=f)
    c = cam.constraints.new("TRACK_TO")
    c.target, c.track_axis, c.up_axis = tgt, "TRACK_NEGATIVE_Z", "UP_Y"
    return cam

SHOTS = [
    (1, camera("CamWide", 35, [(1, (0, -9.0, 2.3)), (60, (0, -6.2, 1.7))], [(1, (0, 0, 1.0)), (60, (0, 0, 1.15))])),
    (60, camera("CamRedSide", 30, [(60, (-2.4, -3.7, 0.95)), (100, (-2.0, -3.3, 1.0))],
                [(60, (0.25, 0, 1.15)), (100, (0.3, 0, 1.2))])),
    (100, camera("CamBlueSide", 30, [(100, (2.5, -3.5, 1.35)), (130, (2.2, -3.2, 1.3))],
                 [(100, (-0.3, 0, 1.1)), (130, (-0.3, 0, 1.15))])),
    (130, camera("CamUppercut", 26, [(130, (0.2, -3.6, 0.45)), (144, (0.15, -3.0, 0.40)),
                                     (172, (0.6, -3.8, 0.55)), (186, (0.7, -4.2, 0.7))],
                 [(130, (0.0, 0, 1.15)), (144, (0.15, 0, 1.4)), (160, (0.9, 0, 1.3)),
                  (176, (1.4, 0, 0.6)), (186, (1.2, 0, 0.7))])),
    (186, camera("CamHero", 24, [(186, (1.3, -3.3, 0.5)), (264, (1.0, -2.7, 0.5))],
                 [(186, (0.4, 0, 1.0)), (264, (0.25, 0, 1.08))])),
]
for f, cam in SHOTS:
    m = scene.timeline_markers.new(cam.name, frame=f)
    m.camera = cam
scene.camera = SHOTS[0][1]

# ------------------------------------------------ render settings (for rendering on the phone)
engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else engines[0]
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.render.filepath = "//fight_"
try:
    scene.render.image_settings.media_type = "VIDEO"
except Exception:
    pass
try:
    scene.render.image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
except Exception:
    pass
try:
    scene.sync_mode = "FRAME_DROP"     # play in real time even if the device is slow
except Exception:
    pass

# open looking through the camera, with colours and glow visible
for scr in D.screens:
    for area in scr.areas:
        if area.type == "VIEW_3D":
            sp = area.spaces[0]
            sp.region_3d.view_perspective = "CAMERA"
            sp.shading.type = "MATERIAL"
            sp.overlay.show_extras = False
            sp.overlay.show_floor = False
            sp.overlay.show_axis_x = sp.overlay.show_axis_y = False
            sp.overlay.show_relationship_lines = False

scene.frame_set(1)
for ob in (red_rig, blue_rig):
    ob.hide_set(True)          # hide the skeletons; the bodies still follow them
print("Fight ready! Press play.")
