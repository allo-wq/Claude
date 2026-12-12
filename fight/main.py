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
