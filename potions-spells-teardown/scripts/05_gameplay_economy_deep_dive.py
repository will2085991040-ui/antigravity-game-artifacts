import os, re, json, struct, zipfile, collections

WORK = r"C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown"
BASE = os.path.join(WORK, "unpacked", "base")
OUT = os.path.join(WORK, "analysis")

# --- 1. Extract globalgamemanagers (12.61 MB) for Build Scenes & PlayerSettings ---
def lz4_decompress_block(src, uncompressed_size):
    out = bytearray(); i = 0; n = len(src)
    while i < n:
        token = src[i]; i += 1
        lit_len = token >> 4
        if lit_len == 15:
            while i < n:
                b = src[i]; i += 1; lit_len += b
                if b != 255: break
        out.extend(src[i:i+lit_len]); i += lit_len
        if i >= n: break
        offset = src[i] | (src[i+1] << 8); i += 2
        if offset == 0: break
        match_len = (token & 0x0F) + 4
        if (token & 0x0F) == 15:
            while i < n:
                b = src[i]; i += 1; match_len += b
                if b != 255: break
        pos = len(out) - offset
        for _ in range(match_len):
            out.append(out[pos]); pos += 1
    return bytes(out[:uncompressed_size])

apk_path = os.path.join(WORK, "xapk", "com.rogueharbour.potionsandspells.apk")
print("=== 1. UNITY GLOBALGAMEMANAGERS (SCENES & BUILD METADATA) ===")
with zipfile.ZipFile(apk_path, "r") as zf:
    info = zf.getinfo("assets/bin/Data/data.unity3d")
    with open(apk_path, "rb") as f:
        f.seek(info.header_offset)
        lh = f.read(30)
        fn_len, ex_len = struct.unpack_from("<HH", lh, 26)
        data_start = info.header_offset + 30 + fn_len + ex_len
        f.seek(data_start)
        head = f.read(262144)
        p = 12
        p = head.index(b"\x00", p) + 1
        p = head.index(b"\x00", p) + 1
        total_size, cblk_sz, ublk_sz, flags = struct.unpack_from(">QIII", head, p); p += 20
        p = (p + 15) & ~15
        ublk = lz4_decompress_block(head[p:p+cblk_sz], ublk_sz)
        data_offset = (p + cblk_sz + 15) & ~15
        q = 16
        blk_cnt = struct.unpack_from(">I", ublk, q)[0]; q += 4
        blocks = [struct.unpack_from(">IIH", ublk, q + i*10) for i in range(blk_cnt)]
        q += blk_cnt * 10
        node_cnt = struct.unpack_from(">I", ublk, q)[0]; q += 4
        nodes = {}
        for _ in range(node_cnt):
            noff, nsz, nfl = struct.unpack_from(">QQI", ublk, q); q += 20
            ne = ublk.index(b"\x00", q)
            nodes[ublk[q:ne].decode()] = (noff, nsz)
            q = ne + 1
        # Decompress first 13.5 MB (covers globalgamemanagers = 13,217,828 bytes)
        f.seek(data_start + data_offset)
        stream = bytearray()
        for us, cs, bf in blocks:
            chunk = f.read(cs)
            ct = bf & 0x3F
            stream.extend(lz4_decompress_block(chunk, us) if ct in (2, 3) else chunk)
            if len(stream) >= 13300000:
                break
        goff, gsz = nodes["globalgamemanagers"]
        ggm = bytes(stream[goff:goff+gsz])
        scenes = sorted(set(s.decode("utf-8", "replace") for s in re.findall(rb"Assets/[A-Za-z0-9_/# \-\.]+\.unity", ggm)))
        print(f"  Build Scenes ({len(scenes)}):")
        for sc in scenes:
            print("   ", sc)
        # Find company / product / cloudProjectId / PlayFab / URLs in globalgamemanagers
        ggm_urls = sorted(set(s.decode("ascii", "ignore") for s in re.findall(rb"https?://[A-Za-z0-9_.\-/:?=&+%#]{6,160}", ggm)))
        print(f"  URLs in globalgamemanagers ({len(ggm_urls)}):")
        for u in ggm_urls[:25]:
            print("   ", u)
        # Find Rogue Harbour / Potions / All Aces / PlayFab / Studio strings
        studio_hits = sorted(set(s.decode("ascii", "ignore") for s in re.findall(rb"[A-Za-z0-9_.\-/: ]{4,80}", ggm) if any(k in s.lower() for k in [b"rogue", b"all aces", b"potions", b"armoury", b"playfab", b"helpshift", b"singular", b"applovin", b"firebase"])))
        print(f"  Studio/SDK markers in globalgamemanagers ({len(studio_hits)}):")
        for s in studio_hits[:40]:
            print("   ", s)

