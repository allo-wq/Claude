"""Shared drawing helpers (pycairo)."""
import math
import cairo
import numpy as np

W, H = 1920, 1080
FPS = 30
FONT = "DejaVu Sans"
FONT_COND = "DejaVu Sans Condensed"
MONO = "DejaVu Sans Mono"

SPEED_COL = {
    20: (0.30, 0.85, 0.50),
    40: (0.98, 0.80, 0.20),
    80: (1.00, 0.55, 0.18),
    100: (0.95, 0.26, 0.24),
}
ACCENT = (0.35, 0.78, 1.0)
WHITE = (0.96, 0.97, 0.98)
GREY = (0.62, 0.66, 0.72)


def hexc(h, a=None):
    h = h.lstrip('#')
    c = tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return c if a is None else c + (a,)


def lerp(a, b, t):
    return a + (b - a) * t


def lerpc(c1, c2, t):
    return tuple(lerp(a, b, t) for a, b in zip(c1, c2))


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def smooth(t):
    t = clamp(t)
    return t * t * (3 - 2 * t)


def ease_out(t):
    t = clamp(t)
    return 1 - (1 - t) ** 3


def ease_in_out(t):
    t = clamp(t)
    return 4 * t ** 3 if t < 0.5 else 1 - (-2 * t + 2) ** 3 / 2


def fade(t, t_in, t_out, d_in=0.3, d_out=0.3):
    """Opacity ramp: 0 before t_in, 1 between, 0 after t_out."""
    if t < t_in or t > t_out:
        return 0.0
    a = smooth((t - t_in) / d_in) if d_in > 0 else 1.0
    b = smooth((t_out - t) / d_out) if d_out > 0 else 1.0
    return min(a, b)


def new_surface():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    return s, cairo.Context(s)


def set_world(ctx, ox, oy, scale):
    """Metres, z-up world coordinates; (ox, oy) = pixel of world origin."""
    ctx.identity_matrix()
    ctx.translate(ox, oy)
    ctx.scale(scale, -scale)


def catmull(ctx, pts, closed=True, tension=1.0, move=True):
    n = len(pts)
    if n < 2:
        return
    if move:
        ctx.move_to(*pts[0])
    else:
        ctx.line_to(*pts[0])
    rng = range(n) if closed else range(n - 1)
    for i in rng:
        p0 = pts[(i - 1) % n] if (closed or i > 0) else pts[i]
        p1 = pts[i]
        p2 = pts[(i + 1) % n]
        p3 = pts[(i + 2) % n] if (closed or i + 2 < n) else pts[(i + 1) % n]
        k = tension / 6.0
        c1 = (p1[0] + (p2[0] - p0[0]) * k, p1[1] + (p2[1] - p0[1]) * k)
        c2 = (p2[0] - (p3[0] - p1[0]) * k, p2[1] - (p3[1] - p1[1]) * k)
        ctx.curve_to(c1[0], c1[1], c2[0], c2[1], p2[0], p2[1])
    if closed:
        ctx.close_path()


def poly(ctx, pts, closed=True):
    ctx.move_to(*pts[0])
    for p in pts[1:]:
        ctx.line_to(*p)
    if closed:
        ctx.close_path()


