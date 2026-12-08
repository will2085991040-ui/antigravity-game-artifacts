# Cats & Soup (`base.apk.1`) Clean-Room Architecture Teardown & `candy-bunny-tower` v3.0 90% Parity Blueprint

> **Clean-Room Ethics Notice:** This study inspects structural metadata (ECMA-335 CLI types, enums, constants, table schemas, IL call-graphs, and AssetBundle path taxonomy) of the local Android APK strictly for gameplay architecture learning and gap analysis. **Zero** copyrighted code, textures, audio clips, shaders, or localization strings are copied or exported into `candy-bunny-tower`. All v3.0 recommendations are 100% original Candy + Bunny designs in Godot 4.

---

## 1. APK & Engine Binary Architecture Summary

| Layer | Finding from `base.apk.1` |
| :--- | :--- |
| **Build Identity** | *Cats & Soup* CN (TapTap / Seayoo / ComboSDK build), `722 MB` APK, **12,025** ZIP entries (`assets/`: 9,883 files / `689.08 MB`, `lib/`: 22 files / `96.85 MB`) |
| **Runtime Architecture** | Unity IL2CPP (`global-metadata.dat` `12.29 MB`) + **HybridCLR** hot-update CLR assemblies under `assets/android/clr/` + **9,619** `UnityFS` AssetBundles under `assets/android/model/` (`643.56 MB`) |
| **`assets/android/clr/eg1.bin`** | `6,820,352 B` (`6.50 MB`) — `EngineGame.dll` (v1.0.0.0). Header lightly masked with XOR `0xF3` at `0x77..0x86` (PE/COFF header) and `0x217..0x24F` stride-3 (`IMAGE_COR20_HEADER`); `BSJB` CLI metadata at `0x2F9148` (`3.50 MB`) is completely unencrypted. Contains **6,058 TypeDefs** -> **2,366 game-layer types** (`<global>`: 1,854, `Engine`: 356, `CnS`: 160), **288 game enums**, **6,082 field constants**, and **194 ScriptableObject `Entity_*+Param` table schemas**. |
| **`assets/android/clr/tp1.bin`** | `8,375,316 B` (`7.99 MB`) — 4-byte little-endian `uint32` length-prefixed bundle of **5 HybridCLR AOT supplementary metadata DLLs** (exact byte sum `8,375,316 / 8,375,316`): `System.Core` (`462 KB`), `ThirdParty` (`4.28 MB` — BestHTTP/BouncyCastle/LitJson), `UnityEngine.AssetBundleModule` (`21 KB`), `UnityEngine.CoreModule` (`905 KB`), `mscorlib` (`2.70 MB`). |
| **Core 3rd-Party Stack in `EngineGame.dll`** | UniTask (`Cysharp.Threading.Tasks`), DOTween (`DG.Tweening`), NGUI + EnhancedScroller, `Shapes`, `SleekRender` (mobile dual-filter bloom), `ScratchCardAsset` (scratch-off daily reward / theme reveal!), `ScottGarland` (`BigInteger` arbitrary precision economy math), `LocalNavMeshBuilder` (runtime NavMesh for cat/pet pathfinding!). |
| **Core Game Orchestrators** | `DataManager` (900 methods — all economy/formulas/state logic), `UI_Stage : UI_MainRoot` (328 fields, 531 methods — HUD, dish tray, quick-upgrade, red dots), `Spawn : SpawnRoot` (98 fields, 301 methods — world simulation, cat delivery/rest AI, weather/day-night, helpers), `GameData` (346 fields — save model), `BALANCE` (257 properties), `MAX` (exact hard caps), `DEFINE` (47 tuning constants), `Control` (camera pan/pinch/zoom/focus), `SoundManager` (82 methods + 9-bus `SoundEntityManager`). |

---

## 2. Complete Taxonomy of the 9,619 AssetBundles (`assets/android/model/`)

| Top-Level Folder | Bundles | Size | Architectural Contents |
| :--- | ---: | ---: | :--- |
| `prefabs/` | **5,378** | 162.19 MB | `furniture/` (**2,111** Mini Room items), `equip/` (**1,629**: 694 hats, 503 accessories, 290 pets/friends, 73 kitty hats, 66 kitty acc, 3 npc pets), `towerprops/` (**1,127** Cat Tower 3D props across 54 themes), `places/` (**257** facilities + event places + special guests), `lamp/` (**122** night lamps), `func/` (**92**: 22 theme footstep VFX, 21 wind VFX, 7 far-background VFX, 4 helper NPCs, butterfly, cookroom, theme decors), `balloon/` (**31** hot-air balloon skins), `medal/` (**6**), `theme/` (**3** special interactive theme bundles) |
| `texture/` | **1,838** | 51.11 MB | `equiptex/` (762), `furniture/` (382), `tourtask/` (156 story/expedition), `artifact/` (155), `fish/` (**126** fish & bait/equip drops), `traveltex/` (**121** Baby Kitty travel postcards), `cooking/` (**50** special fish+spice cuisines), `chaptercartoon/` (32 comic panels), `towerprops/` (22), `subgame/` (10), `flag/` (7), `ui/` (7), `chapterinfoyear/` (6), misc (2) |
| `ui/` + `cnsui/` | **1,521** | 133.75 MB | `ui/shop/` (837), `ui/event/` (104), `ui/guide/` (89), `ui/seasonevent/` (64), `ui/functionwork/` (**38** core feature windows), `ui/commonpopup/` (36), `ui/tourtask/` (31), `ui/minigameui/` (**30** = 9 adventure mini-games!), `ui/unit/` (**27** cat info/swap/fitting/gift/goldbox), `ui/shareitem/` (19), `ui/stage/` (14), `ui/newseasonevent/` (14), `ui/subgame/` (12 = Butterfly + Mole), `ui/town/` (**12** Cat Tower UI), `ui/fish/` (**11** Fishing Pond upgrade/shop/bait/book), `ui/pop/` (11), `ui/profile/` + `profilezq/` (20), `ui/facility/` (5), `ui/cooking/` (3), `cnsui/` (**22** MyRoom / PresetRoom / ShowRoom / RoomStorage community sharing!) |
| `common/` | **664** | 38.19 MB | `fbx/` (262 base meshes: `cat1`, `kittycat`, `dish`, `mouse`, `bird1`, `butterfly`, `hammock`, `cat_tower`, pots/pans/mixers/pets), `materials/` (214), `texture/` (155), `anim/` (**26** animation bundles incl. `cat1.bin` 1.35 MB, `kittycat.bin`, `cat_tower.bin`, `frog`, `crain`, `cooksoup`, `pod_juice`, `bingo`, `dice`), `prefabs/` (7 core runtime prefabs) |
| `sound/` | **138** | 91.62 MB | `audiomixer.bin` (1), `bgm/` (**73** tracks), `effect/` (**64** ASMR/Foley/Ambient/Cat voice SFX) |
| `atlas/` + `sprite/` | **67** | 153.41 MB | 48 UI/Equip/Furniture/MiniGame/Showroom atlases + 19 sprite sheets (`aqua`, `board`, `decorate`, `furniture`, `lamp`, `machine`, `mail`, `map`, `npc`, `observatory`, `place`, `skillicon`, `summon`, `towerprops`, `tree`, `magnetboard`) |
| `manager/`, `scenes/`, `font/`, `shader/`, `model` | **13** | 13.27 MB | `scenes/main.bin` (Forest) + `scenes/cattower.bin` (Cat Tower); `manager/systemmanager.bin` (6.1 MB) + `resourcemanager` + `assetmanager` + `soundentitymanager` + `adaptermanager`; `shader/shader.bin` (1.58 MB, **32 custom shaders**); 3 fonts |

