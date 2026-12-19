#!/usr/bin/env python3
"""Build the layered assets for the head-bop rig from tools/source.jpg.

Outputs (written to ../assets, images are lossless WebP so they stay bit-exact):
  figure.webp  RGBA  original pixels (orbs removed) + figure alpha (binary)
  plate.webp   RGB   background with the figure and its halo removed (inpainted)
  halo.webp    RGB   additive halo light that travels with the figure
  aura.webp    L     soft outline glow for the aura effect
  orbs.webp    RGB   additive sprite atlas of the floating orbs
  rig.png      RGB   skin weights per mesh vertex (R spine, G head, B hair)
  rig.json           mesh grid, bone pivots and orb placements

At rest the layers recombine to the source exactly:
  figure.a * figure.rgb + (1 - figure.a) * plate + halo + orbs == source

Needs: numpy, opencv-python-headless, scipy, pillow.
The figure mask from the isnet-anime model is cached in tools/model_mask.png;
if it is missing and `rembg` is installed it is regenerated.
"""
import json
import os

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', 'assets'))
DEBUG = os.environ.get('HEADBOP_DEBUG')  # folder for diagnostic images

src_u8 = np.array(Image.open(os.path.join(HERE, 'source.jpg')).convert('RGB'))
H, W = src_u8.shape[:2]
src = src_u8.astype(np.float32)


def lum_of(img):
    return img.astype(np.float32).mean(axis=2)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def save(name, arr, mode=None):
    os.makedirs(OUT, exist_ok=True)
    im = Image.fromarray(arr, mode)
    path = os.path.join(OUT, name)
    if name.endswith('.webp'):
        im.save(path, 'WEBP', lossless=True, quality=100, method=6, exact=True)
        assert np.array_equal(np.array(Image.open(path).convert(im.mode)), np.asarray(im)), name
    else:
        im.save(path, optimize=True)


def dbg(name, arr):
    if DEBUG:
        os.makedirs(DEBUG, exist_ok=True)
        Image.fromarray(arr).save(os.path.join(DEBUG, name))


# ---------------------------------------------------------------- model mask
mask_path = os.path.join(HERE, 'model_mask.png')
if not os.path.exists(mask_path):
    from rembg import new_session, remove  # optional dependency
    m = remove(Image.open(os.path.join(HERE, 'source.jpg')).convert('RGB'),
               session=new_session('isnet-anime'), only_mask=True)
    m.save(mask_path)
model = np.array(Image.open(mask_path).convert('L')).astype(np.float32) / 255

# ---------------------------------------------------------------- 0. rig weights
STEP, MARGIN = 4, 48
N = (W + 2 * MARGIN) // STEP + 1           # vertices per side
EW = W + 2 * MARGIN                         # extended canvas
O = MARGIN


def poly_mask(pts):
    m = np.zeros((EW + 1, EW + 1), np.uint8)
    cv2.fillPoly(m, [np.array([(x + O, y + O) for x, y in pts], np.int32)], 1)
    return m


def dist_to(m):
    return cv2.distanceTransform(1 - m, cv2.DIST_L2, 5)


def ratio(inside, outside, blur):
    di, do = dist_to(inside), dist_to(outside)
    w = do / np.maximum(di + do, 1e-6)
    w = cv2.GaussianBlur(w, (0, 0), blur) if blur else w
    return np.clip(w, 0, 1)


BIG = 2000
# head bone: skull, hair, ear, jaw  vs  shoulders/back
HEAD = [(-BIG, -BIG), (BIG, -BIG), (BIG, 96), (520, 112), (470, 148), (440, 162), (398, 168),
        (372, 176), (350, 187), (330, 195), (310, 199), (292, 205), (277, 216), (268, 236),
        (264, 262), (262, 286), (257, 300), (238, 322), (196, 366), (150, 420), (-BIG, 440)]
BODY = [(-BIG, BIG), (-BIG, 520), (150, 500), (220, 430), (262, 352), (272, 318), (274, 292),
        (276, 268), (281, 248), (292, 233), (310, 223), (338, 218), (368, 214), (386, 200),
        (402, 187), (432, 181), (500, 179), (560, 185), (BIG, 150), (BIG, BIG)]
w_head = ratio(poly_mask(HEAD), poly_mask(BODY), 2.0)
w_head = smoothstep(0, 1, w_head)

# hair lag: grows with distance from the scalp and face
scalp = np.zeros((EW + 1, EW + 1), np.uint8)
cv2.ellipse(scalp, (272 + O, 138 + O), (66, 60), -20, 0, 360, 1, -1)
cv2.fillPoly(scalp, [np.array([(x + O, y + O) for x, y in
                               [(200, 172), (276, 168), (300, 200), (276, 216), (266, 240), (262, 300),
                                (206, 306), (196, 250)]], np.int32)], 1)
