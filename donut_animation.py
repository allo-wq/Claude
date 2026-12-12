import bpy, bmesh, math, random
from mathutils import Vector, Quaternion

# --- Start fresh: remove everything in the scene ---
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

def material(name, color, rough=0.5):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)  # colour in Solid view
    try:
        m.use_nodes = True
    except Exception:
        pass
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1)
        bsdf.inputs["Roughness"].default_value = rough
    return m

def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True

R, r = 1.0, 0.45  # donut size

# --- Spinning pivot (everything is parented to it) ---
pivot = bpy.data.objects.new("DonutPivot", None)
bpy.context.collection.objects.link(pivot)

# --- Dough ---
bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r,
                                 major_segments=64, minor_segments=32)
dough = bpy.context.active_object
dough.name = "Dough"
smooth(dough)
dough.data.materials.append(material("Dough", (0.8, 0.5, 0.25), 0.6))
dough.parent = pivot

# --- Icing: a slightly bigger torus with the bottom cut off ---
bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r + 0.03,
                                 major_segments=64, minor_segments=32)
icing = bpy.context.active_object
icing.name = "Icing"
bm = bmesh.new()
bm.from_mesh(icing.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 0.08], context="VERTS")
bm.to_mesh(icing.data)
bm.free()
smooth(icing)
icing.modifiers.new("Thickness", "SOLIDIFY").thickness = 0.03
icing.data.materials.append(material("Icing", (1.0, 0.35, 0.6), 0.25))
icing.parent = pivot

# --- Sprinkles ---
colors = [(1, 1, 1), (1, 0.85, 0.1), (0.2, 0.6, 1), (0.3, 0.9, 0.3), (0.9, 0.1, 0.1)]
sprinkle_mats = [material(f"Sprinkle{i}", c, 0.4) for i, c in enumerate(colors)]
random.seed(7)
sprinkles = []
for i in range(90):
    a = random.uniform(0, 2 * math.pi)       # around the ring
    b = random.uniform(0.35, math.pi - 0.35)  # over the top of the tube
    rr = r + 0.06
    pos = Vector(((R + rr * math.cos(b)) * math.cos(a),
                  (R + rr * math.cos(b)) * math.sin(a),
                  rr * math.sin(b)))
    normal = Vector((math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)))
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.02, depth=0.12, location=pos)
    s = bpy.context.active_object
    s.name = f"Sprinkle{i}"
    # lie flat on the icing, random direction
    s.rotation_mode = "QUATERNION"
    s.rotation_quaternion = Quaternion(normal, random.uniform(0, math.pi)) @ normal.to_track_quat("X", "Z")
    s.data.materials.append(random.choice(sprinkle_mats))
    s.parent = pivot
    sprinkles.append(s)

# --- Plate ---
bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=2.2, depth=0.08, location=(0, 0, -0.5))
plate = bpy.context.active_object
plate.name = "Plate"
smooth(plate)
plate.data.materials.append(material("Plate", (0.95, 0.95, 0.95), 0.2))

# --- Light ---
bpy.ops.object.light_add(type="AREA", location=(2, -2, 4))
light = bpy.context.active_object
light.data.energy = 400
light.data.size = 3
light.rotation_euler = (math.radians(35), 0, math.radians(45))

# --- Camera looking at the donut ---
bpy.ops.object.camera_add(location=(0, -4.2, 3.2))
cam = bpy.context.active_object
cam.rotation_euler = (math.radians(52), 0, 0)
bpy.context.scene.camera = cam

# ================= ANIMATION =================
scene = bpy.context.scene
scene.render.fps = 24
scene.frame_start, scene.frame_end = 1, 150

def key(obj, prop, frame, value):
    setattr(obj, prop, value)
    obj.keyframe_insert(prop, frame=frame)

# 1) Donut drops onto the plate and bounces (frames 1-50)
for f, z in [(1, 4.0), (18, 0.0), (28, 0.8), (38, 0.0), (44, 0.2), (50, 0.0)]:
    key(pivot, "location", f, (0, 0, z))
# squash & stretch when it lands
for f, s in [(1, (1, 1, 1)), (15, (0.9, 0.9, 1.15)), (19, (1.18, 1.18, 0.72)),
             (24, (0.97, 0.97, 1.05)), (38, (1.08, 1.08, 0.88)), (42, (1, 1, 1))]:
    key(pivot, "scale", f, s)

# 2) Sprinkles rain down onto the icing (frames 50-95)
for i, s in enumerate(sprinkles):
    final = s.location.copy()
    land = 62 + int(i * 0.35) + random.randint(0, 8)
    key(s, "location", 1, final + Vector((0, 0, 4 + random.random() * 2)))
    key(s, "location", land - 14, final + Vector((0, 0, 4 + random.random() * 2)))
    key(s, "location", land, final)

# 3) Spin the donut (frames 95-150)
key(pivot, "rotation_euler", 95, (0, 0, 0))
key(pivot, "rotation_euler", 150, (0, 0, math.radians(360)))

# Make the bounces snappy (sharp landings) where Blender allows it
try:
    from bpy_extras import anim_utils
    for ob in [pivot] + sprinkles:
        ad = ob.animation_data
        bag = anim_utils.action_get_channelbag_for_slot(ad.action, ad.action_slot)
        for fc in bag.fcurves:
            for kp in fc.keyframe_points:
                if fc.data_path == "rotation_euler":
                    kp.interpolation = "LINEAR"
                elif fc.data_path == "location" and (ob is not pivot or kp.co[1] < 0.001):
                    kp.handle_left_type = kp.handle_right_type = "VECTOR"
            fc.update()
except Exception as e:
    print("Easing tweak skipped:", e)

scene.frame_set(1)
print("Animation ready! Press play.")