---

## 3. Deep Architecture Breakdown of Real *Cats & Soup* Gameplay Systems

### 3.1 Core Dual-Currency Cooking & Selling Loop (`Work`, `FoodData`, `UI_Stage`, `Spawn`, `DataManager`)

This is the beating heart of *Cats & Soup* — and **structurally much richer** than a passive auto-ticking idle generator:

1. **Three Master Cooking Stations (`defWorkType.Cook`) + 63 Ingredient Prep Stations (`defWorkType.Material`)**:
   - **Cook (3)**: `Soup` (id 0), `Juice` (id 7), `Fry` (id 17).
   - **Material (63)** from `defWorkIndex`: Carrot, Cabbage, Corn, Acorn, Broccoli, Lemon, Honey, Wheat, Daikon, Pumpkin, Mushroom, Celery, Walnut, Lotus, Grape, Cucumber, SugarCane, Strawberry, Oats, Garlic, Pineapple, Papaya, Sesame, Cheese, Apple, Redbean, Mangosteen, Asparagus, Potato, Avocado, Onion, Peanut, Tomato, Olive, Beet, Orange, SunflowerSeeds, StarFruit, BambooShoots, Basil, WaterMelon, Eggplant, Tabasco, Pomegranate, SweetPotato, GinsengCut, GrindCoffeeBeans, Memile, FigCut, PitchCut, BananaPeel, DragonFruit, WalnutCrack, CucumberPeeling, Chickpeas, Kakao, SlicePear, Vanilla, Violet, Melon, LeekCut, SliceSkyApple, KiwiCut.
   - **1-Ingredient -> 3-Instances (`maxMaterialBuild = 3`)**: Each ingredient can be built up to **3 separate stations** (`WorkData._targetWorkIndex` links Instance 1 -> Soup, Instance 2 -> Juice, Instance 3 -> Fry).
2. **Physical Ingredient Delivery Loop (`Spawn.DeliverCoroutine` + `Unit._carrier`)**:
   - Cats assigned to Ingredient stations chop/slice/grind (`Impact_Slice`, `Impact_Honey`, `Impact_GrindCoffeeBeans`, etc.), then physically **walk across the NavMesh carrying the prepared ingredient (`_carrier`) to their linked Master Pot** (Soup / Juice / Fry) and toss it in (`Impact_Cook` -> `ShowFoodParticle`)!
3. **8-Slot Bottom Dish Sale Counter Tray (`DEFINE.InitFoodSlot = 8`, `UI_Stage.AddFoodIcon` / `OnClickFoodIcon`)**:
   - Whenever a Master Cooking Station completes a dish (`DataManager.AddNewFood`), a **dish icon with its price** slides onto the **8-slot Sale Counter Tray** (`set_food`) at the bottom of the screen (`ShowFoodDeliverParticle`).
   - **Critical / Blessed Dishes**: Every dish rolls `CriticalCookRate` (+ Herb Stand `BlessCookRate` + Monthly Pass `FoodMonthlyPassRate`) -> golden sparkling critical dish worth `CriticalCookFactor` (huge multiplier!).
   - **Tap-to-Sell (100%) vs Overflow Auto-Sell (`SaleFactor`)**:
     - Tapping dishes on the tray sells them manually (`DataManager.SellFood(foodData, manualSell=true)`) for **100% price**, triggering gold flying particles, crisp coin sound, and Special Order / Mission progress!
     - If the 8 slots overflow without tapping, the oldest dish auto-sells at a discount (`InitKind.SaleFactor`, typically **50%**).
     - **Mole Delivery Man (`UI_Stage.moleSell`)**: Automated helper that pops out from underground whenever a dish lands on the tray and **auto-sells every dish at 100% full value**!
4. **Strict Dual-Currency Separation (`GOLD` vs `ENERGY` / Recipe Points)**:
   - **Gold (`defMoneyType.GOLD`)**: Earned ONLY from selling Dishes (+ Jar Fairy, Balloon, Photo Mission, Special Orders, Offline Gold). Spent ONLY to **Build & Upgrade Facilities** (`WorkManager.UpgradeWork`: Cook, Material, AND Rest facilities, up to `MAX.BUILDLV = 24000`).
   - **Energy / Recipe Points (`defMoneyType.ENERGY`)**: Earned ONLY from **Rest Facilities** (+ Rainy Day Frog Prince, Offline Energy, Energy Tickets). Spent ONLY to **Upgrade Dish Recipes** (`UI_Food` -> `FoodManager.SendRecipeUpgrade`, up to `MAX.RECIPELV = 1100`), which directly multiplies the selling price of dishes via `DataManager.GetFoodPriceFactor`!

---

### 3.2 Rest Facilities (`defWorkType.Energy`) — The Missing Coziness & Economy Half

Extracted directly from `defWorkIndex` & `WorkPlaceInfo`, *Cats & Soup* has **59 Rest Facilities** (plus `Kitty_Rest_SpringBall` for Baby Kitty):

> **Full 59 Rest Facilities List (`defWorkType.Energy`):**
> `Tree` (Shade Tree), `Trampolin`, `Flower` (Wildflowers), `Chair` (Comfy Chair), `FireWork`, `Hammock`, `Tent` (Teepee), `Spring` (Hot Spring), `Paint` (Drawing), `Guitar` (Busking), `Horse` (Carousel), `Bar` (Snack Cart), `Swing`, `Picnic`, `CatWheel`, `ToyCar`, `WatchTV`, `Watermill`, `CampFire`, `Telescope` (Stargazing), `HomeGym`, `TeaTime`, `Karaoke`, `Pinata`, `RockingHorse`, `DiscJockey`, `Knitting`, `Timpani`, `Gardening`, `IceCream`, `Catball`, `CatTower` (Mini Scratching Post), `Block`, `BalloonDart`, `Nest`, `Soccer`, `Piano`, `Neolttwigi` (Seesaw), `MarryGoRound`, `JumpingBall`, `IceSledding`, `Slingshot`, `WhackAMole`, `Arcadegame`, `FlowerArrange`, `Bubble`, `Golf`, `Surfing`, `CakeEating`, `Yoga`, `CrossStitch`, `CocoaDrink`, `Pottery`, `Penpal`, `CoffeeTime`, `FishMobile`, `MagicShow`, `CloudSwing`, `WaterSlide`.

**How Rest Facilities Mechanically Work (`DataManager.GetRestWork`, `GetEnergyAmount`, `Spawn.Impact_Rest`):**
- Rest facilities do **NOT** require a dedicated cat (`IsNeedUnit() == false`). Instead, working cats periodically **take breaks**, walk over on the NavMesh to an open Rest Facility (`DataManager.GetRestWork`), play its bespoke cute looping animation (`WorkPlaceInfo`: bouncing on trampoline, swinging, singing karaoke, soaking in hot spring, surfing, baking cake, knitting, pottery, etc.), and emit **floating Lightning/Energy orbs** (`UI_Stage.ShowEnergyIcon`) that fly into the Recipe Points counter (`DataManager.AddEnergyByRest`)!
- **Nighttime Bonus (`NightEnergyFactor`)**: At night (`DataManager.IsNight()`), Rest Facilities produce multiplied Energy — giving the day/night cycle real gameplay meaning!
- **Aquarium & Library Synergies**: `DataManager.GetEnergyAmount` multiplies base Rest Facility grade value by `NightEnergyFactor * AquaEnergyAmountBonusFactor * GetLibraryBonus()`!
- **Upgraded with Gold**: Upgrading Rest Facilities with Gold increases their Energy output on the exact same exponential curve (`GetWorkGradeValue`), creating the iconic **virtuous cycle**:
  `Gold -> Upgrade Rest Facilities -> More Recipe Points -> Upgrade Recipes -> Higher Dish Prices -> More Gold -> Upgrade Cook/Material & Rest Facilities`!