def rrect(ctx, x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()


def ellipse(ctx, cx, cy, rx, ry, rot=0.0):
    ctx.save()
    ctx.translate(cx, cy)
    ctx.rotate(rot)
    ctx.scale(rx, ry)
    ctx.new_sub_path()
    ctx.arc(0, 0, 1, 0, 2 * math.pi)
    ctx.restore()


def font(ctx, size, bold=False, mono=False, cond=False):
    face = MONO if mono else (FONT_COND if cond else FONT)
    ctx.select_font_face(face, cairo.FONT_SLANT_NORMAL,
                         cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(size)


def text(ctx, s, x, y, size=28, color=WHITE, alpha=1.0, bold=False, align='left',
         mono=False, shadow=True, cond=False, spacing=0.0):
    """Draw text in device pixels. y = baseline."""
    ctx.save()
    ctx.identity_matrix()
    font(ctx, size, bold, mono, cond)
    if spacing:
        w = sum(ctx.text_extents(ch).x_advance + spacing for ch in s) - spacing
    else:
        w = ctx.text_extents(s).x_advance
    if align == 'center':
        x -= w / 2
    elif align == 'right':
        x -= w
    passes = [(2, 2, (0, 0, 0), 0.55 * alpha)] if shadow else []
    passes.append((0, 0, color, alpha))
    for dx, dy, col, a in passes:
        ctx.set_source_rgba(*col[:3], a)
        if spacing:
            cx = x + dx
            for ch in s:
                ctx.move_to(cx, y + dy)
                ctx.show_text(ch)
                cx += ctx.text_extents(ch).x_advance + spacing
        else:
            ctx.move_to(x + dx, y + dy)
            ctx.show_text(s)
    ctx.new_path()
    ctx.restore()
    return w


def text_width(ctx, s, size, bold=False, mono=False):
    ctx.save()
    font(ctx, size, bold, mono)
    w = ctx.text_extents(s).x_advance
    ctx.restore()
    return w


def wrap(ctx, s, size, max_w, bold=False):
    words = s.split()
    lines, cur = [], ''
    for w_ in words:
        t = (cur + ' ' + w_).strip()
        if text_width(ctx, t, size, bold) > max_w and cur:
            lines.append(cur)
            cur = w_
        else:
            cur = t
    if cur:
        lines.append(cur)
    return lines


def panel(ctx, x, y, w, h, alpha=0.72, r=14, border=(1, 1, 1), border_a=0.14):
    ctx.save()
    ctx.identity_matrix()
    rrect(ctx, x, y, w, h, r)
    ctx.set_source_rgba(0.03, 0.05, 0.08, alpha)
    ctx.fill_preserve()
    ctx.set_source_rgba(*border, border_a * (alpha / 0.72))
    ctx.set_line_width(1.5)
    ctx.stroke()
    ctx.restore()


def glow_stroke(ctx, color, width, alpha=1.0, layers=4, spread=3.0):
    """Stroke current path with a soft glow (path preserved until final stroke)."""
    for i in range(layers, 0, -1):
        ctx.set_source_rgba(*color[:3], alpha * 0.10)
        ctx.set_line_width(width * (1 + spread * i / layers))
        ctx.stroke_preserve()
    ctx.set_source_rgba(*color[:3], alpha)
    ctx.set_line_width(width)
    ctx.stroke()


def numpy_to_surface(arr):
    """arr: HxWx4 uint8 (B,G,R,A premultiplied order for ARGB32 little endian)."""
    h, w = arr.shape[:2]
    stride = cairo.ImageSurface.format_stride_for_width(cairo.FORMAT_ARGB32, w)
    buf = np.zeros((h, stride // 4, 4), dtype=np.uint8)
    buf[:, :w] = arr
    surf = cairo.ImageSurface.create_for_data(bytearray(buf.tobytes()), cairo.FORMAT_ARGB32, w, h, stride)
    return surf


_cache = {}


def _upsample(a, f):
    """Bilinear-ish upsample of a periodic 2-D array by integer factor f."""
    h, w = a.shape
    yi = np.arange(h * f) / f
    xi = np.arange(w * f) / f
    y0 = np.floor(yi).astype(int)
    x0 = np.floor(xi).astype(int)
    fy = (yi - y0)[:, None]
    fx = (xi - x0)[None, :]
    y1 = (y0 + 1) % h
    x1 = (x0 + 1) % w
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    a00 = a[y0][:, x0]
    a01 = a[y0][:, x1]
    a10 = a[y1][:, x0]
    a11 = a[y1][:, x1]
    return (a00 * (1 - fx) + a01 * fx) * (1 - fy) + (a10 * (1 - fx) + a11 * fx) * fy


def noise_pattern(key, size, base, amp, seed, scale_blobs=True, alpha=255):
    """Repeating smooth grey-ish noise texture as a cairo SurfacePattern."""
    if key in _cache:
        return _cache[key]
    rng = np.random.default_rng(seed)
    n = 0.35 * rng.normal(0, 1, (size, size))
    if scale_blobs:
        for f, w in ((32, 1.0), (16, 0.6), (8, 0.4), (4, 0.25)):
            n += w * _upsample(rng.normal(0, 1, (size // f, size // f)), f)
    img = np.zeros((size, size, 4), dtype=np.uint8)
    for ch, b in enumerate(base[::-1]):  # BGR order
        img[..., ch] = np.clip(b * 255 + amp * 255 * n, 0, 255) * alpha / 255
    img[..., 3] = alpha
    surf = numpy_to_surface(img)
    pat = cairo.SurfacePattern(surf)
    pat.set_extend(cairo.EXTEND_REPEAT)
    pat.set_filter(cairo.FILTER_GOOD)
    _cache[key] = (pat, surf)
    return _cache[key]


def grain_surface(idx):
    key = ('grain', idx % 6)
    if key in _cache:
        return _cache[key]
    rng = np.random.default_rng(1000 + idx % 6)
    g = rng.integers(0, 255, (H // 2, W // 2), dtype=np.uint8)
    a = 14
    img = np.zeros((H // 2, W // 2, 4), dtype=np.uint8)
    v = (g.astype(np.uint16) * a // 255).astype(np.uint8)
    img[..., 0] = v
    img[..., 1] = v
    img[..., 2] = v
    img[..., 3] = a
    surf = numpy_to_surface(img)
    _cache[key] = surf
    return surf


def post(ctx, frame_idx, vignette=0.55, grain=True):
    """Vignette + film grain."""
    ctx.save()
    ctx.identity_matrix()
    g = cairo.RadialGradient(W / 2, H / 2, H * 0.35, W / 2, H / 2, H * 1.05)
    g.add_color_stop_rgba(0, 0, 0, 0, 0)
    g.add_color_stop_rgba(1, 0, 0, 0, vignette)
    ctx.set_source(g)
    ctx.paint()
    if grain:
        s = grain_surface(frame_idx)
        ctx.scale(2, 2)
        ctx.set_source_surface(s, 0, 0)
        ctx.set_operator(cairo.OPERATOR_ADD)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)
    ctx.restore()


def corner_marks(ctx, x, y, w, h, l=26, col=(1, 1, 1), a=0.55, lw=2):
    ctx.save()
    ctx.identity_matrix()
    ctx.set_source_rgba(*col, a)
    ctx.set_line_width(lw)
    for (cx, cy, dx, dy) in ((x, y, 1, 1), (x + w, y, -1, 1), (x, y + h, 1, -1), (x + w, y + h, -1, -1)):
        ctx.move_to(cx + dx * l, cy)
        ctx.line_to(cx, cy)
        ctx.line_to(cx, cy + dy * l)
    ctx.stroke()
    ctx.restore()
