import os
import re
from collections import Counter, defaultdict

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
MODEL_LIST = os.path.join(OUT_DIR, "model_bundles.txt")

entries = []
with open(MODEL_LIST, "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        sz, path = line.split("\t", 1)
        entries.append((int(sz), path))

print(f"Total model bundles: {len(entries)}")

# Group by top-level and 2nd-level directory
top_dir = Counter()
top2_dir = Counter()
top3_dir = Counter()
top_size = Counter()

for sz, p in entries:
    parts = p.split("/")
    top_dir[parts[0]] += 1
    top_size[parts[0]] += sz
    if len(parts) >= 2:
        top2_dir["/".join(parts[:2])] += 1
    if len(parts) >= 3:
        top3_dir["/".join(parts[:3])] += 1

lines = []
def log(s=""):
    lines.append(s)

log(f"Total model bundles: {len(entries)} ({sum(sz for sz,_ in entries)/1024/1024:.2f} MB)")
log("\n=== Top-level categories ===")
for k, v in top_dir.most_common():
    log(f"  {k}: {v} bundles ({top_size[k]/1024/1024:.2f} MB)")

log("\n=== Top 2-level categories (all) ===")
for k, v in sorted(top2_dir.items()):
    log(f"  {k}: {v}")

log("\n=== Top 3-level categories (count >= 3 or interesting) ===")
for k, v in sorted(top3_dir.items()):
    log(f"  {k}: {v}")

# Detailed extractions by category
def dump_prefix(title, prefix):
    matched = [p for _, p in entries if p.startswith(prefix)]
    log(f"\n=== {title} ({len(matched)} items) ===")
    for p in matched:
        log(f"  {p}")

dump_prefix("SOUND BUNDLES", "sound/")
dump_prefix("SHADER BUNDLES", "shader/")
dump_prefix("SCENES BUNDLES", "scenes/")
dump_prefix("MANAGER BUNDLES", "manager/")
dump_prefix("COMMON BUNDLES", "common/")
dump_prefix("ATLAS BUNDLES", "atlas/")
dump_prefix("PREFABS (non-item/furn/equip or listing subdirs)", "prefabs/")

# Separate UI & CNSUI
ui_items = [p for _, p in entries if p.startswith("ui/")]
cnsui_items = [p for _, p in entries if p.startswith("cnsui/")]
log(f"\n=== UI BUNDLES ({len(ui_items)}) ===")
for p in ui_items:
    log(f"  {p}")
log(f"\n=== CNSUI BUNDLES ({len(cnsui_items)}) ===")
for p in cnsui_items:
    log(f"  {p}")

# Write taxonomy summary (without flooding prefabs if huge, let's check prefabs subdirs separately)
with open(os.path.join(OUT_DIR, "bundle_taxonomy_full.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(lines))

# Also write a compact summary of prefabs/ grouped by 2nd & 3rd dir
prefabs = [p for _, p in entries if p.startswith("prefabs/")]
pf_groups = defaultdict(list)
for p in prefabs:
    parts = p.split("/")
    key = "/".join(parts[:3]) if len(parts) >= 3 else "/".join(parts[:2])
    pf_groups[key].append(p)

pf_lines = [f"Total prefabs: {len(prefabs)}"]
for k in sorted(pf_groups.keys()):
    items = pf_groups[k]
    pf_lines.append(f"\n--- {k} ({len(items)}) ---")
    for it in items:
        pf_lines.append(f"  {it}")

with open(os.path.join(OUT_DIR, "prefabs_grouped.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(pf_lines))

# Print concise overview to stdout
print("\n=== Top-level ===")
for k, v in top_dir.most_common():
    print(f"  {k}: {v} ({top_size[k]/1024/1024:.2f} MB)")
print("\n=== 2-level ===")
for k, v in sorted(top2_dir.items()):
    print(f"  {k}: {v}")
print(f"\nSaved bundle_taxonomy_full.txt and prefabs_grouped.txt")
