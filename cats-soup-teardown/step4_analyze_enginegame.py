import os
import json
import re
from collections import defaultdict

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
JSON_PATH = os.path.join(OUT_DIR, "clr_dump", "eg1_EngineGame.json")

with open(JSON_PATH, "r", encoding="utf-8") as f:
    data = json.load(f)

SKIP_NS_PREFIXES = (
    "Cysharp.", "DG.", "Shapes", "EnhancedUI", "ScratchCardAsset",
    "SleekRender", "System.", "Microsoft.", "UnityEngine."
)

game_types = []
for t in data["types"]:
    ns = t["ns"]
    if any(ns == p.rstrip(".") or ns.startswith(p) for p in SKIP_NS_PREFIXES):
        continue
    # Skip obvious Unity/compiler noise in global namespace
    name = t["name"]
    if name.startswith("__") or name.startswith("$") or "DisplayClass" in name or "StateMachine" in name:
        continue
    game_types.append(t)

print(f"Total game-layer types (after filtering 3rd-party libs): {len(game_types)}")

# 1. Dump ALL game enums with full members
enums = [t for t in game_types if t["kind"] == "enum"]
print(f"Total game-layer enums: {len(enums)}")
enum_lines = [f"=== ALL GAME-LAYER ENUMS ({len(enums)}) ==="]
for e in sorted(enums, key=lambda x: (x["ns"], x["name"])):
    full = f"{e['ns']}.{e['name']}" if e["ns"] else e["name"]
    enum_lines.append(f"\nenum {full} ({len(e['fields'])} values):")
    for fld in e["fields"]:
        enum_lines.append(f"  {fld}")

with open(os.path.join(OUT_DIR, "game_enums.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(enum_lines))

# 2. Dump compact index of ALL game classes/structs (ns, name, base, field count, method count)
non_enums = [t for t in game_types if t["kind"] != "enum"]
idx_lines = [f"=== ALL GAME-LAYER CLASSES & STRUCTS ({len(non_enums)}) ==="]
for t in sorted(non_enums, key=lambda x: (x["ns"], x["name"])):
    full = f"{t['ns']}.{t['name']}" if t["ns"] else t["name"]
    idx_lines.append(f"{t['kind']:6s} {full} : {t['base']}  [F:{len(t['fields'])} M:{len(t['methods'])}]")

with open(os.path.join(OUT_DIR, "game_types_index.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(idx_lines))

# 3. Topic-grouped deep dumps (fields + methods)
TOPICS = {
    "01_core_cooking_places": r"(Place|Cook|Recipe|Dish|Soup|Juice|Stir|Food|Sale|Sell|Tray|Counter|Ingredient|Rest|Work|Facility|Build|Station|Make|Product|Energy)",
    "02_cat_unit_skills": r"(Cat|Unit|Skill|SubSkill|Breed|Feed|Heart|Affection|Costume|Equip|Closet|Wardrobe|Friend|Pet|Name|Star|Grade|Kitty|Travel|Trip|Souvenir|Album|Magnet|Butterfly)",
    "03_function_facilities": r"(Fish|Aqua|Crane|Claw|Capsule|Observatory|Reroll|Treasure|Chest|Lamp|Theme|Forest|Expand|Balloon|Frog|Jar|Fairy|Snail|Slug|Gift|Photo|Camera|Mission|Quest|Order|SpecialOrder|Mole|MiniGame|SubGame|Scratch|Dice|Bingo|Wish|Trunk|Stamp|Daily|Attend)",
    "04_rooms_and_tower": r"(Room|Tower|Floor|Furniture|Prop|Preset|ShowRoom|Storage|Deco|Interior|Placement|MoveMode|KeepPlace|Grid|Tile)",
    "05_economy_data_tables": r"(Economy|Money|Gold|Gem|Coin|Currency|Price|Level|Upgrade|Cost|Buff|Offline|Reward|Shop|Pass|Ticket|Ad|Table|Data|Info|Config|Formula|Calc|BigInt|BigNumber|Point|Speed|Bonus|Multiplier|Manager|System|User|Save|Game)",
    "06_ux_camera_audio_weather": r"(Camera|Zoom|Pan|Focus|Touch|Input|Drag|Hold|Press|Audio|Sound|Bgm|Sfx|Voice|Effect|Weather|Rain|Day|Night|Time|Light|Shader|Hud|UI|Popup|RedDot|Alarm|Noti|Guide|Tutorial|Effect|Particle|Anim|Walk|Move|AI|State)",
}

for fname, pat in TOPICS.items():
    rx = re.compile(pat, re.IGNORECASE)
    matched = [t for t in non_enums if rx.search(t["name"]) or rx.search(t["ns"])]
    lines = [f"=== {fname} ({len(matched)} types) ==="]
    for t in sorted(matched, key=lambda x: (x["ns"], x["name"])):
        full = f"{t['ns']}.{t['name']}" if t["ns"] else t["name"]
        # skip massive auto-generated UI view boilerplate only if tiny or keep all concise
        lines.append(f"\n[{t['kind']}] {full} : {t['base']}")
        if t["fields"]:
            lines.append("  Fields: " + ", ".join(t["fields"][:80]) + (f" ...(+{len(t['fields'])-80})" if len(t["fields"])>80 else ""))
        if t["methods"]:
            lines.append("  Methods: " + ", ".join(t["methods"][:80]) + (f" ...(+{len(t['methods'])-80})" if len(t["methods"])>80 else ""))
    outp = os.path.join(OUT_DIR, f"topic_{fname}.txt")
    with open(outp, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"  {fname}: {len(matched)} types -> {outp}")
