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
