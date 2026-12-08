import os
import json

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
JSON_PATH = os.path.join(OUT_DIR, "clr_dump", "eg1_EngineGame.json")

with open(JSON_PATH, "r", encoding="utf-8") as f:
    data = json.load(f)

SKIP_NS = ("Cysharp.", "DG.", "Shapes", "EnhancedUI", "ScratchCardAsset", "SleekRender", "System.", "Microsoft.", "UnityEngine.")
gtypes = [t for t in data["types"] if not any(t["ns"] == p.rstrip(".") or t["ns"].startswith(p) for p in SKIP_NS) and t["kind"] != "enum"]

# Rank top 80 largest game classes by fields + methods!
ranked = sorted(gtypes, key=lambda t: -(len(t["fields"]) + len(t["methods"])))
print("=== TOP 80 LARGEST GAME CLASSES ===")
for t in ranked[:80]:
    full = f"{t['ns']}.{t['name']}" if t["ns"] else t["name"]
    print(f"  {full:45s} : {t['base']:28s} [F:{len(t['fields']):3d} M:{len(t['methods']):3d}]")

# Also dump ALL classes matching specific core gameplay keywords NOT yet dumped
KEYWORDS = ["Stage", "User", "Unit", "Food", "Dish", "Sale", "Tray", "Bowl", "Pot", "Energy", "Recipe", "Offline", "Camera", "Touch", "Weather", "Rain", "Night", "Day", "Jini", "Frog", "Snail", "Balloon", "SpecialOrder", "Fishing", "Crane", "Observatory", "Kitty", "Travel", "Tower", "Formula", "Calc", "Balance", "Price", "Cost", "Level", "Upgrade", "Heart", "Skill", "Ability", "SubSkill", "Buff", "Lamp", "Theme", "Friend", "Pet", "MoveMode", "QuickMenu", "CatPlay", "Telescope", "BasketBall", "Elephant", "TradeShop", "SurpriseShop", "Collection", "Achieve", "Mission", "Quest"]
# Dump the top 45 core non-UI-event/non-shop-popup classes in full!
TARGET_NAMES = {
    "Stage", "StageMain", "MainStage", "GameStage", "StageController", "UserData", "User",
    "UI_Stage", "UI_Main", "UI_HUD", "UI_QuickMenu", "UI_MoveMode", "UI_Offline",
    "UI_SpecialOrder", "UI_Fishing", "UI_FishPond", "UI_Aquarium", "UI_Crane", "UI_Observatory",
    "UI_BasketBall", "UI_KittyHome", "UI_TravelAlbum", "UI_TradeShop", "UI_Telescope",
    "UI_Quest", "UI_Collection", "UI_BuffInfo", "UI_Bonus", "UI_Gacha", "UI_FurnitureShop",
    "UI_FittingRoom", "UI_FrogGift", "UI_Theme", "UI_MusicPlayer", "UI_Town",
    "UI_Screenshot", "UI_CatPlay", "UI_DeployCat", "UI_UnitStorage", "UI_KeepBuild",
    "UI_MagnetBoard", "UI_PictureBook", "UI_HeartInfo", "UI_SkillInfo",
    "Engine.UserManager", "Engine.EconomyManager", "Engine.StageManager", "Engine.UnitManager",
    "Engine.QuestManager", "Engine.MissionManager", "Engine.FishingManager", "Engine.CraneManager",
    "Engine.ObservatoryManager", "Engine.TravelManager", "Engine.KittyManager", "Engine.TowerManager",
    "Engine.ShopManager", "Engine.BuffManager", "Engine.OfflineManager", "Engine.CollectionManager",
    "Engine.TradeShopManager", "Engine.TelescopeManager", "Engine.MagnetManager", "Engine.EquipManager",
    "Engine.FurnitureManager", "Engine.ThemeManager", "Engine.GachaManager", "Engine.SpecialOrderManager",
    "Engine.CatTowerManager", "Engine.MiniGameManager", "Engine.SubGameManager",
    "Unit_Kitty", "Stage_Main", "Stage_Tower", "Stage_Common", "CameraControl", "CamControl",
    "Food", "FoodObj", "FoodTray", "SaleFood", "DishObj"
}

# Print all Engine.* classes!
eng_types = [t for t in gtypes if t["ns"] == "Engine"]
print(f"\n=== ALL Engine.* CLASSES ({len(eng_types)}) ===")
for t in sorted(eng_types, key=lambda x: x["name"]):
    if len(t["fields"]) + len(t["methods"]) >= 3:
        print(f"  Engine.{t['name']:40s} [F:{len(t['fields']):3d} M:{len(t['methods']):3d}]")

# Print all <global> classes containing Stage, User, Food, Work, Unit, Cam, Money, Buff, Energy, Offline, Price, Calc, Skill, Ability, Fish, Crane, Obser, Kitty, Travel, Tower, Town, Jini, Frog, Snail, Order
print("\n=== KEY <global> CONTROLLER CLASSES ===")
for t in sorted(gtypes, key=lambda x: x["name"]):
    if t["ns"] != "":
        continue
    n = t["name"]
    if any(n.startswith(p) for p in ("Stage", "User", "Unit", "Work", "Food", "Dish", "Sale", "Money", "Buff", "Cam", "Camera", "Touch", "Weather", "DayNight", "Jini", "Jar", "Frog", "Snail", "Balloon", "Fish", "Aqua", "Crane", "Obser", "Kitty", "Travel", "Tower", "Town", "MiniRoom", "MyRoom", "Equip", "Pet", "Friend", "Lamp", "Theme", "Skill", "Ability", "Offline", "SpecialOrder", "Trade", "Elephant", "Telescope", "Magnet", "BasketBall", "Calc", "Formula", "Util", "Global", "Game")):
        if not n.startswith(("UI_", "Entity_", "WrapContent", "list_", "item_", "RedDot", "Packet", "BT_")):
            print(f"  {n:40s} : {t['base']:25s} [F:{len(t['fields']):3d} M:{len(t['methods']):3d}]")
