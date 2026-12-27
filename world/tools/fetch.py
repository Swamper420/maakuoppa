"""Download the CC0 Poly Haven sources of the bakes in this folder.   python3 -I world/tools/fetch.py CACHE_DIR
Sources are cached and never committed."""
import concurrent.futures as cf, json, pathlib, sys, urllib.request

UA = {"User-Agent": "asset-fetch/1.0"}
API = "https://api.polyhaven.com/files/"
MAPS = {"fir_tree_01": ["twig_diff", "twig_alpha", "twig_nor_gl", "bark_diff", "bark_nor_gl"], "pine_tree_01": ["twig_diff", "twig_alpha", "twig_nor_gl", "bark_diff", "bark_nor_gl"]}
MODELS = ["boulder_01", "tree_stump_01", "tree_stump_02", "dead_tree_trunk_02", "shrub_03", "rock_moss_set_01"]
MATERIALS = ["pine_bark", "bark_willow", "tree_bark_03", "wood_trunk_wall", "rough_wood", "rusty_metal_02", "metal_plate", "wood_planks_grey", "brown_planks_03",
             "rusty_metal_grid", "concrete_panels", "concrete_slab_wall", "green_metal_rust", "rock_boulder_dry", "lichen_rock", "forest_floor", "weathered_planks", "snow_02", "blue_metal_plate", "box_profile_metal_sheet", "dark_wood"]


def read(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=100).read()


def save(job):
    url, path = job
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(read(url))
    return path.stat().st_size


def main(cache):
    jobs = []
    for name, parts in MAPS.items():
        files = json.loads(read(API + name))
        for part in parts:
            kind = files[part]["2k"]
            jobs.append(((kind.get("png") or kind["jpg"])["url"], cache / name / f"{part}{'.png' if 'png' in kind else '.jpg'}"))
    for name in MODELS:
        g = json.loads(read(API + name))["gltf"]["1k"]["gltf"]
        jobs.append((g["url"], cache / name / "model.gltf"))
        jobs += [(v["url"], cache / name / k) for k, v in g["include"].items()]
    for name in MATERIALS:
        files = json.loads(read(API + name))
        for part in ("Diffuse", "nor_gl", "Rough"):
            if part in files:
                jobs.append((files[part]["1k"]["jpg"]["url"], cache / "material" / name / f"{part}.jpg"))
    with cf.ThreadPoolExecutor(8) as pool:
        print(len(jobs), "files,", sum(pool.map(save, jobs)) >> 20, "MB")


main(pathlib.Path(sys.argv[1]))