# --- 2. Deep Inventory of AssetBundles from unity_bundles.json ---
print("\n=== 2. ASSETBUNDLE CONTENT CATALOG BREAKDOWN ===")
bundles = json.load(open(os.path.join(OUT, "unity_bundles.json"), "r", encoding="utf-8"))
bmap = {b["bundle"]: b for b in bundles}

# Guidance chapters
if "guidance" in bmap:
    print(f"\n--- guidance ({len(bmap['guidance']['assets'])} assets) ---")
    for a in sorted(bmap["guidance"]["assets"]):
        print(" ", a.replace("Assets/#Bundles/guidance/", ""))

# Storyboard sequences
if "storyboard" in bmap:
    sb = sorted(bmap["storyboard"]["assets"])
    seqs = [x.replace("Assets/#Bundles/storyboard/", "") for x in sb if "/Sequences/" in x or x.endswith(".asset")]
    others = [x.replace("Assets/#Bundles/storyboard/", "") for x in sb if x not in [f"Assets/#Bundles/storyboard/{y}" for y in seqs]]
    print(f"\n--- storyboard ({len(sb)} total: {len(seqs)} sequences/assets, {len(others)} sprites/other) ---")
    for s in seqs[:60]:
        print(" ", s)
    if len(seqs) > 60:
        print(f"  ... (+{len(seqs)-60} more sequences)")

# Shop bundle assets
if "shop" in bmap:
    print(f"\n--- shop ({len(bmap['shop']['assets'])} assets) ---")
    for a in sorted(bmap["shop"]["assets"]):
        print(" ", a.replace("Assets/#Bundles/shop/", ""))

# Tarot, Hatchery, Bakery, RerollTickets
for bname in ["tarot", "hatchery", "bakery", "rerolltickets"]:
    if bname in bmap:
        lst = sorted(bmap[bname]["assets"])
        print(f"\n--- {bname} ({len(lst)} assets) ---")
        for a in lst[:35]:
            print(" ", a.replace(f"Assets/#Bundles/{bname}/", ""))
        if len(lst) > 35:
            print(f"  ... (+{len(lst)-35} more)")

# Furniture categories (prefix grouping!)
if "furniture" in bmap:
    flst = bmap["furniture"]["assets"]
    f_sub = collections.Counter()
    f_theme = collections.Counter()
    for a in flst:
        rel = a.replace("Assets/#Bundles/furniture/", "")
        parts = rel.split("/")
        f_sub[parts[0]] += 1
        fn = parts[-1]
        m = re.match(r"^([a-z0-9]+)_", fn.lower())
        if m: f_theme[m.group(1)] += 1
    print(f"\n--- furniture ({len(flst)} assets) ---")
    print("  Subfolders:", dict(f_sub.most_common(20)))
    print("  Top 30 theme prefixes:", dict(f_theme.most_common(30)))

# Main bundle subfolders & costume piece slot codes
if "main" in bmap:
    mlst = bmap["main"]["assets"]
    m_sub = collections.Counter()
    for a in mlst:
        rel = a.replace("Assets/#Bundles/main/", "")
        parts = rel.split("/")
        m_sub["/".join(parts[:2]) if len(parts)>1 else parts[0]] += 1
    print(f"\n--- main ({len(mlst)} assets) ---")
    for k, v in m_sub.most_common(35):
        print(f"  {v:4d}  {k}")

# Events & Seasons summary
print("\n--- EVENTS (11 LTE bundles) ---")
for b in sorted([x for x in bundles if x["bundle"].startswith("events/")], key=lambda x: x["bundle"]):
    rels = [a.replace(f"Assets/#Bundles/{b['bundle']}/", "") for a in sorted(b["assets"])]
    shop_a = [r for r in rels if r.startswith("Shop/")]
    other_a = [r for r in rels if not r.startswith("Shop/")]
    print(f"  {b['bundle']:22s} ({b['size_bytes']/1048576:.2f}MB, {b['asset_count']} assets) Shop={shop_a} Sample={other_a[:6]}")