---

### 3.3 Function Facilities, Mini-Games, Companions & Meta-Systems

Verified across `defWorkIndex`, `UI_*`, `DataManager`, `MAX`, and `DEFINE`:

| System | Verified Classes / Constants | Exact Gameplay Mechanics |
| :--- | :--- | :--- |
| **Fishing Pond (`Fishing`)** | `UI_Fishpond`, `UI_Fishing`, `Entity_Fish` (126 fish textures), `Entity_FishPond`, `Entity_FishShop`, `MAX.FISHINVEN = 150` | Recharging fishing baits (`5` base + ad refill up to `MAXEXTRAFISHING = 10`). Cast bobber (`quill`), wait for nibble/bite (`biteCount`, `biteSpeed`, optional vibration), tap Raise to reel in 19+ base species + special fish + Puddings/Macarons/Equips! Includes **Pond Leveling & XP**, Bait Selector, Fish Encyclopedia, Fish Coin Shop, and **Penguin Angler** auto-fisher helper (`Spawn.PenguinFishingStart`). |
| **Aquarium (`Aquarium`)** | `UI_Aquarium`, `CnS.FishAquariumData`, `AquariumCat`, `MAX.MAX_AQUARIUM_FISH = 100`, `MAX.MAX_AQUARIUM_CAT = 3` | Store caught fish in a live swimming tank (up to 100 fish, pinch/pan/focus camera, unlockable Aquarium themes). Deploy up to **3 cats** to sit by the glass and watch fish! **Dual passive buffs**: Fish collection grants BOTH `AquaEnergyAmountBonusFactor` (Recipe Points boost) AND `AquaSellFoodBonusFactor` (Dish Price boost)! |
| **Feeding Cats for Hearts** | `UI_UnitInfo`, `Entity_UnitHeart`, `MAX.HEARTLV = 10`, `DEFINE.Unlock_Pet2_HeartLevel = 5`, `DEFINE.Unlock_Accessory2_HeartLevel = 7` | Feed caught **Fish**, **Puddings** (`MAX.PUDDING = 350`), **Star Macarons** (+1★ skill upgrade!), Cake Pieces, Fruit Tarts, Milkshakes, or **Cooked Fish+Spice Cuisines** (`UI_Cooking`) to raise Hearts 1->10. `Entity_UnitHeart` boosts 7 stats (`materialUp`, `energyUp`, `priceUp`, `criticalUp`, `tokenUp`, `butterflyUp`, `magnetUp`) AND unlocks **2nd Friend/Pet slot at Heart Lv 5** and **2nd Accessory slot at Heart Lv 7**! |
| **Claw Machine (`Crane`)** | `UI_Crane`, `CommonCraneBall`, `MAX.BALLS = 15`, `MAX.CRANE_COUNT = 3`, `MAX.MAXEXTRACAPSULE = 10` | Physics-style arcade claw box holding 15 capsules (`Furniture Coins`, `Gold`, `Energy`, `Gems`). Player holds **Left / Right** to position the claw and taps **Drop** (`CraneMoveDown`) to grab capsules! Seasonal skinned claw machines (Halloween/Xmas). Automated by **Red Panda** helper (`Spawn.RedpandaCraningStart`). |
| **Observatory (`Observatory`)** | `UI_Observatory`, `eObservatoryMenuType` (5 modes), `defShopIndex.SwitchSkill_*` | 5 distinct reroll modes: (0) Reroll Breed + Skill, (1) Reroll Appearance only (keep skill), (2) Reroll Skill only (with **Lock Main Skill** or **Lock Sub-Skill** options!), (3) Specific Fat/Body-type Select Ticket, (4) Limited Event Breed Ticket (plus Baby Kitty Appearance reroll!). Animated spinning planet + shooting star door sequence. |
| **Baby Kitty & Travel (`Kitty_House_Standard` 1-3)** | `UI_KittyHome`, `KittyState`, `KittyBehavior`, `Entity_TravelDestination` (121 travel postcards), `UI_MagnetBoard` (`MAX=150`), `UI_TravelAlbum` | Up to 3 Baby Kitties live in Kitty Homes, play on `Kitty_Rest_SpringBall`, and chase **Butterflies** (`Butterfly`) that spawn in the forest (granting `TRAVEL_POINT` butterflies!). Buy **Snacks / Essentials / Transport Tickets** (`Travel_ItemType`) in Butterfly Shop -> send Baby Kitty traveling (optionally accompanied by a Pet/Friend!) -> returns with **Travel Postcards** (kept/liked/shared in Album), **Souvenir Tokens** (spent in Souvenir Shop), and **Fridge Magnets** placed on a customizable **Magnet Board** (up to 3 cats watching!). |
| **Cat Tower vs Mini Room** | `scenes/cattower.bin`, `Tower_Manager`, `Tower_Stage`, `Tower_Units`, `UI_Tower` (1,127 `towerprops`) vs `UI_UnitInfo`, `CnS.MiniRoomController` (2,111 `furniture`) | **Mini Room** = 1-cat 2D diorama (up to 50 items, **50 Z-depth layers** with Front/Forward/Backward/Back/Undo/Lock, 6 saveable Presets, community **ShowRoom** with room codes & likes!). **Cat Tower** = separate multi-floor isometric 3D/2.5D condo scene with elevator floor picker, expandable floor grid cells, multi-cat cohabitation (`CatTower_CatArrange`), interactive props (`chair`/`desk`), friend visiting, cleaning & petting cats! |
| **Cat's Gift (3-Choice Box) & Gold Box** | `UI_UnitGift`, `UI_UnitGoldBox`, `Entity_CatGift`, `Spawn.CheckCatGiftOrPhoto` | Periodically a cat shows a gift icon -> opens **3 mystery gift boxes**; pick 1 for free (Gold, Energy, Gems, Furniture Coins, Puddings, or rare **Limited Gift Items** like exclusive Friends/Balloon Skins/Tickets!), or watch ad / use ad-skip to open **all 3**! |
| **Interactive World Events & Weather NPCs** | `Npc_Frog`, `Npc_Snail`, `Balloon_Root`, `BalloonContainer`, `Butterfly`, `UI_CatPlay`, `ThemeNpc_HiddenGuest_*` | - **Jar Fairy (`Jar`)**: 1-hour Gold burst (boosted by `Jar` sub-skill + ad bonus).<br>- **Frog Prince (`Npc_Frog`)**: Spawns on **Rainy Days** (`IsRainy()`) -> massive **Recipe Points/Energy** gift!<br>- **Event Snail (`Npc_Snail`)**: Spawns on day/night weather transitions -> grants **Season Event Tokens**!<br>- **Hot Air Balloon (`Balloon_Root`)**: Mouse pilot floats across sky for `12s`; tap repeatedly (`BALLOONTOUCH`) to shake gold rain out (multi-balloon super waves `2Set/3Set/5Set`!); automated by **Pirate Monkey** helper.<br>- **Photo Mission (`CheckCatGiftOrPhoto`)**: Camera icon over cat -> zooms in for quick snap -> Gold reward!<br>- **Cat Play (`UI_CatPlay`)**: Drag favorite cat toy (teaser/ball) left/right to make cat swipe & jump until gauge hits 100 -> Hearts + Gold!<br>- **Special Theme Hidden Guests**: Theme-exclusive quiz/shell-game NPCs (`UI_HiddenGuest_Theme14/15/1007`). |
| **Treasure Chest & Equip System** | `UI_Gacha`, `MAX.EQUIPSLOT = 6`, `MAX.EQUIPLEVEL = 10`, `UI_FittingRoom` | 6 slots per cat: `Hat`, `Cloth`, `Accessory 1`, `Accessory 2` (Heart Lv 7), `Friend 1`, `Friend 2` (Heart Lv 5). **Owned = Always Passive Active!** Duplicate pulls grant Equip EXP up to Lv 10. Dedicated **Fitting Room** with 9 filter tabs, search, try-on rotation, random outfit, and preset recommendations! |
| **Friends / Pets (`EquipTypeKind.friends`)** | `Pet` (air/orbit/tethered line), `Pet_Ground` (NavMesh walker with day/night particles & idle animations), **290 pet prefabs** | Live animated companions following cats across the forest AND inside Mini Rooms AND on Baby Kitty trips! Each cat can bring **2 Friends** once Heart Lv 5 is reached. |
| **Lamps, Forest Themes & Special Guests** | `UI_Theme`, `Entity_Theme` (26 `defThemeType`), `prefabs/lamp/` (**122**), `Entity_Guest` (10), `prefabs/func/ef_footstep_*` (22) | Themes transform ground grass shader, far trees, ambient wind particles (`21` `effectwind*`), **per-theme footstep VFX** (`22` snow/rain/cherry/autumn/beach/etc.), ambient audio (`eEnviSound`), and Night Lamps (every facility has a hanging lantern toggled on at night!). Special flying guests (`Sled`, `Airplane`, `ValentineCarpet`, etc.) grant `GuestDiscount()` on facility upgrades! |
| **Facility Skins, Placement & Move Mode** | `UI_Facility`, `UI_MoveMode`, `MoveModeCMD_*`, `UI_KeepBuild`, `UI_ForestExpansion`, `UI_ChangeForestSize` | Dedicated **Move Mode** zooms out with grid overlay + full **Command-pattern Undo stack** (`MoveWork`, `SwapWork`, `KeepWork`, `KeepAllWork`), lets players **Store** unused facilities (`UI_KeepBuild`) without losing their income/effects, expand forest rings (`UI_ForestExpansion` with Gold bonus!), and customize per-facility **Work Skin**, **Timer Skin**, **Lamp**, **Sign Skin**, and **per-facility SFX mute** (`SetSFXOn`)! |
| **Extra Function Stations & Mini-Games** | `UI_BasketBall`, `UI_Telescope`, `UI_TradeShop` (Elephant Little Trunk Shop), `UI_Cooking` (Fish+Spice Lab), `UI_MusicPlayer` (Jukebox!), `UI_TourTaskMain`, `InGame_MiniGame_01..09`, `InGame_SubGame_01..02` | Basketball hoop arcade (`UI_BasketBall` + Seal helper), Starlight Telescope (`UI_Telescope`), Elephant Little Trunk Shop (`ElephantTrader` opening at Lunch/Dinner `Surprise_Time`), BGM Jukebox (`UI_MusicPlayer` with custom playlists/shuffle/repeat!), 9 rotating Adventure mini-games (Seashore, NightSky, BicycleRoad, GreenHouse, CookingLab, VegetableGarden, HerbRoom, Forest, Fishing) + 2 SubGames (Butterfly Catch, Whack-a-Mole) + Scratch Card (`ScratchCardAsset` in `UI_Quest` & `UI_Theme`)! |

