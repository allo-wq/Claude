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
drv = pivot.driver_add("rotation_euler", 2).driver
drv.expression = "frame/25"  # spins forever as the animation plays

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

# --- Animation length: one full spin ---
scene = bpy.context.scene
scene.frame_start = 1
scene.frame_end = 157  # 157 / 25 ≈ 2π
scene.frame_set(1)
print("Donut ready! Press play to watch it spin.")
