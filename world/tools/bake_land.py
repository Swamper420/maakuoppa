"""The fixed map of Maakuoppa: land, snow, forest, boulders, stumps, forage spots.

    python -I world/tools/bake_land.py OUT_DIR      then      tools/run.sh --headless --script res://world/bake/pack_land.gd -- --in=OUT_DIR

One metre grid of 513 x 513 vertices on whole metres around the origin, north is -z. Everything is drawn from one seed.
"""
import json, pathlib, sys
import numpy as np
from scipy import ndimage as nd

SEED = 1939
HALF, N = 256, 513
FAR_CELL, FAR_HALF = 16, 768
rng = np.random.default_rng(SEED)

# x, z, yaw in degrees (0: front is north), radius kept free of trees, radius made level (0: leave the land alone)
SITES = {
    "start": (-50, 104, -62, 3.5, 0), "dugout": (-20, 120, 0, 7.5, 9), "ridge": (10, 60, 150, 5, 0),
    "mast": (150, 90, 65, 13, 9), "cabin": (-118, -34, -74, 13, 8), "lake": (-40, -70, 0, 0, 0),
    "depot": (120, -40, 90, 24, 15), "uplink": (-30, -95, 180, 0, 0), "stand": (60, 10, 20, 6, 3.5),
    "bog": (-130, 130, 0, 0, 0), "menu": (-22, -15, 8, 5, 0),
}
LAKE = (-40, -70, 66, 46)
CUT = (120, -40, 52, 40)        # clear-cut around the charging yard
BOG = (-130, 130, 58, 44)
ESKER = np.array([(-330, 20), (-230, 74), (-120, 60), (-45, 66), (10, 60), (70, 48), (118, 62), (150, 90), (205, 140), (320, 190)], float)
ROAD = np.array([(140, -40), (175, -58), (205, -100), (232, -150), (262, -200), (400, -320)], float)
ICE = 0.0

lattices = {}


def noise(x, z, size, key):
    """Smooth noise around 0, roughly -1..1, features about `size` metres."""
    if key not in lattices:
        lattices[key] = np.random.default_rng([SEED, key]).uniform(-1, 1, (96, 96))
    shape = np.shape(x)
    c = np.stack([np.ravel(z) / size + 40.3 + key * .37, np.ravel(x) / size + 43.7 + key * .73])
    return nd.map_coordinates(lattices[key], c, order=3, mode="grid-wrap").reshape(shape) * 1.35


def fbm(x, z, size, key, octaves=3):
    return sum(noise(x, z, size / 2.1 ** i, key + i) * .5 ** i for i in range(octaves))


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def along(line, x, z):
    """Distance to a polyline and how far along it, 0..1."""
    best = np.full(np.shape(x), 1e9)
    where = np.zeros(np.shape(x))
    n = len(line) - 1
    for i in range(n):
        a, d = line[i], line[i + 1] - line[i]
        t = np.clip(((x - a[0]) * d[0] + (z - a[1]) * d[1]) / (d @ d), 0, 1)
        r = np.hypot(x - a[0] - d[0] * t, z - a[1] - d[1] * t)
        where = np.where(r < best, (i + t) / n, where)
        best = np.minimum(best, r)
    return best, where


def oval(shape, x, z, key, rough=.16):
    """Below 1 inside an oval with a natural outline."""
    cx, cz, a, b = shape
    return np.hypot((x - cx) / a, (z - cz) / b) + rough * noise(x, z, 34, key) + rough * .4 * noise(x, z, 13, key + 1)