---

### 3.4 Economy & Progression Math (Verified from `DataManager` IL & `MAX` / `BALANCE`)

1. **Hard Caps (`MAX`)**:
   - Max Facility Level: **`24,000`** (`MAX.BUILDLV = 24000`, expanded from classic `22,000`)
   - Max Recipe Level: **`1,100`** (`MAX.RECIPELV = 1100`, expanded from classic `1,000`)
   - Max Heart Level: **`10`** (`MAX.HEARTLV = 10`), Max Primary Skill Stars: **`5`** (`MAX.SKILLLEVEL = 5`), Max Equip Level: **`10`** (`MAX.EQUIPLEVEL = 10`)
2. **Piecewise Log10 Facility Output & Cost Scaling (`DataManager.GetWorkGradeValue` & `GetWorkUpgradeCorrectionCost`)**:
   - Uses a **5-segment piecewise log10 exponent curve** so early levels feel explosive while mid/endgame stays smoothly calibrated to `24,000`:
     - Lv `1–10`: slope `0.12965` (`~1.348× / level`), offset `-2.7269`
     - Lv `11–100`: slope `0.05425` (`~1.133× / level`), offset `-1.9729`
     - Lv `101–1,000`: slope `0.04251` (`~1.103× / level`), offset `-0.7989`
     - Lv `1,001–10,000`: slope `0.04146` (`~1.100× / level`), offset `+0.2461`
     - Lv `10,001–24,000`: slope `0.04139` (`~1.100× / level`), offset `-1.30103`
   - Upgrade cost (`GetWorkUpgradeCost`) derives from `GetWorkGradeValue` with correction factors (`GetWorkUpgradeCorrectionCost`), minus `SwanDiscountFactor` and `GuestDiscount()`.
   - Batch upgrades (`WorkManager.CanUpgradeLevel`) dynamically step through `+1 / +10 / +100 / +1,000 / +10,000` cleanly!
3. **Multiplier Stack (`DataManager.UpdateAbilityAll`, `GetMaterialAmount`, `GetFoodPrice`, `GetEnergyAmount`)**:
   - **Global Ability Aggregation (`dic_ability_final`)** sums owned bonuses from **4 sources**: Equipment (`dic_ability_equip`, passive even if unequipped!), Cat Skills (`dic_ability_skill`), Collections (`dic_ability_collection`, 67 collection sets!), and Tour Souvenirs (`dic_ability_tourTask`).
   - **Dish Price Layers (`GetFoodPrice`)**:
     `Base Ingredient Material Output (Level * Heart materialUp * Matched Star Skill)` × `Recipe Level Factor (Energy-upgraded!)` × `Owned Equip/Collection/Souvenir Abilities` × `Aquarium Food Bonus (AquaSellFoodBonusFactor)` × `Premium Station Buffs (Herb/IceCave/Sauce)` × `Critical/Blessed Cook Multiplier (CriticalCookFactor)`!
   - **Recipe Point / Energy Layers (`GetEnergyAmount`)**:
     `Rest Facility Grade Value (Gold-upgraded!)` × `Nighttime Bonus (NightEnergyFactor)` × `Aquarium Energy Bonus (AquaEnergyAmountBonusFactor)` × `Magic Recipe Library Bonus (GetLibraryBonus)`!
4. **Exact 6 Sub-Skills (`defAbilitySubIndex`)**:
   - `Picture` (Photo Mission Gold %), `Jar` (Jar Fairy Gold %), `Balloon` (Hot Air Balloon Gold %), `SpecialOrder` (Special Order Gold %), `OfflineTime` (Offline Reward Cap Time +%), `Frog` (Frog Prince Energy %). *(All 6 live globally across all cats!)*
5. **Offline Earnings (`GetOfflineGold` & `GetOfflineEnergy`)**:
   - Computes BOTH **Offline Gold** AND **Offline Energy (Recipe Points)** using `AverageIncome * offlineTime * SaleFactor`, capped by `LimitOfflineRewardTime` (extended by `OfflineTime` sub-skills & Turtle Warehouse!), with `OfflineAdsFactor` (`2×`) bonus claim!