print("\n--- SEASONS (12 Zodiac bundles) ---")
for b in sorted([x for x in bundles if x["bundle"].startswith("seasons/")], key=lambda x: x["bundle"]):
    rels = [a.replace(f"Assets/#Bundles/{b['bundle']}/", "") for a in sorted(b["assets"])]
    print(f"  {b['bundle']:24s} ({b['size_bytes']/1048576:.2f}MB, {b['asset_count']} assets) -> {rels}")

# --- 3. Deep Subsystem Extraction from studio_classes_outline.txt ---
print("\n=== 3. KEY SUBSYSTEM CLASS DOSSIERS ===")
outline = open(os.path.join(OUT, "studio_classes_outline.txt"), "r", encoding="utf-8").read()

# Parse outline into (asm, ns, cls, body)
records = []
cur_asm = ""; cur_ns = ""; cur_cls = None; cur_lines = []
for line in outline.splitlines():
    if line.startswith("===================="):
        if cur_cls: records.append((cur_asm, cur_ns, cur_cls, "\n".join(cur_lines)))
        cur_asm = line.strip("= ").split(" (")[0]; cur_cls = None; cur_lines = []
    elif line.startswith("--- namespace "):
        if cur_cls: records.append((cur_asm, cur_ns, cur_cls, "\n".join(cur_lines)))
        cur_ns = line[len("--- namespace "):].split(" (")[0]; cur_cls = None; cur_lines = []
    elif line.startswith("  class "):
        if cur_cls: records.append((cur_asm, cur_ns, cur_cls, "\n".join(cur_lines)))
        cur_cls = line[len("  class "):].strip(); cur_lines = []
    elif cur_cls:
        cur_lines.append(line.strip())
if cur_cls: records.append((cur_asm, cur_ns, cur_cls, "\n".join(cur_lines)))

print(f"Parsed {len(records)} studio classes from outline.")

def dump_subsystem(title, pred, limit=45):
    hits = [r for r in records if pred(r)]
    print(f"\n>>> SUBSYSTEM: {title} ({len(hits)} classes) <<<")
    for asm, ns, cls, body in hits[:limit]:
        b_one = " | ".join(body.splitlines())
        print(f"  [{asm.replace('.dll','')}:{ns}] {cls} :: {b_one[:220]}")
    if len(hits) > limit:
        print(f"  ... (+{len(hits)-limit} more classes)")

dump_subsystem("Core Gameplay / Potions / Spells / Brewing / Witches / Cauldron",
    lambda r: r[1] in ("Game.Gameplay", "Game.Gameplay.Witches", "Game.CraftingSkills") or any(k in r[2].lower() for k in ["potion", "spell", "brew", "cauldron", "witch", "alchemy", "order", "customer", "recipe", "ingredient", "station", "coven", "generator", "bakery", "pastry"]), 60)

dump_subsystem("Farming / Garden / Map / Furniture / Sanctuary",
    lambda r: r[1] in ("Game.Farming", "Game.Gameplay.Farming", "Game.Map", "Game.Furniture"), 55)

dump_subsystem("Familiars / Hatchery / Eggs / Tarot / Paperdoll",
    lambda r: r[1] in ("Game.Frontend.Familiars", "Game.Gameplay.Familiars", "Game.FirstEgg", "Game.Tarot", "Game.Frontend.Tarot", "Armoury.Paperdoll") or "hatchery" in r[2].lower() or "familiar" in r[2].lower(), 45)

dump_subsystem("Embedded Mini-Games (WaterSort / MergeDice / Connect / Memory / Spin / etc.)",
    lambda r: any(k in (r[1]+"."+r[2]).lower() for k in ["watersort", "bottle", "mergedice", "dice", "connectcrystal", "connectmerge", "connectminigame", "minigame", "memorygame", "memorycard", "match"]), 55)

dump_subsystem("Economy / Currencies / DynamicNumbers / RFM / Offers / Gachapon / Shop / IAP / Passes",
    lambda r: r[1] in ("Game.Economy", "Game.Shop", "Game.SeasonPass", "Game.PiggyBank", "Game.AbundanceJar", "Game.ChainedOffers", "Game.LoginRewards", "Armoury.Economy.RFM", "Armoury.Gachapon", "Armoury.Gachapon.Rules") or r[0] in ("Game.CaravanShopRotation.dll", "Armoury.Offers.dll", "Armoury.Economy.UnityIAP.dll", "Armoury.Economy.PlayFab.dll"), 65)

