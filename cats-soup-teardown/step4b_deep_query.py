import os
import json
import re

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
JSON_PATH = os.path.join(OUT_DIR, "clr_dump", "eg1_EngineGame.json")

with open(JSON_PATH, "r", encoding="utf-8") as f:
    data = json.load(f)

types = data["types"]
by_name = {}
for t in types:
    full = f"{t['ns']}.{t['name']}" if t["ns"] else t["name"]
    by_name.setdefault(full, []).append(t)

def dump_types(out_file, pred, title):
    matched = [t for t in types if pred(t)]
    lines = [f"=== {title} ({len(matched)} types) ==="]
    for t in sorted(matched, key=lambda x: (x["ns"], x["name"])):
        full = f"{t['ns']}.{t['name']}" if t["ns"] else t["name"]
        lines.append(f"\n[{t['kind']}] {full} : {t['base']}")
        if t["fields"]:
            lines.append("  Fields (" + str(len(t["fields"])) + "): " + ", ".join(t["fields"]))
        if t["methods"]:
            lines.append("  Methods (" + str(len(t["methods"])) + "): " + ", ".join(t["methods"]))
    p = os.path.join(OUT_DIR, out_file)
    with open(p, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"Wrote {len(matched)} types ({len(lines)} lines) -> {out_file}")

# 1. All def* classes (full untruncated!)
dump_types("deep_defs.txt", lambda t: t["name"].startswith("def") or t["name"] == "WorkPlaceInfo", "ALL def* CONSTANTS + WorkPlaceInfo")

# 2. All Entity_* and Param classes (data table schemas!)
# Note: Nested Param classes in dnfile have name 'Param' and ns ''! Let's check how nested classes appear.
dump_types("deep_entities.txt", lambda t: t["name"].startswith("Entity_"), "ALL Entity_* TABLES")

# 3. Core Stage / Game / Unit / User / Economy / Formula / BigInt / System / Audio / Camera classes
CORE_NAMES = {
    "Stage", "Unit", "UnitData", "UserData", "GameManager", "SystemManager", "AssetManager",
    "ResourceManager", "SoundEntityManager", "AudioManager", "CameraController", "CameraMove",
    "FoodData", "RecipeData", "Work", "WorkData", "WorkWorker", "WorksWorker",
    "Unit_Kitty", "KittyData", "KittyCat", "Balloon", "Frog", "Jar", "Jini", "Snail", "Butterfly",
    "CatTower", "CatTowerManager", "MyRoom", "MiniRoom", "Fishing", "Aquarium", "Crane",
    "Observatory", "SpecialOrder", "Quest", "Mission", "Buff", "Offline", "Money", "BigInteger",
    "Currency", "Upgrade", "Calculate", "Formula", "Util", "GameUtil", "Balance", "HUD", "MainUI",
    "UI_Stage", "UI_Main", "UI_HUD", "UI_Upgrade", "UI_Units", "UI_UnitInfo", "UI_UnitGift",
    "UI_UnitGoldBox", "UI_Fishing", "UI_FishPond", "UI_Aquarium", "UI_Crane", "UI_Observatory",
    "UI_SpecialOrder", "UI_Quest", "UI_Collection", "UI_Offline", "UI_BuffInfo", "UI_FrogGift",
    "UI_KittyHome", "UI_TravelAlbum", "UI_TradeShop", "UI_Town", "UI_Theme", "UI_MusicPlayer",
    "UI_BasketBall", "UI_Telescope", "UI_MagnetBoard", "UI_QuickMenu", "UI_MoveMode",
    "UI_KeepBuild", "UI_Screenshot", "UI_PictureBook", "UI_Gacha", "UI_FurnitureShop",
    "UI_FittingRoom", "UI_Bonus", "UI_Master", "UI_Detail", "UI_HeartInfo", "UI_SkillInfo",
    "UI_UnitBuff", "UI_CatSwap", "UI_CatPlay", "UI_DeployCat", "UI_EnterCatTower"
}

def is_core(t):
    if t["ns"].startswith(("Cysharp", "DG.", "Shapes", "EnhancedUI", "ScratchCard", "SleekRender", "System.", "UnityEngine.")):
        return False
    n = t["name"]
    if n in CORE_NAMES:
        return True
    if t["ns"] == "Engine" and (n.endswith("Manager") or n.endswith("Data") or "Stage" in n or "Unit" in n or "Work" in n or "Food" in n or "Money" in n or "Buff" in n):
        return True
    if any(k in n for k in ("Stage", "Camera", "Sound", "Audio", "Weather", "DayNight", "Theme", "Rain", "Jini", "Jar", "Frog", "Balloon", "Snail", "CatGift", "GoldBox", "Offline", "Formula", "Calc", "BigInt", "Money", "Energy", "RedDot", "PressLong", "Hold", "SpecialOrder", "Fishing", "Aquarium", "Crane", "Observatory", "Kitty", "Travel", "CatTower", "Town", "MiniRoom", "MyRoom", "Telescope", "BasketBall", "Magnet", "Butterfly", "Mole", "SubGame", "MiniGame", "TradeShop", "Elephant")):
        if not n.startswith("Entity_") and not "Scroll" in n and not "Slot" in n and not "Item" in n:
            return True
    return False

dump_types("deep_core_systems.txt", is_core, "CORE GAMEPLAY & MANAGER SYSTEMS")
