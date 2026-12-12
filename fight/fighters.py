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
