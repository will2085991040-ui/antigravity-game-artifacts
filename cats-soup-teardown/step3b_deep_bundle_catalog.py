import os
import re
from collections import defaultdict, Counter

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
MODEL_LIST = os.path.join(OUT_DIR, "model_bundles.txt")

paths = []
with open(MODEL_LIST, "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if line:
            sz, p = line.split("\t", 1)
            paths.append((int(sz), p))

def get_by_prefix(prefix):
    return [(sz, p) for sz, p in paths if p.startswith(prefix)]

lines = []
def sec(title):
    lines.append(f"\n{'='*70}\n{title}\n{'='*70}")

# 1. prefabs/places/ (257)
places = get_by_prefix("prefabs/places/")
sec(f"PREFABS/PLACES ({len(places)})")
for sz, p in places:
    lines.append(f"  {p[len('prefabs/places/'):]}  ({sz//1024}KB)")

# 2. prefabs/func/ (92)
funcs = get_by_prefix("prefabs/func/")
sec(f"PREFABS/FUNC ({len(funcs)})")
for sz, p in funcs:
    lines.append(f"  {p[len('prefabs/func/'):]}  ({sz//1024}KB)")

# 3. prefabs/balloon/ (31), medal (6), theme (3), lamp (122 sample + count)
for sub in ["prefabs/balloon/", "prefabs/medal/", "prefabs/theme/"]:
    items = get_by_prefix(sub)
    sec(f"{sub.upper()} ({len(items)})")
    for sz, p in items:
        lines.append(f"  {p[len(sub):]}")

# 4. prefabs/equip/, furniture/, towerprops/ - group by naming prefix!
for sub in ["prefabs/equip/", "prefabs/furniture/", "prefabs/towerprops/", "prefabs/lamp/"]:
    items = get_by_prefix(sub)
    pref_cnt = Counter()
    for _, p in items:
        name = p[len(sub):].replace(".bin", "")
        # extract alpha prefix before digits or _
        m = re.match(r"^([a-zA-Z_]+?)(?:\d|$)", name)
        key = m.group(1).rstrip("_") if m else name
        pref_cnt[key] += 1
    sec(f"{sub.upper()} PREFIX SUMMARY ({len(items)} total)")
    for k, v in pref_cnt.most_common(60):
        lines.append(f"  {k}: {v}")

# 5. ALL 138 SOUND BUNDLES!
sounds = get_by_prefix("sound/")
sec(f"ALL SOUND BUNDLES ({len(sounds)})")
for sz, p in sounds:
    lines.append(f"  {p}  ({sz//1024}KB)")

# 6. ALL texture/cooking/ (50), texture/fish/ (126), texture/flag/ (7), texture/subgame/ (10), texture/traveltex/ (121), texture/tourtask/ (156), texture/chaptercartoon/ (32)
for sub in ["texture/cooking/", "texture/fish/", "texture/flag/", "texture/subgame/", "texture/ui/", "texture/chaptercartoon/", "texture/chapterinfoyear/", "texture/traveltex/", "texture/tourtask/"]:
    items = get_by_prefix(sub)
    sec(f"{sub.upper()} ({len(items)})")
    for sz, p in items:
        lines.append(f"  {p[len(sub):]}")

# 7. UI & CNSUI grouped cleanly (skipping ui/shop/ 837 individual offer banners, summarize shop prefixes instead)
ui_all = get_by_prefix("ui/")
ui_non_shop = [(sz, p) for sz, p in ui_all if not p.startswith("ui/shop/")]
sec(f"UI NON-SHOP BUNDLES ({len(ui_non_shop)})")
for sz, p in ui_non_shop:
    lines.append(f"  {p}")

cnsui = get_by_prefix("cnsui/")
sec(f"CNSUI BUNDLES ({len(cnsui)})")
for sz, p in cnsui:
    lines.append(f"  {p}")

# 8. common/prefabs, common/anim, manager, scenes, shader
for sub in ["common/prefabs/", "common/anim/", "manager/", "scenes/", "shader/"]:
    items = get_by_prefix(sub)
    sec(f"{sub.upper()} ({len(items)})")
    for sz, p in items:
        lines.append(f"  {p} ({sz//1024}KB)")

out_path = os.path.join(OUT_DIR, "deep_bundle_catalog.txt")
with open(out_path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))
print(f"Wrote {len(lines)} lines to {out_path}")