6. **Active Temporary Buffs & Tickets**:
   - **2× Cooking Speed** (`DoubleSpeedFactor`, `doubleSpeedEndTime`), **Herb Stand** (critical cook chance boost up to `600s`), **Magic Library** (Energy boost), **Gold Tickets (`1h / 3h / 6h`)**, **Energy Tickets (`1h / 3h / 6h`)**, **Ad-Skip Tickets / Sloth Manager** (`Sloth0..3`, `ConsumeAdsTicket_Sloth`).

---

### 3.5 UX, Micro-Interactions, 138-Sound ASMR Taxonomy & Visual Shaders

1. **Bottom-Left Floating "Recommended Quick-Upgrade" Button + Hold-to-Upgrade (`UI_Stage.set_recommend`, `GameManager.PressLongButton_Coroutine`)**:
   - Arguably the **#1 feel-good UX innovation** in *Cats & Soup*: players NEVER have to hunt through menus to spend Gold! A persistent floating button on the **bottom-left** always surfaces the single cheapest/highest-value upgradeable facility (`CheckRecommendUpgrade`).
   - **Tap** upgrades +1; **Press & Hold** triggers `PressLongButton_Coroutine` (`0.1s` continuous rapid-fire ticks!) with ascending musical chime feedback, sparkle bursts, and `UI_Stage.ShowUpgradeGuide(LongPress)` teaching players to hold it!
   - Similarly, `UI_Food` has a **Recommended Recipe Upgrade** hold-to-upgrade button for spending Energy!
2. **Camera & Touch Polish (`Control`)**:
   - Smooth 2D/isometric pan + pinch-to-zoom (`minCamSize`..`maxCamSize`) + **Focus-to-Cat/Facility** (`LookAtModeOn` / `UIOn_FocusWork`) when tapping an event badge (`GotoFrog`, `GotoButterfly`, `GotoGiftMission`, `GotoScreenshotMission`, `GotoKittyHouse`) + **Hide All UI** toggle (`bt_hideUI`) for pure ASMR zen viewing!
3. **Hierarchical Red-Dot Tree (`defRedId` — 92 nodes!) & Clean HUD Grouping**:
   - Top bar: Profile/Cat Count, Gold, Recipe Points (Energy), Gems, Furniture Coins, Options/Notices.
   - Bottom bar: **Quick-Upgrade button (left)**, **8-Slot Dish Sale Tray (center-bottom)**, **Hammer Build / Recipe Book / Camera / Quick Menu Drawer (`eQuickMenuGroup`: Cat, Forest Mgmt, Mini-Games, Shop, Etc.)** + collapsible left/right side rails (`SideUIControl` slides side badges cleanly offscreen!).
4. **Complete 138-Sound Taxonomy (`sound/`, `SoundEntityManager`, `SoundManager`)**:
   - **9-Channel AudioMixer (`SoundEntityManager`)**: `bgmGroup`, `sfxGroup`, `envGroup`, `uiGroup`, `cookSFXGroup`, `workSFXGroup`, `catSFXGroup`, `instantGameSFXGroup`, `etcSFXGroup` — allowing independent volume/mute of Cat voices, Cooking ASMR, Rest Facility ASMR, Weather Ambience, and BGM, PLUS **per-facility SFX mute toggle** (`UI_Facility.ChangeSound`)!
   - **73 BGM Tracks (`sound/bgm/`)**: Core calm guitar/piano field loops (`field_02..10`, `normal_01..20`), alternate genre rearrangements (`bossanova`, `latin`, `waltz`, `orchestra`), dedicated room BGMs (`bgm_aquarium1`, `observatory`, `little_star`, `the_flight_of_the_moonlit_night`), and seasonal tracks (Spring/Ocean/Halloween/Christmas/Jazz/Undersea/Blossom) — selectable in-game via the **Jukebox (`UI_MusicPlayer`)**!
   - **64 SFX / Foley / ASMR / Ambient Bundles (`sound/effect/`)**:
     - *Cooking ASMR*: `001_water_boiling_loop_4`, `005_working-mixer`, `009_cutting_on_cutting_board_3`, `010_meat_sizzling_on_frying_pan_1`, `020_bogul` (bubbling stew), `023_chop`, `025_pouringrice`, `026_firewood`, `052_walnut`, `054_ice_and_water_poured_into_glass`.
     - *Facility / Rest Foley*: `002/008_chopping_wood`, `003_gathering_plants`, `006_dragging_stone`, `013_bee_buzz`, `014_put_a_bucket_down`, `015_stream`, `016_painting`, `017_guitar`, `021_hammering-rock`, `030_toy_hammer`, `031_dj`, `032_timpany`, `035_scratchpaper`, `036_ballhit`, `038_bath`, `040_balloon_popping`, `043_soccer_ball_kick`, `046_sled`, `047_arcade_game`, `048_bubble_pop`, `049_golf`, `rockingchair`, `011_whistlefirework`, `440163_prop-plane`.
     - *Cat Voices*: `007_cat-purr`, `042_purring`, `010_eating_8`, `027_cat_meow_4`, `028_catsong`, `033_chu` (+ `sfx_meow` & `sfx_meow_cook` pools).
     - *5 Weather/Biome Ambient Beds (`eEnviSound` / `envisound1..5`)*: `ForestNight` (crickets), `SeaWave`, `HalloweenNight`, `LightRain` (gentle rain patter), `HalloweenLightning`.
     - *Tactile UI SFX (`SoundManager`)*: `OpenUI`, `GetMoney`, `Purchase`, `ShootingStar`, `Build`, `Eat`, `Upgrade`, `DoorOpen`/`DoorClose`, `MagicalWhoosh`, `Roulette`/`RouletteEnd`, `BellSound`.
5. **Visual Atmosphere & 32 Custom Shaders (`shader/shader.bin`)**:
   - Hand-illustrated storybook aesthetic achieved via `Custom/OutlineUnit` + `Custom/OutlineUnit_GlowRimLight` (screen-ratio-scaled ink outlines `_OutlineWidth` + soft rim glow on special cats!), `Custom/OutlineGround`, `Custom/MapGrass_frag` (procedural breezy meadow grass), `Custom/SeaWave`, `Custom/SpritesDefaultModded` (ambient day/night/rain tinting), `Custom/UnlitAmbient`, and `Sleek Render` dual-filter bloom for warm night lanterns (`HandLightOn`) & fireflies (`pt_fireFly`)!

---

## 4. Deep Gap Analysis: Real *Cats & Soup* vs. Current `candy-bunny-tower`

### 4.1 What `candy-bunny-tower` ALREADY Built Well (Strong Foundation!)
Our current Godot 4 project (`15 data/*.json`, `31 scripts/**/*.gd`) already has an impressive foundation we should **preserve & elevate**, NOT rewrite:
- **3 Master Candy Lines + 42 Ingredient Stations + 129 Candies** (`stations.json`, `candies_mapping.json`) with 3-tier station visual evolution (`station_node.gd`).
- **16 Bunny Breeds, 1–5★ Primary Skills, 10 Heart Levels + Heart×Star Matrix, Secondary Skills, Naming & Reassignment** (`bunnies.json`, `economy_manager.gd`, `bunny_panel.gd`).
- **7-Multiplier BigNumber Economy** (`big_number.gd` up to `gz`, `max_station_level = 22000`, `max_recipe_level = 1000`, offline earnings with anti-clock-rollback).
- **Mini Room Diorama** (`bunny_room_view.gd`, 38 furniture items across 5 themes, 6h rotating Furniture Shop, Try-On Cart!), **Wardrobe** (`costumes.json`, 24 pieces / 6 sets, owned-passive multipliers + shard leveling), **Collectibles & 22 Tarot Cards**, **Photo Studio & 100-Photo Album** (`photo_studio.gd`), **Quests / Chapters (CH01–CH10) / Special Orders / Daily Goals / Achievements**, **4-Season Pass + Caravan Shop + Abundance Jar**, **6 Arcade Mini-Games** (`arcade_hub.gd`: Whack, Slice, WaterSort, Memory, Plinko, Bakery), **6-Plot Farm + Tailoring/Woodworking + 6 Travel Destinations**, and **procedural ASMR + Day/Night/Weather AudioManager** (`audio_manager.gd`).