dump_subsystem("LiveOps / RogueOps / Campaigns / Crontab / LTE / Seasons / Guidance / Storyboard / Chapters",
    lambda r: r[0] in ("Armoury.RogueOps.dll", "Armoury.CrontabParser.dll", "Armoury.Guidance.dll", "Armoury.Storyboard.dll", "Armoury.Goals.dll") or r[1] in ("Game.Chapter", "Armoury.TimeWindowRules") or any(k in r[2].lower() for k in ["lte", "liveop", "season", "eventmanager", "crontab"]), 55)

dump_subsystem("Backend / Cloud Save / PlayFab / AWS / Security / Anti-Cheat / Sideloading / DebuggerUI",
    lambda r: r[1] in ("Armoury.RogueBackend", "Armoury.Saving", "Armoury.Security", "Armoury.Cloud", "Armoury.Aws", "Armoury.Time", "Armoury.UserPrivilege", "Armoury.Sideloading", "Armoury.DebuggerUI") or r[0] in ("Armoury.RemoteSaveSnapshots.dll", "Armoury.SaveQueue.dll", "Armoury.BackendSupport.dll", "Armoury.BackendSupport.PlayFabSupport.dll", "Armoury.Cloud.GooglePlay.dll", "Armoury.GameClock.dll"), 65)

dump_subsystem("Analytics / Attribution / Ads / GDPR / PlayerSupport",
    lambda r: r[0].startswith("Armoury.RogueHarbourPublisherAnalytics") or r[0] in ("Armoury.Singular.dll", "Armoury.UnityAnalytics.dll", "Armoury.PlayerSupport.dll", "Armoury.Notification.dll") or r[1] in ("Game.Analytics", "Armoury.Analytics", "Armoury.Advertisement", "Armoury.GDPR", "Helpshift"), 50)

# --- 4. Extract Concrete Analytics Events, PlayFab / Backend Endpoints, & Currencies from Literals ---
print("\n=== 4. STRING LITERAL MINING (BACKEND, ANALYTICS, CURRENCIES, CONFIG KEYS) ===")
all_lit = open(os.path.join(OUT, "il2cpp_all_literals.txt"), "r", encoding="utf-8").read().splitlines()

playfab_calls = [s for s in all_lit if any(k in s for k in ["ExecuteCloudScript", "ExecuteFunction", "/Client/", "/CloudScript/", "AzureFunction", "PlayFab", "roguebackend", "rogueops", "s3.amazonaws", "execute-api"]) and len(s) < 140]
print(f"\n--- Backend/PlayFab/AWS literals ({len(set(playfab_calls))}) ---")
for s in sorted(set(playfab_calls))[:70]:
    print(" ", s)

currency_lits = [s for s in all_lit if (s.startswith("currency/") or s.startswith("currency_balance_") or s.startswith("Currencies.") or s.startswith("Bundles.") or s.startswith("HighPriorityBundles.")) and len(s) < 100]
print(f"\n--- Currency & Bundle ID literals ({len(set(currency_lits))}) ---")
for s in sorted(set(currency_lits))[:90]:
    print(" ", s)

popup_lits = [s for s in all_lit if s.startswith("popup_") and len(s) < 90]
print(f"\n--- Popup UI identifiers ({len(set(popup_lits))}) ---")
for s in sorted(set(popup_lits))[:90]:
    print(" ", s)

analytics_lits = [s for s in all_lit if re.match(r"^[a-z]+_[a-z]+(?:_[a-z0-9]+){1,4}$", s) and any(p in s for p in ["purchase", "ad_", "reward", "level_", "chapter_", "quest_", "craft", "brew", "potion", "spell", "tarot", "egg", "hatch", "gacha", "offer", "shop_", "event_", "season_", "vip_", "tutorial", "ftue", "login_", "session_", "minigame", "familiar", "furniture", "caravan", "piggy", "jar", "farm", "bakery"])]
print(f"\n--- Analytics / Game Event Identifiers ({len(set(analytics_lits))}) ---")
for s in sorted(set(analytics_lits))[:110]:
    print(" ", s)