def raw_soil(x, z):
    h = 5.6 + 3.4 * fbm(x, z, 170, 1) + 1.1 * fbm(x, z, 46, 5) + .28 * fbm(x, z, 13, 9)
    d, t = along(ESKER, x + 9 * noise(x, z, 70, 12), z + 9 * noise(x, z, 70, 13))
    crest = 8.2 + 1.8 * np.sin(t * 23) + 1.2 * noise(x, z, 40, 14)
    h += crest * np.exp(-(d / 15.5) ** 2 * .5 - (d / 34) ** 4)
    # Kettle holes that the ice left beside the ridge.
    for cx, cz, r, deep in ((-88, 88, 17, 3.2), (52, 88, 21, 3.6), (30, 150, 24, 2.6), (-60, 170, 26, 2.2), (190, 20, 26, 3.0)):
        h -= deep * np.exp(-((x - cx) ** 2 + (z - cz) ** 2) / (2 * (r * .55) ** 2))
    h += 5.0 * np.exp(-((x - 152) ** 2 + (z - 94) ** 2) / (2 * 24 ** 2))
    # Hills far away close the horizon.
    r = np.hypot(x, z)
    h += smooth(270, 700, r) * (16 + 13 * noise(x, z, 260, 15))
    bog = oval(BOG, x, z, 16)
    h = h * smooth(.72, 1.28, bog) + (3.4 + .10 * noise(x, z, 5, 18)) * (1 - smooth(.72, 1.28, bog))
    lake = oval(LAKE, x, z, 20)
    near = smooth(1.02, 1.9, lake)
    h = np.where(lake > 1, (1.5 + 1.2 * noise(x, z, 30, 22)) * (1 - near) + h * near, h)
    h = np.where(lake > 1, ICE + np.maximum(h - ICE, .5) * smooth(.985, 1.16, lake), ICE - .05)
    return h, lake, bog


def level(x, z, h, sites):
    for name, (cx, cz, yaw, clear, flat) in SITES.items():
        if flat:
            r = np.hypot(x - cx, z - cz)
            if name == "dugout":   # 14 m of clear flat ground in front of the slit
                r = np.minimum(r, np.hypot(x - cx, np.maximum(np.abs(z - (cz - 9)) - 6, 0)) + 2)
            k = 1 - smooth(flat, flat * 1.7 + 4, r)
            h = h * (1 - k) + sites[name] * k
    return h