### 4.2 Critical Gameplay Gaps Holding Us Back from True 90% *Cats & Soup* Fidelity

| # | Core *Cats & Soup* Pillar | Current `candy-bunny-tower` Status | Severity | Why It Matters for True *Cats & Soup* Feel |
| :-: | :--- | :--- | :-: | :--- |
| **G1** | **Dual-Currency Loop (Rest Facilities -> Recipe Points/Energy -> Recipe Upgrades)** | **BROKEN / MISSING.** `upgrade_recipe()` spends **Gold** (`game_manager.gd:507`). Zero Rest Facilities exist. `sweetness` is a passive `+1 per 4 candies` trickle giving `+0.2%/pt` instead of an active spendable Recipe Point currency produced by Rest Facilities! | **P0 — CRITICAL** | In *Cats & Soup*, the entire mid/late-game rhythm is the **two-track ping-pong** between Gold (facilities) and Recipe Points (recipes) — AND Rest Facilities are 50% of the visual charm! |
| **G2** | **8-Slot Bottom Dish Sale Counter Tray (Tap-to-Sell 100% + Overflow Auto-Sell 50% + Mole/Helper Auto-Sell + Critical Dishes)** | **MISSING.** `_tick_station_production()` silently adds Gold immediately (`game_manager.gd:138`). No dish queue, no tap-to-sell satisfaction, no critical/blessed golden dishes, no auto-sell helper progression! | **P0 — CRITICAL** | Tapping a row of freshly cooked glowing soups/candies on the bottom counter (hearing crisp pop-pop-pop coins & seeing critical 5× golden dishes!) is the #1 tactile moment-to-moment active loop of *Cats & Soup*! |
| **G3** | **Floating Bottom-Left Quick-Upgrade Button + Press-and-Hold Continuous Acceleration** | **MISSING.** Players must open `build_panel.gd` modal or click individual stations to upgrade; zero press-and-hold rapid leveling (`PressLongButton_Coroutine`). | **P0 — CRITICAL** | Holding the glowing bottom-left button while levels zip up `Lv.45 -> 46 -> 47...` with rising chimes and sparkles is the signature addictive loop of *Cats & Soup*. |
| **G4** | **Living Bunny AI (Walking Between Stations, Carrying Ingredients to Master Pots, Visiting Rest Spots)** | **MISSING.** Bunnies are bolted statically at `BUNNY_OFFSET_X = -44.0` (`tower_floor_view.gd:218`). They never walk, never deliver ingredients, and never rest/play! | **P0 — CRITICAL** | Watching bunnies waddle carrying strawberries to the Sugar Pot, then hop over to bounce on a Marshmallow Trampoline or nap in a Cotton-Candy Hammock makes the tower feel **alive** instead of a static spreadsheet! |
| **G5** | **Fishing Pond + Aquarium (+ Dual Food/Energy Buffs) + Feeding Caught Fish/Snacks for Hearts** | **MISSING.** No Fishing Pond, no Aquarium tank, no Fish collection. Hearts only level via generic currency button clicks (`feed_bunny_candy/macaron`) rather than catching & tossing cute treats/fish to bunnies with eating animations! | **P1 — HIGH** | Fishing -> tossing fish to favorite bunny (heart explosion!) OR placing rare fish in Aquarium (permanent Food + Energy multiplier + 3 bunnies watching!) is the #1 daily cozy ritual! |
| **G6** | **Claw Machine (`Crane`) for Furniture Coins & Capsules** | **MISSING.** `arcade_hub.gd` has 6 generic games, but NO iconic **Claw Machine** that directly feeds the Mini Room Furniture economy (`decor_points` / capsules) with Left/Right/Drop tactile physics! | **P1 — HIGH** | Claw Machine is *Cats & Soup*'s signature loop connecting mini-game play directly to decorating Mini Rooms! |
| **G7** | **Cat's Gift (3-Choice Mystery Box) + Rainy-Day Frog Prince + Event Snail + Multi-Tap Balloon + Interactive Bunny Play** | **PARTIAL (40%).** `events.json` has 4 flat single-tap events (`sugar_jar_fairy`, `star_sprite`, `little_magpie`, `cloud_balloon_bunny`). Missing: **3-choice mystery Gift Box**, weather-gated **Rainy Day Recipe-Point Frog/Sprite**, **Event Snail**, **multi-tap shaking Balloon rain**, and **drag-toy Bunny Play (`UI_CatPlay`)**! | **P1 — HIGH** | Turns random popups into delightful mini-moments tied to weather (Rain = Energy Frog!) and affection (3-box gift reveals + interactive toy play). |
| **G8** | **Friends / Pets Companion System (Equip Slots 5 & 6, Unlocked at Heart Lv 5!)** | **MISSING.** Costumes only have 4 slots (`hat/outfit/hand/face`); ZERO animated mini-pets following bunnies on tower floors, in Mini Rooms, and on Travel postcards! | **P1 — HIGH** | Mini-pets (Sugar Hedgehog, Matcha Duckling, Mochi Bee, Star Jellyfish) waddling/floating beside bunnies AND unlocking a 2nd pet slot at Heart Lv 5 massively boosts Heart-feeding motivation! |
| **G9** | **Observatory Depth (5 Reroll Modes + Skill Lock) & 6 Authentic Sub-Skills** | **PARTIAL (50%).** Currently only basic talent/breed reroll in `arcade_hub.gd` Tab 6 (`divination`). Missing: dedicated Observatory experience, **Lock Primary/Sub Skill**, **Limited Breed Tickets**, and `Frog/Balloon` sub-skills (only 5 sub-skills currently, missing Balloon & Rain-Sprite Energy %). | **P1 — HIGH** | Gives players meaningful agency over their favorite bunnies without risking losing a 5★ skill or rare breed. |
| **G10** | **Facility Customization, Move/Swap/Store Mode, 2× Speed Buff, Night Lamps & Hide-UI Zen Mode** | **PARTIAL (30%).** Can swap stations in code (`swap_stations`), but no visual **Move/Store Mode** with Undo, no **2× Cooking Speed** button, no **Night Energy Bonus**, no selectable **Night Lamps / Tower Themes**, no **Hide-UI ASMR Zen Mode**, and no **Jukebox BGM Selector**! | **P2 — POLISH** | Completes the "cozy digital toy / pocket diorama" feel that keeps *Cats & Soup* players coming back for months. |
| **G11** | **Baby Kitty Travel Loop (Butterfly Catching -> Pack Snacks/Essentials -> Postcard + Souvenir Shop + Magnet Board)** | **PARTIAL (45%).** Travel exists (`farm_travel_panel.gd`), but lacks the charming **Baby Bunny** mascot, live forest/tower **Butterflies** that fund trips, **Travel Essentials / Pet companion slots**, **Souvenir Shop**, and **Magnet Board** showcase! | **P2 — POLISH** | Connects live world taps (catching butterflies) directly to sending Baby Bunny on adorable illustrated trips. |
| **G12** | **Piecewise Economy Calibration + 9-Bus ASMR Soundscape** | **PARTIAL (65%).** `economy_manager.gd` uses a single flat growth exponent (`1.134`) rather than *Cats & Soup*'s piecewise early-fast/late-steady curve (`1.35× -> 1.13× -> 1.10×`) and lacks **Offline Sweetness/Recipe Points** + **per-station/per-channel ASMR sliders** (Cooking vs Rest vs Bunny Voices vs Weather vs BGM). | **P2 — POLISH** | Prevents early-game drag & mid-game walls, and elevates audio to genuine *Cats & Soup* ASMR tier. |

