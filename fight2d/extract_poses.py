"""Run the 3D fight, then record a flat side view (x, z) of every joint, every frame.
Usage: python -c "exec(open('fight2d/extract_poses.py').read())"  (with the bpy module)"""
import bpy, json, math
from mathutils import Vector

ns = {"__name__": "__main__"}
exec(compile(open("/home/user/Claude/fight_animation.py").read(), "fight_animation.py", "exec"), ns)
scene = bpy.context.scene
dg = bpy.context.evaluated_depsgraph_get()


def v2(p):
    return [round(p.x, 4), round(p.z, 4)]


def axes(e, bone):
    """2D up and forward directions of a bone (for vertical bones local Y=up, Z=forward)."""
    m = e.matrix_world.to_3x3() @ e.pose.bones[bone].matrix.to_3x3()
    up, fwd = m.col[1], m.col[2]
    return [round(up.x, 4), round(up.z, 4)], [round(fwd.x, 4), round(fwd.z, 4)]


frames = {}
for f in range(scene.frame_start, scene.frame_end + 1):
    scene.frame_set(f)
    out = {}
    for name in ("Red", "Blue"):
        e = bpy.data.objects[name].evaluated_get(dg)
        W = e.matrix_world
        pb = e.pose.bones
        P = lambda b, t=0.0: W @ pb[b].head.lerp(pb[b].tail, t)
        # near side = closer to the camera (smaller world y)
        armL_near = P("upper_arm.L").y < P("upper_arm.R").y
        legL_near = P("thigh.L").y < P("thigh.R").y
        sides = {}
        for tag, s in (("an", "L" if armL_near else "R"), ("af", "R" if armL_near else "L")):
            sides[tag] = [v2(P(f"upper_arm.{s}")), v2(P(f"forearm.{s}")), v2(P(f"hand.{s}")), v2(P(f"hand.{s}", 1.0))]
        for tag, s in (("ln", "L" if legL_near else "R"), ("lf", "R" if legL_near else "L")):
            sides[tag] = [v2(P(f"thigh.{s}")), v2(P(f"shin.{s}")), v2(P(f"foot.{s}")), v2(P(f"foot.{s}", 1.0))]
        pu, pf = axes(e, "pelvis")
        cu, cf = axes(e, "chest")
        hu, hf = axes(e, "head")
        out[name] = dict(pelvis=v2(P("pelvis")), spine=v2(P("spine")), chest=v2(P("chest", 0.5)),
                         neck=v2(P("neck")), head=v2(P("head", 0.5)),
                         pu=pu, pf=pf, cu=cu, cf=cf, hu=hu, hf=hf, **sides)
    frames[f] = out

attackers = {f: att.rig.name for f, h, att, limb, vic, kind in ns["HITS"]}
hits = [dict(frame=f, hold=h, kind=k, pos=v2(p), who=attackers[f]) for f, h, p, k in ns["IMPACTS"]]
json.dump(dict(fps=scene.render.fps, start=scene.frame_start, end=scene.frame_end, frames=frames, hits=hits),
          open("/home/user/Claude/fight2d/poses.json", "w"))
print("saved", len(frames), "frames,", len(hits), "hits")