def write(path, a, kind):
    np.ascontiguousarray(a).astype(kind).tofile(path)


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    axis = np.arange(-HALF, HALF + 1).astype(float)
    x, z = np.meshgrid(axis, axis)
    soil, lake, bog = raw_soil(x, z)
    at = lambda a, px, pz: nd.map_coordinates(a, [np.atleast_1d(np.asarray(pz, float)) + HALF, np.atleast_1d(np.asarray(px, float)) + HALF], order=1, mode="nearest")
    levels = {k: float(at(nd.gaussian_filter(soil, 5), v[0], v[1])[0]) for k, v in SITES.items()}
    levels["cabin"] = 2.1
    soil = level(x, z, soil, levels)
    esker, esker_t = along(ESKER, x, z)
    road, _ = along(ROAD, x, z)
    cut = oval(CUT, x, z, 24, .12)
    relief = soil - nd.gaussian_filter(soil, 14)

    # ---- forest
    # Trees per square metre, then a share of each kind.
    thick = fbm(x, z, 40, 30)
    small = noise(x, z, 15, 34)
    density = .0285 * np.clip(1 + .75 * thick + .45 * small, .12, 2.4)
    on_ridge = np.exp(-(esker / 24) ** 2)
    density *= 1 - .38 * on_ridge
    density = np.where(cut < 1, .0016, density * smooth(1.0, 1.08, cut) + .0016 * (1 - smooth(1.0, 1.08, cut)))
    density = np.where(bog < 1.02, .016 * np.clip(1 + small + .5 * thick, .1, 2.6), density)
    density *= smooth(1.02, 1.10, lake) * (1 + .7 * np.exp(-((lake - 1.14) / .08) ** 2))
    density *= smooth(3.2, 5.5, road)
    dug = SITES["dugout"]
    lane = (np.abs(x - dug[0]) < 5 + .30 * np.abs(z - dug[1])) & (z < dug[1]) & (z > dug[1] - 17)
    density[lane] = 0
    # A sight line from the slit up to the ridge: the forest is thin there, never empty.
    glade = np.exp(-((x + 14) / 9) ** 2) * (z < 104) * (z > 66)
    density *= 1 - .72 * glade
    for name, (cx, cz, yaw, clear, flat) in SITES.items():
        if clear:
            density *= smooth(clear - .5, clear + 1.5, np.hypot(x - cx, z - cz))
    # The view over the lake from its south shore.
    mx, mz = SITES["menu"][:2]
    density *= 1 - ((z < mz + 4) & (np.abs(x - mx) < 7 + .9 * np.abs(z - mz)) & (z > mz - 22))

    trees = []
    grid = {}

    def free(px, pz, room):
        c = (int(px // 3), int(pz // 3))
        for i in range(-1, 2):
            for j in range(-1, 2):
                for ox, oz, o in grid.get((c[0] + i, c[1] + j), ()):
                    if (ox - px) ** 2 + (oz - pz) ** 2 < (max(room, o) if min(room, o) > .9 else .8) ** 2:
                        return False
        grid.setdefault(c, []).append((px, pz, room))
        return True

    count = int(density.sum() * 3.4)
    flat = np.cumsum(density.ravel())
    pick = np.searchsorted(flat, rng.uniform(0, flat[-1], count))
    px = x.ravel()[pick] + rng.uniform(-.5, .5, count)
    pz = z.ravel()[pick] + rng.uniform(-.5, .5, count)
    ridge_at, bog_at, lake_at, thick_at, relief_at, cut_at = (at(a, px, pz) for a in (on_ridge, bog, lake, thick, relief, cut))
    limit = density.sum() * 1.22
    # 0 spruce to the ground, 1 forest spruce with bare foot, 2 young spruce, 3 spruce heavy with tykky, 4 tall pine, 5 younger pine, 6 birch, 7 dead pine
    for i in range(count):
        if len(trees) >= limit:
            break
        u, v = rng.random(2)
        if bog_at[i] < 1.02:
            kind = 7 if u < .40 else (5 if u < .92 else 2)
        elif cut_at[i] < 1:
            kind = 4 if u < .6 else (6 if u < .85 else 7)
        elif lake_at[i] < 1.24:
            kind = 6 if u < .46 else (0 if u < .72 else (1 if u < .84 else 4))
        else:
            pine = np.clip(.12 + .95 * ridge_at[i] + .10 * relief_at[i], .05, .88)
            if u < pine:
                kind = 4 if v < .62 else (5 if v < .95 else 7)
            elif v < .16:
                kind = 0
            elif v < .52:
                kind = 1
            elif v < .72:
                kind = 2
            elif v < .89:
                kind = 3
            else:
                kind = 6
        tall = {0: (9, 16), 1: (11, 19), 2: (1.0, 4.2), 3: (8, 15), 4: (13, 21), 5: (6, 12), 6: (7, 14), 7: (6, 13)}[kind]
        tall = rng.uniform(*tall) * (1 if bog_at[i] > 1.02 else .55)
        girth = tall * rng.uniform(.88, 1.18)
        room = {0: 2.6, 1: 2.0, 2: 1.0, 3: 2.1, 4: 2.3, 5: 1.7, 6: 1.6, 7: 1.8}[kind] * rng.uniform(.75, 1.2) * (.8 if thick_at[i] > .35 else 1)
        if not free(px[i], pz[i], room):
            continue
        foot = {0: .0118, 1: .0110, 2: .0120, 3: .0118, 4: .0086, 5: .0090, 6: .0095, 7: .0120}[kind] * girth
        trees.append((px[i], pz[i], tall, girth, kind, rng.uniform(0, 2 * np.pi), np.clip(rng.normal(.52 if kind != 3 else .92, .13), .2, 1), rng.random(), foot))
    trees = np.array(trees)
    trees = np.column_stack([trees, at(soil, trees[:, 0], trees[:, 1])])

    # ---- cover overhead
    crown = {0: .185, 1: .150, 2: .20, 3: .13, 4: .16, 5: .17, 6: .15, 7: .05}
    shade = {0: .86, 1: .74, 2: .34, 3: .86, 4: .42, 5: .45, 6: .20, 7: .08}
    clear_sky = np.ones((N, N))
    litter = np.zeros((N, N))
    well = np.zeros((N, N))
    for t in trees:
        r = crown[int(t[4])] * t[3] * 1.12
        reach = int(np.ceil(max(r, 1.6))) + 1
        ix, iz = int(round(t[0])) + HALF, int(round(t[1])) + HALF
        cut_ = np.s_[max(iz - reach, 0):iz + reach + 1, max(ix - reach, 0):ix + reach + 1]
        if clear_sky[cut_].size == 0:
            continue
        d = np.hypot(x[cut_] - t[0], z[cut_] - t[1])
        k = int(t[4])
        clear_sky[cut_] *= 1 - shade[k] * (1 - smooth(r * .55, r * 1.15, d)) * min(1, t[2] / 5)
        if k in (0, 1, 3):
            litter[cut_] = np.maximum(litter[cut_], .85 * (1 - smooth(.5, r * .95, d)))
        elif k in (4, 5):
            litter[cut_] = np.maximum(litter[cut_], .35 * (1 - smooth(.3, r * .7, d)))
        if t[2] > 5:
            well[cut_] = np.maximum(well[cut_], (.8 if k in (0, 1, 3) else .35) * (1 - smooth(.4, max(r * .8, 1.5), d)))
    canopy = nd.gaussian_filter(1 - clear_sky, .7)

    # ---- snow
    lee = nd.gaussian_filter(soil, 6) - soil
    snow = .78 + .24 * fbm(x, z, 24, 40) + .14 * noise(x, z, 6, 44) + .20 * np.clip(lee, -1, 1.4) - .22 * on_ridge
    snow = snow * (1 - .34 * canopy) * (1 - .62 * well)
    snow = np.where(bog < 1.05, .55 + .14 * noise(x, z, 7, 45), snow)
    snow = np.clip(snow, .06, 1.4)
    # Wind lays the snow of the lake in long low ridges and sweeps some of the ice bare.
    a = np.radians(24)
    u, v = x * np.cos(a) + z * np.sin(a), -x * np.sin(a) + z * np.cos(a)
    sastrugi = noise(u / 3.6, v, 5.0, 46) * .5 + noise(u / 3, v, 2.7, 47) * .35
    on_ice = np.clip(.15 + .10 * sastrugi + .06 * noise(x, z, 40, 48), .0, .42)
    shore = smooth(.93, 1.0, lake)
    snow = np.where(lake < 1, on_ice * (1 - shore) + .55 * shore, snow)
    crust = np.where(lake < 1, .55 + .45 * (1 - smooth(.02, .09, on_ice)), 0) * (1 - shore)
    crust = np.maximum(crust, .30 * smooth(1.0, .8, cut))
    k = 1 - smooth(1.2, 3.0, road)
    snow = snow * (1 - k) + .22 * k
    crust = np.maximum(crust, .35 * k)
    # A drift for the man who lies in it when the game begins.
    sx, sz = SITES["start"][:2]
    drift = np.exp(-(((x - sx) / 4.5) ** 2 + ((z - sz) / 3.5) ** 2))
    snow = snow * (1 - drift) + 1.25 * drift
    top = soil + snow
    top_soft = nd.gaussian_filter(top, .8)
    top = np.where(lake > 1.0, np.maximum(top_soft, soil + .02), top)
    # The pit sits on level snow.
    dug_level = levels["dugout"] + .62
    r = np.minimum(np.hypot(x - dug[0], z - dug[1]), np.hypot(x - dug[0], np.maximum(np.abs(z - (dug[1] - 9)) - 6, 0)) + 2)
    k = 1 - smooth(8.5, 15, r)
    swell = .05 * noise(x, z, 5, 49) * smooth(4.5, 8, np.hypot(x - dug[0], z - dug[1] - 1))
    top = top * (1 - k) + (dug_level + swell) * k
    # Swept floors: the cabin's room and the slab of the yard are flush with the land, see places.gd.
    for name, hx, hz, lift in (("cabin", 3.6, 3.1, .45), ("depot", 11, 9, .25)):
        cx, cz, yaw = SITES[name][:3]
        a = np.radians(yaw)
        lx, lz = (x - cx) * np.cos(a) - (z - cz) * np.sin(a), (x - cx) * np.sin(a) + (z - cz) * np.cos(a)
        d = np.maximum(np.abs(lx) - hx, np.abs(lz) - hz)
        k = 1 - smooth(-.2, 1.4, d)
        floor = levels[name] + lift
        soil = soil * (1 - k) + (floor - .03) * k
        top = np.where(d < 0, floor, np.where(d < 5, top * (1 - k) + (floor + .02) * k, top))
        levels[name] = floor
    top = np.maximum(top, soil)
    depth = np.clip(top - soil, 0, 1.4)
    soil = top - depth

    # ---- things on the ground: kind, x, z, y of the soil, yaw, size, squash, seed
    props = []

    def put(kind, qx, qz, size, squash=1.0, room=None):
        room = size * 1.15 + .3 if room is None else room
        if max(abs(qx), abs(qz)) > HALF - 3 or (room > 0 and not free(qx, qz, room)):
            return False
        props.append((kind, qx, qz, float(at(soil, qx, qz)[0]), rng.uniform(0, 2 * np.pi), size, squash, rng.random()))
        return True

    def spots(weight, n):
        c = np.cumsum(np.clip(weight, 0, None).ravel())
        p = np.searchsorted(c, rng.uniform(0, c[-1], n))
        return zip(x.ravel()[p] + rng.uniform(-.5, .5, n), z.ravel()[p] + rng.uniform(-.5, .5, n))

    land = (lake > 1.06) & (bog > 1.02) & (road > 4)
    for name, (cx, cz, yaw, clear, flat) in SITES.items():
        if clear:
            land &= np.hypot(x - cx, z - cz) > clear + (2 if name != "start" else 0)
    land &= ~lane
    stony = np.clip(noise(x, z, 30, 60), 0, 1) ** 1.5 + .06 + .5 * np.exp(-((esker - 26) / 9) ** 2)
    for qx, qz in spots(land * stony, 520):                                       # 0 boulders
        put(0, qx, qz, float(np.clip(rng.lognormal(-.55, .55), .28, 2.3)), rng.uniform(.62, .95))
    for qx, qz in spots(((cut < 1) & (road > 4)) * (np.hypot(x - 120, z + 40) > 20), 420):   # 1 stumps, close together in the clear-cut
        put(1, qx, qz, rng.uniform(.13, .24), rng.uniform(.28, .5), 1.1)
    for qx, qz in spots(land * (cut > 1.05), 210):
        put(1, qx, qz, rng.uniform(.12, .22), rng.uniform(.3, .75), .8)
    for qx, qz in spots(land * (cut > 1), 230):                                   # 2 fallen trunks, squash is the length
        put(2, qx, qz, rng.uniform(.09, .19), rng.uniform(4, 11), 1.1)
    for qx, qz in spots(land * (.15 + on_ridge) * (1 - canopy), 330):             # 3 junipers
        put(3, qx, qz, rng.uniform(.5, 1.5), 1, .9)
    for qx, qz in spots((cut < 1.02) * (road > 4) * (np.hypot(x - 120, z + 40) > 18), 60):   # 2 slash left by the loggers
        put(2, qx, qz, rng.uniform(.05, .10), rng.uniform(2, 5), .6)
    props = np.array(props)

    # ---- forage: kind (0 lingonberry, 1 moss, 2 chanterelle), x, z, y, worth 0..1, what marks it (0 heath, 1 stump, 2 spruce foot, 3 boulder)
    forage = []

    def spot(kind, qx, qz, worth, mark):
        if max(abs(qx), abs(qz)) > 236 or at(lake, qx, qz)[0] < 1.08 or at(road, qx, qz)[0] < 3:
            return
        for name, (cx, cz, yaw, clear, flat) in SITES.items():
            if name in ("dugout", "mast", "cabin", "depot", "stand") and np.hypot(qx - cx, qz - cz) < max(6.5, flat + 1 if name != "dugout" else 6.5):
                return
        near = np.hypot(trees[:, 0] - qx, trees[:, 1] - qz)
        if (near < trees[:, 8] * 1.3 + .22).any():
            return
        big = props[props[:, 0] == 0]
        if (np.hypot(big[:, 1] - qx, big[:, 2] - qz) < big[:, 5] * 1.02 + .12).any():
            return
        forage.append((kind, qx, qz, float(at(soil, qx, qz)[0]), worth, mark))

    for p in props[props[:, 0] == 1]:
        for _ in range(2):
            a, r = rng.uniform(0, 2 * np.pi), p[5] + rng.uniform(.18, .5)
            spot(0, p[1] + np.cos(a) * r, p[2] + np.sin(a) * r, rng.uniform(.6, 1), 1)
    heath = land * on_ridge * (1 - canopy) + land * (bog < 1.35) * .25 + land * .02
    for qx, qz in spots(heath, 700):
        spot(0, qx, qz, rng.uniform(.4, 1), 0)
    for t in trees[(trees[:, 4] <= 3) & (trees[:, 4] != 2) & (trees[:, 2] > 9)]:
        if rng.random() < .30:
            a, r = rng.uniform(0, 2 * np.pi), t[8] + rng.uniform(.35, 1.1)
            spot(1, t[0] + np.cos(a) * r, t[1] + np.sin(a) * r, rng.uniform(.4, 1), 2)
        if rng.random() < .05:
            a, r = rng.uniform(0, 2 * np.pi), t[8] + rng.uniform(.8, 1.6)
            spot(2, t[0] + np.cos(a) * r, t[1] + np.sin(a) * r, rng.uniform(.5, 1), 2)
    for p in props[(props[:, 0] == 0) & (props[:, 5] > .5)]:
        a, r = rng.uniform(0, 2 * np.pi), p[5] * 1.1 + rng.uniform(.15, .35)
        spot(1, p[1] + np.cos(a) * r, p[2] + np.sin(a) * r, rng.uniform(.5, 1), 3)
    # Home ground: enough within reach of the first night, whatever the dice said.
    tries = 0
    while len([f for f in forage if np.hypot(f[1] - sx, f[2] - sz) < 24]) < 26 and tries < 900:
        tries += 1
        a, r = rng.uniform(0, 2 * np.pi), 4 + 19 * np.sqrt(rng.random())
        spot(0 if rng.random() < .7 else 1, sx + np.cos(a) * r, sz + np.sin(a) * r, rng.uniform(.5, 1), 0)
    forage = np.array(forage)

    # ---- colours for the snow shader: depth, litter, lost sky, crust
    openness = np.clip(nd.gaussian_filter(canopy, 2.2) * .55 + canopy * .4 + np.clip(nd.gaussian_filter(top, 7) - top, 0, 3) * .12, 0, 1)
    color = np.stack([depth / 1.4, litter, openness, crust], -1)

    # ---- the pit. Whole metre vertices: lowered to two metres beside the middle, the land is whole again one metre further out.
    pit = (np.abs(x - dug[0]) <= 2) & (z >= dug[1] - 2) & (z <= dug[1] + 4)
    pit_floor = dug_level - 1.75 - .35
    top[pit] = pit_floor
    color[pit] = (0, .6, .8, 0)

    # ---- beyond the map
    faxis = np.arange(-FAR_HALF, FAR_HALF + 1, FAR_CELL).astype(float)
    fx, fz = np.meshgrid(faxis, faxis)
    far, flake, fbog = raw_soil(fx, fz)
    far += .7
    inside = np.maximum(np.abs(fx), np.abs(fz)) <= HALF
    far[inside] = at(top, fx[inside], fz[inside])
    outer = []
    taken = set()
    tries = 11000
    ox, oz = rng.uniform(-620, 620, tries), rng.uniform(-620, 620, tries)
    r = np.maximum(np.abs(ox), np.abs(oz))
    keep = (r > HALF - 1) & (rng.random(tries) < np.clip(1.25 - (r - 256) / 420, .28, 1))
    froad, _ = along(ROAD, ox, oz)
    keep &= froad > 5
    fat = lambda a, px, pz: nd.map_coordinates(a, [(pz + FAR_HALF) / FAR_CELL, (px + FAR_HALF) / FAR_CELL], order=1, mode="nearest")
    fheight = fat(far, ox, oz) - .7
    for i in np.nonzero(keep)[0]:
        cell = (int(ox[i] // 3.2), int(oz[i] // 3.2))
        if cell in taken:
            continue
        taken.add(cell)
        u = rng.random()
        kind = 1 if u < .38 else (4 if u < .68 else (3 if u < .84 else (0 if u < .94 else 6)))
        tall = rng.uniform(11, 20)
        girth = tall * rng.uniform(.9, 1.2)
        outer.append((ox[i], oz[i], tall, girth, kind, rng.uniform(0, 6.28), rng.uniform(.4, .75), rng.random(), .2, fheight[i]))
    outer = np.array(outer)

    write(out / "height.f32", top, np.float32)
    write(out / "depth.f32", np.where(pit, 0, depth), np.float32)
    write(out / "color.u8", np.clip(color * 255 + .5, 0, 255), np.uint8)
    write(out / "canopy.u8", np.clip(canopy * 255, 0, 255), np.uint8)
    write(out / "far.f32", far, np.float32)
    for name, a in (("trees", trees), ("outer", outer), ("props", props), ("forage", forage)):
        write(out / f"{name}.f32", a, np.float32)
    write(out / "lake.u8", (lake < 1), np.uint8)
    sites = {k: [v[0], dug_level if k == "dugout" else float(at(top, v[0], v[1])[0]), v[1], v[2]] for k, v in SITES.items()}
    (out / "info.json").write_text(json.dumps({"sites": sites, "pit_floor": pit_floor, "ice": ICE}))
    kinds = np.bincount(trees[:, 4].astype(int), minlength=8)
    print("trees", len(trees), kinds, "outer", len(outer), "props", np.bincount(props[:, 0].astype(int)), "forage", np.bincount(forage[:, 0].astype(int)))
    print("height %.1f..%.1f" % (top.min(), top.max()), "depth mean %.2f max %.2f" % (depth[~pit].mean(), depth[~pit].max()), sites)
    from PIL import Image
    gz, gx = np.gradient(top)
    look = np.clip(.62 + gx * .9 + gz * .9, 0, 1) * (1 - .55 * canopy)
    im = np.stack([look, look, np.where(lake < 1, 1, look)], -1)
    for f in forage:
        im[int(f[2]) + HALF, int(f[1]) + HALF] = [(1, 0, 0), (0, 1, 0), (1, 1, 0)][int(f[0])]
    for s in sites.values():
        im[int(s[2]) + HALF - 2:int(s[2]) + HALF + 3, int(s[0]) + HALF - 2:int(s[0]) + HALF + 3] = (1, 0, 1)
    Image.fromarray((im * 255).astype(np.uint8)).resize((1026, 1026), 0).save(out / "look.png")


main(pathlib.Path(sys.argv[1]))