---

## 5. Prioritized v3.0 "90% *Cats & Soup* Parity" Blueprint for `candy-bunny-tower`

All systems below are **100% original Candy + Bunny designs**, preserving our beloved vertical 9:16 **Candy Bunny Tower** identity while delivering authentic *Cats & Soup* gameplay depth!

### P0 — The Core *Cats & Soup* Heartbeat (Must-Have First Milestone)

1. **P0.1: Rest Facilities & True Dual-Currency Loop (`Gold` <-> `Sweetness / Recipe Points`)**
   - Add a dedicated **Rest Facility** category (`rest_stations` in `data/stations.json`, starting with **12 iconic Candy-Bunny Rest Facilities**, expandable to 24+):
     1. *Cotton-Candy Shade Tree* (棉花糖树荫)
     2. *Marshmallow Trampoline* (棉花糖蹦床)
     3. *Sugar-Blossom Garden* (糖花小圃)
     4. *Waffle Hammock* (华夫吊床)
     5. *Caramel Hot Spring* (焦糖温泉池)
     6. *Macaron Swing* (马卡龙秋千)
     7. *Pudding Picnic Blanket* (布丁野餐垫)
     8. *Cinnamon Piano Stage* (肉桂小钢琴)
     9. *Lollipop Carousel* (棒棒糖旋转木马)
     10. *Starlight Campfire* (星光烤棉花糖营火)
     11. *Bubble-Tea Fountain* (珍珠泡泡机)
     12. *Cloud Observatory Hammock* (云朵观星毯)
   - **Mechanics**: Rest Facilities require NO dedicated bunny; idle/break bunnies walk over, play a bespoke cute animation, and emit **floating Pink Sweetness Hearts/Orbs** (`sweetness` = Recipe Points!) that fly to the top HUD.
   - **Night Bonus**: During Night (`TimeWeatherManager.is_night()`), Rest Facilities generate **1.5×–2.0× Sweetness** (`NightEnergyFactor`)!
   - **Strict Currency Split**:
     - `upgrade_station()` (Master, Ingredient, AND Rest Facilities) spends **Gold**.
     - `upgrade_recipe()` in `game_manager.gd` & `economy_manager.gd` is switched from Gold to **Sweetness (`BigNumber` Recipe Points!)** with `GetRecipeNeedEnergy`-style scaling, directly multiplying candy selling prices!
     - `calculate_offline_earnings()` awards BOTH **Offline Gold** AND **Offline Sweetness**!

2. **P0.2: 8-Slot Candy Sales Counter Tray (`CandySaleTray`) + Critical Candies + Delivery Mole-Bunny Helper**
   - Add a sleek, cozy **8-slot Candy Counter Tray** right above the bottom dock (matching `InitFoodSlot = 8`).
   - Master stations (Hard Candy Pot / Gummy Mold / Chocolate Hearth) slide finished candies onto the tray with price tag & sparkle glow.
   - **Critical / Golden Candies**: Base `5%` chance (boostable via **Sugar Herb Stand** buff + Heart Level) for a shimmering **Golden Candy** worth **5× price**!
   - **Tap-to-Sell (100%) vs Overflow Auto-Sell (50%)**: Tapping any candy (or swiping across the tray!) sells it at **100%**, popping coins up to the Gold pill with crisp pop-chime SFX. If slot 9 arrives while full, slot 1 auto-sells at **50% (`SaleFactor`)**.
   - **Unlockable Helper — "Choco Mole Courier" (可可鼹鼠快递员)**: Unlocks via Milestone/Chapter or Star Candy — automatically pops up and sells every tray candy at **100% full price** with adorable digging animation!

3. **P0.3: Bottom-Left Floating Quick-Upgrade Button + Press-and-Hold Continuous Acceleration**
   - Add a persistent, juicy **Recommended Upgrade Pill** (`QuickUpgradeBtn`) pinned to the **bottom-left** above the dock (and a matching **Quick Recipe Upgrade** button inside the Recipe tab).
   - Auto-selects the lowest-cost affordable facility (`Master / Ingredient / Rest`), showing its icon, `Lv.X -> Lv.X+1`, and Gold cost (lights up warm gold when affordable!).
   - **Hold-to-Upgrade**: Holding for `>0.25s` begins rapid-fire upgrading (`0.14s -> 0.08s -> 0.05s` acceleration!), dynamically jumping `+1 -> +10 -> +100` when rich, with ascending pentatonic chime SFX and sparkle pops directly on the upgraded station!

4. **P0.4: Living Bunny AI — Ingredient Delivery & Rest-Facility Visits**
   - Upgrade `bunny_actor.gd` + `tower_floor_view.gd` from static offsets to a lightweight **4-state cozy AI**:
     - `WORKING` (at assigned station, rhythmic crafting bounce + tool motion)
     - `DELIVERING` (ingredient bunny picks up a tiny glowing fruit/cocoa basket, hops horizontally across the floor deck — or via the spiral staircase between floors — to the floor's/tower's linked Master Station, tosses it in with sparkle burst, and hops back!)
     - `WALKING_TO_REST` -> `RESTING` (every 20–35s, a bunny hops over to an open Rest Facility, triggers its cute rest animation + emits Sweetness orbs, then happily trots back!)
     - `INTERACTING` (tapped / photo pose / gift offer!)

---

### P1 — Iconic *Cats & Soup* Daily Rituals & Retention Hooks (Second Milestone)

5. **P1.1: Candy Koi Pond (Fishing) + Sweet Crystal Aquarium + Direct Treat-Feeding for Hearts**
   - **Candy Koi Pond (甜糖锦鲤池)** (`UI_Fishpond` equivalent): Relaxing timing mini-game (cast candy-bobber -> ripple + bobber dips 1–3× -> tap Reel!). Catch **24+ original Candy Fish** (Gummy Minnow, Lemon Carp, Strawberry Koi, Matcha Angelfish, Starlight Jellyfish, Golden Caramel Whale) + rare Puddings & Star Macarons! Includes Pond Level XP + **Auto-Fisher Penguin Buddy**.
   - **Sweet Crystal Aquarium (水晶糖果水族馆)** (`UI_Aquarium` equivalent): Place caught fish (up to 60–100) into a lush live swimming tank, deploy up to **3 favorite bunnies** to sit and watch fish swim by! Collecting unique species grants **permanent Dual Buffs** (`+Candy Sell Price %` AND `+Rest Sweetness %`)!
   - **Tactile Feeding**: Open any Bunny -> toss caught Candy Fish / Puddings / Macarons directly into the bunny's paws with nom-nom ASMR crunch + flying hearts -> **10 Heart Levels** that boost station output, critical chance, AND unlock **2nd Pet Slot (Heart Lv 5)** + **2nd Accessory Slot (Heart Lv 7)**!

6. **P1.2: Candy Claw Machine (糖果抓娃娃机)**
   - Replace/upgrade one arcade tab into a dedicated, tactile **Candy Claw Machine** (`UI_Crane` equivalent) right in the tower courtyard/arcade!
   - Displays **15 colorful capsules** (Furniture Coins / Decor Points, Gold, Sweetness, Star Candies, Mini-Room Rare Drops). Player holds **Left / Right** to aim and taps **Drop Claw** to physically lower, grab, and lift capsules! Includes daily recharging attempts (`5/day` + ad/ticket refills) and unlockable **Red-Panda Claw Helper**.