w_hair = smoothstep(4, 125, dist_to(scalp)) * w_head

# spine bone: upper body (with the hanging arm) vs belt and pants
UPPER = [(-BIG, -BIG), (BIG, -BIG), (BIG, 300), (680, 300), (600, 292), (520, 300), (452, 302),
         (422, 322), (412, 420), (418, 520), (440, 600), (452, 700), (462, BIG), (292, BIG),
         (292, 700), (278, 560), (262, 420), (240, 332), (-BIG, 332)]
LOWER = [(472, 498), (BIG, 470), (BIG, BIG), (482, BIG), (474, 600)]
LOWER2 = [(-BIG, 648), (280, 648), (286, 720), (286, BIG), (-BIG, BIG)]
lower = np.maximum(poly_mask(LOWER), poly_mask(LOWER2))
w_spine = ratio(poly_mask(UPPER), lower, 10.0)

W_HEAD_IMG = w_head[O:O + H, O:O + W]

# ---------------------------------------------------------------- 1. orbs
# Hand-checked centres of the sharp glowing orbs (blurred bokeh stays in the plate).
SEEDS = [(172, 135), (184, 149), (365, 154), (368, 174), (370, 196), (438, 193),
         (517, 251), (519, 274), (520, 293), (524, 310), (631, 318), (620, 352),
         (613, 385), (541, 586), (547, 609), (549, 636), (680, 595), (672, 620)]

lum = lum_of(src_u8)
lum_b = cv2.GaussianBlur(lum, (0, 0), 1.0)
yy, xx = np.mgrid[0:H, 0:W]
orbs = []
orb_mask = np.zeros((H, W), np.uint8)
for sx, sy in SEEDS:
    win = lum_b[sy - 5:sy + 6, sx - 5:sx + 6]
    iy, ix = np.unravel_index(np.argmax(win), win.shape)
    cx, cy = sx - 5 + ix, sy - 5 + iy
    r = np.hypot(xx - cx, yy - cy)
    bg = np.median(lum[(r >= 13) & (r < 17)])
    peak = lum_b[cy, cx]
    rh = 1.0
    for rr in np.arange(1.0, 12.0, 0.5):
        ring = (r >= rr - 0.5) & (r < rr + 0.5)
        if lum[ring].mean() - bg < 0.5 * (peak - bg):
            rh = rr
            break
    rg = float(min(15.0, 2.2 * rh + 3.5))
    orbs.append({'x': int(cx), 'y': int(cy), 'r': float(rh), 'g': rg})
    cv2.circle(orb_mask, (int(cx), int(cy)), int(np.ceil(rg)), 1, -1)

inp = cv2.inpaint(src_u8, orb_mask * 255, 6, cv2.INPAINT_TELEA)
noorb = np.minimum(inp, src_u8)                      # keeps darker texture -> exact
light = (src_u8.astype(np.int16) - noorb.astype(np.int16)).astype(np.float32)  # >= 0

# soft partition of the light between overlapping orbs (sums to `light`)
gw = []
for o in orbs:
    sig = max(2.0, o['g'] / 2.2)
    gw.append(np.exp(-((xx - o['x']) ** 2 + (yy - o['y']) ** 2) / (2 * sig * sig)))
gw = np.stack(gw)
gsum = gw.sum(0) + 1e-12

pad = 1
tiles = []
for i, o in enumerate(orbs):
    hs = int(np.ceil(o['g'])) + 1
    x0, y0 = o['x'] - hs, o['y'] - hs
    size = 2 * hs + 1
    part = light[y0:y0 + size, x0:x0 + size] * (gw[i] / gsum)[y0:y0 + size, x0:x0 + size, None]
    o.update({'px': int(x0), 'py': int(y0), 'size': int(size)})
    tiles.append(part)
# fix rounding so the integer tiles add up to the exact light image
acc = np.zeros((H, W, 3), np.int32)
rounded = []
for o, t in zip(orbs, tiles):
    q = np.rint(t).astype(np.int32)
    rounded.append(q)
    acc[o['py']:o['py'] + o['size'], o['px']:o['px'] + o['size']] += q
resid = light.astype(np.int32) - acc
for o, q in zip(orbs, rounded):
    ys, xs = slice(o['py'], o['py'] + o['size']), slice(o['px'], o['px'] + o['size'])
    d = (np.hypot(xx[ys, xs] - o['x'], yy[ys, xs] - o['y']) <= o['g'] + 1)[..., None]
    fix = resid[ys, xs] * d
    q += fix
    resid[ys, xs] -= fix
    np.clip(q, 0, 255, out=q)