7. **P1.3: Bunny's 3-Choice Mystery Gift Box + Weather-Tied Rain Sprite + Event Snail + Multi-Tap Balloon + Interactive Toy Play**
   - **Bunny's Gift (`UI_UnitGift`)**: Periodically a bunny holds up a ribbon box -> opens **3 mystery gift boxes**; tap 1 for free (or double/ad to open all 3!), with a pool of Gold, Sweetness, Decor Points, Puddings, and **exclusive limited Friends/Balloon skins**!
   - **Rainy-Day Frog/Dew Sprite (`Npc_Frog`)**: Spawns specifically when `weather == "rainy"` -> grants a huge **Sweetness / Recipe Points** burst (scaled by `frog_bonus` sub-skill)!
   - **Season Event Snail (`Npc_Snail`)**: Crawls across the garden meadow on day/night changes -> tap for **Seasonal Festival Tokens**!
   - **Multi-Tap Cloud Balloon**: Floats across the sky for `12s`; rapid-tap (`10–15` taps) to shake out a shower of coins + **Super 3-Balloon Waves** + unlockable **Pirate Squirrel Auto-Popper**!
   - **Bunny Play (`UI_CatPlay`)**: Periodic heart icon -> drag a feather wand / yarn ball across the screen while the bunny swipes & jumps to fill a `0..100` happiness gauge -> Hearts + Gold!

8. **P1.4: Friends / Mini-Pet Companions (`24+` Collectible Pets, 2 Slots per Bunny)**
   - Add a `friends` / `pets` equipment category (e.g., *Sugar Hedgehog*, *Mochi Duckling*, *Caramel Puppy*, *Sakura Fawn*, *Soda Jellyfish*, *Starlight Moth*, *Matcha Frog*, *Croissant Bear*) with **Ground hopping** and **Air floating** motion behaviors.
   - Equipped Pets visibly follow their bunny on tower floors, inside their Mini Room, AND in Photo Studio / Travel Postcards! Heart Lv 5 unlocks the **2nd Pet Slot**!

9. **P1.5: Dedicated Starlight Observatory (5 Reroll Modes + Skill Lock) & 6 Sub-Skills**
   - Elevate `arcade_hub` Divination into a proper **Starlight Observatory** with *Cats & Soup*'s 5 modes:
     1. Reroll Breed + Skill
     2. Reroll Breed Only (keep 5★ skill!)
     3. Reroll Skill Only (with optional **Lock Primary** or **Lock Sub-Skill**)
     4. Choose Specific Breed Ticket
     5. Limited Seasonal Breed Ticket
   - Expand `secondary_skill_pool` to all **6 iconic global sub-skills**: `jar_bonus`, `order_bonus`, `offline_bonus`, `photo_bonus`, `balloon_bonus`, `rain_sprite_energy_bonus`!

---

### P2 — Cozy Polish, Deep Customization & Sensory Mastery (Third Milestone)

10. **P2.1: Move / Rearrange / Store Mode + Night Lamps + Tower Themes + 2× Cooking Fever**
    - **Move Mode (`UI_MoveMode`)**: Dedicated floor rearrange mode with one-tap **Swap**, **Store Station** (keep passive output while tidying floors!), and **Undo**!
    - **2× Candy Fever Button (`DoubleSpeed`)**: Prominent top/side timer button granting `2×` crafting speed for 5–20 minutes (recharges/refills via ticket/ad).
    - **Night Lamps & Courtyard Themes**: Collectible hanging **Night Lamps** (12+ designs) that illuminate automatically at dusk with warm additive glow, plus selectable **Garden/Sky Themes** with theme-specific footstep sparkles!
    - **Hide-UI Zen Mode (`bt_hideUI`)**: Single corner eye icon slides all HUD offscreen so players can peacefully watch bunnies cook, hop, and rest while listening to ASMR!

11. **P2.2: Baby Bunny Home, Forest Butterflies, Souvenir Shop & Fridge Magnet Board**
    - Adopt an adorable **Baby Bunny (小兔宝宝)** living in the Ground Garden courtyard; periodically tap glowing **Sugar Butterflies** fluttering across the tower to collect `travel_butterflies`, pack snacks/pet companions, send Baby Bunny on trips for illustrated **Travel Postcards**, **Souvenir Tokens**, and collectible **Candy Fridge Magnets** arrangeable on a showcase board!

12. **P2.3: Mini Room Depth Layering + Presets + Multi-Bunny Lounge ("Bunny Tower Lounge")**
    - Upgrade `bunny_room_view.gd` from fixed 5 slots to **free drag placement + Z-layer Front/Back + Lock + Undo + 6 Room Presets**!
    - Add a **Top-Floor Cozy Party Lounge** (our version of *Cat Tower*) where up to **5–8 bunnies** hang out together on shared sofas, tables, and toys!

13. **P2.4: Piecewise Economy Curve & 5-Channel ASMR Audio + Jukebox**
    - Upgrade `economy_manager.gd` to a **smooth 5-tier piecewise log10 curve** (`1.34×` Lv 1–10 -> `1.13×` Lv 11–100 -> `1.10×` Lv 101–24,000) so first-5-minute pacing feels immediately rewarding while late-game stays balanced through Lv `24,000`.
    - Expose **5 independent ASMR audio sliders** (`BGM`, `Cooking ASMR`, `Rest Facility Foley`, `Bunny Voices`, `Weather/Rain Ambience`) + an in-game **Candy Jukebox** (`UI_MusicPlayer`) to browse/playlist unlocked BGM tracks!

---

## 6. Quick Reference: Teardown Workspace Artifacts

All raw extraction outputs and inspection scripts are stored cleanly in `C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown\`:
- `model_bundles.txt` & `deep_bundle_catalog.txt` — Full 9,619 AssetBundle index & categorized catalog (all 138 sound bundles, 257 places, 92 func prefabs, UI/CnSUI windows).
- `clr_dump/eg1_EngineGame.json` — Complete ECMA-335 dump of `EngineGame.dll` (2,977 non-compiler types).
- `game_enums.txt` & `exact_constants.txt` — All 288 game enums & exact integer values (`defWorkIndex`, `defWorkType`, `InitKind`, `defMoneyType`, `defRedId`, etc.).
- `entity_table_schemas.txt` — All 194 `Entity_*+Param` ScriptableObject database column schemas.
- `motherlode_01..05_*.txt` — Full class schemas of `BALANCE`, `GameData`, `DataManager`, `Spawn`, `SpawnRoot`, `UI_Stage`, `UI_MainRoot`, `UI_QuickMenu`, `UI_MoveMode`, `UI_Fishpond`, `UI_Aquarium`, `UI_Crane`, `UI_Observatory`, `UI_KittyHome`, `UI_CatPlay`, `UI_FittingRoom`, `Tower_Manager`, `UnitFactory`, `Pet`, `Pet_Ground`.
- `formula_and_loop_analysis.txt` — Verified IL constants & call-graphs for `GetWorkGradeValue`, `GetWorkUpgradeCost`, `GetFoodPrice`, `GetEnergyAmount`, `AddNewFood`, `SellFood`, `GetOfflineGold/Energy`, `PressLongButton_Coroutine`, `JudgeWeather`, `CheckCatGiftOrPhoto`.
- `cbt_audit.txt` — Complete structural audit of `candy-bunny-tower`'s 15 data JSONs & 31 GDScript files.