atlas_w = 256
cx_, cy_, row_h = pad, pad, 0
for o in orbs:
    if cx_ + o['size'] + pad > atlas_w:
        cx_, cy_ = pad, cy_ + row_h + pad
        row_h = 0
    o['u'], o['v'] = cx_, cy_
    cx_ += o['size'] + pad
    row_h = max(row_h, o['size'])
atlas_h = cy_ + row_h + pad
atlas = np.zeros((atlas_h, atlas_w, 3), np.uint8)
for o, q in zip(orbs, rounded):
    atlas[o['v']:o['v'] + o['size'], o['u']:o['u'] + o['size']] = q.astype(np.uint8)

# ---------------------------------------------------------------- 2. figure matte
lum_n = lum_of(noorb)
dark = (lum_n < 85).astype(np.uint8)
dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))

manual_bg = np.zeros((H, W), np.uint8)
manual_bg[:, :18] = 1                                            # smoke along the left edge
cv2.fillPoly(manual_bg, [np.array([(36, 0), (142, 0), (142, 28), (98, 66),
                                   (70, 70), (56, 66), (40, 46)], np.int32)], 1)  # smoke above top-left spike
ink = ndi.binary_fill_holes(dark).astype(np.uint8) * (1 - manual_bg)

gc = np.full((H, W), cv2.GC_PR_BGD, np.uint8)
gc[model >= 0.5] = cv2.GC_PR_FGD
gc[cv2.erode((model > 0.97).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0] = cv2.GC_FGD
gc[ink > 0] = cv2.GC_FGD
gc[model < 0.12] = cv2.GC_BGD
dist_ink = cv2.distanceTransform(1 - dark, cv2.DIST_L2, 5)
flat = cv2.GaussianBlur(np.abs(lum_n - cv2.GaussianBlur(lum_n, (0, 0), 2)), (0, 0), 3) < 4
gc[(dist_ink > 14) & flat & (model < 0.8)] = cv2.GC_BGD
gc[manual_bg > 0] = cv2.GC_BGD
bgd, fgd = np.zeros((1, 65), np.float64), np.zeros((1, 65), np.float64)
cv2.grabCut(noorb[..., ::-1].copy(), gc, None, bgd, fgd, 6, cv2.GC_INIT_WITH_MASK)
fig = ((gc == cv2.GC_FGD) | (gc == cv2.GC_PR_FGD)).astype(np.uint8)
n, lab, stats, _ = cv2.connectedComponentsWithStats(fig, 8)
fig = (lab == (np.argmax(stats[1:, cv2.CC_STAT_AREA]) + 1)).astype(np.uint8)
# semi-transparent hatched streak beside the upper-right spike belongs to the hair
cv2.fillPoly(fig, [np.array([(450, 121), (468, 97), (490, 66), (496, 72), (482, 100), (464, 126)], np.int32)], 1)
# rescue thin ink tips that the graph cut trimmed: dark pixels touching the figure
near = cv2.dilate(fig, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13)))
tips = ((lum_n < 110) & (near > 0) & (manual_bg == 0)).astype(np.uint8)
fig = cv2.morphologyEx(np.maximum(fig, tips), cv2.MORPH_CLOSE,
                       cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))
fig = ndi.binary_fill_holes(fig).astype(np.uint8)
# opaque figure = matte + the anti-aliased rim of the ink outline.  Where the rig
# moves only a few pixels (body), the matte is looser so faint outer strokes and
# the lit rim travel with the body; the head and hair keep the tight matte.
alpha = cv2.dilate(fig, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
loose = cv2.dilate(fig, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (33, 33)))
body_zone = (W_HEAD_IMG < 0.35).astype(np.uint8)
alpha = np.maximum(alpha, loose * body_zone)
alpha = ndi.binary_fill_holes(alpha).astype(np.uint8)

# ---------------------------------------------------------------- 3. background fill
d_out = cv2.distanceTransform(1 - alpha, cv2.DIST_L2, 5)
known = (d_out > 16).astype(np.float32)


def push_pull(img, k):
    levels = [(img * k[..., None], k)]
    while min(levels[-1][1].shape) > 6:
        v, kk = levels[-1]
        levels.append((cv2.pyrDown(v), cv2.pyrDown(kk)))
    v, kk = levels[-1]
    est = v / np.maximum(kk, 1e-6)[..., None]
    for v, kk in reversed(levels[:-1]):
        up = cv2.pyrUp(est, dstsize=(v.shape[1], v.shape[0]))
        c = v / np.maximum(kk, 1e-6)[..., None]
        w = np.clip(kk * 4, 0, 1)[..., None]
        est = c * w + up * (1 - w)
    return est


fill = push_pull(noorb.astype(np.float32), known)
fill = cv2.GaussianBlur(fill, (0, 0), 1.2) * (1 - known[..., None]) + noorb * known[..., None]

# ---------------------------------------------------------------- 4. plate + halo
nf = noorb.astype(np.float32)
excess = np.maximum(nf - fill, 0)
b = smoothstep(18, 10, d_out)[..., None]
plate = np.where(alpha[..., None] > 0, fill, nf - b * excess)
plate_u8 = np.clip(np.rint(plate), 0, 255).astype(np.uint8)
halo = np.where(alpha[..., None] > 0, 0, noorb.astype(np.int16) - plate_u8.astype(np.int16))
halo_u8 = np.clip(halo, 0, 255).astype(np.uint8)

figure_rgba = np.dstack([noorb, (alpha * 255).astype(np.uint8)])

# ---------------------------------------------------------------- 5. aura map
af = alpha.astype(np.float32)
aura = 0.5 * cv2.GaussianBlur(af, (0, 0), 2.5) + 0.8 * cv2.GaussianBlur(af, (0, 0), 9) \
    + 0.6 * cv2.GaussianBlur(af, (0, 0), 24)
aura = np.clip(aura, 0, 1) * (1 - af)
aura_u8 = np.clip(np.rint(aura * 255), 0, 255).astype(np.uint8)

# ---------------------------------------------------------------- 6. rig grid
g = np.arange(N) * STEP          # extended-canvas coordinates of the vertices
rig = np.dstack([w_spine[np.ix_(g, g)], w_head[np.ix_(g, g)], w_hair[np.ix_(g, g)]])
rig_u8 = np.clip(np.rint(rig * 255), 0, 255).astype(np.uint8)

meta = {
    'size': [W, H],
    'grid': {'n': int(N), 'step': STEP, 'origin': -MARGIN},
    'bones': {
        'root': {'pivot': [520, 1150]},
        'spine': {'pivot': [560, 540]},
        'head': {'pivot': [335, 262], 'forward': [-0.8, 0.6]},
    },
    'orbs': [{k: (round(v, 2) if isinstance(v, float) else v) for k, v in o.items()} for o in orbs],
    'atlas': [atlas_w, int(atlas_h)],
}

# ---------------------------------------------------------------- write
save('figure.webp', figure_rgba, 'RGBA')
save('plate.webp', plate_u8, 'RGB')
save('halo.webp', halo_u8, 'RGB')
save('aura.webp', aura_u8, 'L')
save('orbs.webp', atlas, 'RGB')
save('rig.png', rig_u8, 'RGB')
meta['files'] = {n: os.path.getsize(os.path.join(OUT, n)) for n in
                 ['figure.webp', 'plate.webp', 'halo.webp', 'aura.webp', 'orbs.webp', 'rig.png']}
with open(os.path.join(OUT, 'rig.json'), 'w') as f:
    json.dump(meta, f, indent=1)

# ---------------------------------------------------------------- verify rest composite
a = alpha[..., None].astype(np.int32)
comp = a * noorb.astype(np.int32) + (1 - a) * plate_u8.astype(np.int32) + halo_u8.astype(np.int32)
for o, q in zip(orbs, rounded):
    comp[o['py']:o['py'] + o['size'], o['px']:o['px'] + o['size']] += q
diff = np.abs(comp - src_u8.astype(np.int32))
print('orbs', len(orbs), 'atlas', atlas.shape, 'grid', N, 'x', N)
print('rest composite vs source: max diff %d, mean %.4f, pixels off %d' %
      (diff.max(), diff.mean(), int((diff.max(axis=2) > 0).sum())))

if DEBUG:
    dbg('dbg_plate.png', plate_u8)
    dbg('dbg_halo_x4.png', np.clip(halo_u8.astype(np.int32) * 4, 0, 255).astype(np.uint8))
    dbg('dbg_alpha.png', (alpha * 255).astype(np.uint8))
    dbg('dbg_aura.png', aura_u8)
    crop = slice(O, O + H), slice(O, O + W)
    wh, wr, ws = w_head[crop], w_hair[crop], w_spine[crop]
    col = np.zeros((H, W, 3), np.float32)
    col[..., 0] = ws * (1 - wh)          # spine: red
    col[..., 1] = wh * (1 - wr)          # head: green
    col[..., 2] = wr                     # hair lag: blue
    vis = src * 0.45 + col * 255 * 0.55
    dbg('dbg_weights.png', np.clip(vis, 0, 255).astype(np.uint8))
