import os, re, json, struct, collections

WORK = r"C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown"
BASE = os.path.join(WORK, "unpacked", "base")
OUT = os.path.join(WORK, "analysis")

outline = open(os.path.join(OUT, "studio_classes_outline.txt"), "r", encoding="utf-8").read()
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

def show_group(title, pred, limit=80):
    hits = [r for r in records if pred(r)]
    print(f"\n=== {title} ({len(hits)}) ===")
    for asm, ns, cls, body in hits[:limit]:
        b = " | ".join(body.splitlines())
        print(f"  [{asm.replace('.dll','')}:{ns}] {cls} :: {b[:260]}")

show_group("ALL MINIGAME CLASSES", lambda r: any(k in (r[1]+"."+r[2]).lower() for k in ["minigame", "plinko", "watersort", "bottle", "dice", "connect", "memory", "scrub", "bakerymini", "wheel", "spin"]), 80)
show_group("WITCHES / CRAFTING SKILLS / TAROT / FIRST EGG / FAMILIARS", lambda r: r[1] in ("Game.Gameplay.Witches", "Game.CraftingSkills", "Game.Tarot", "Game.Frontend.Tarot", "Game.FirstEgg", "Game.Gameplay.Familiars", "Game.Frontend.Familiars"), 80)
show_group("CARAVAN SHOP ROTATION & RFM & GACHAPON & OFFERS CORE", lambda r: r[0] in ("Game.CaravanShopRotation.dll", "Armoury.Gachapon.dll", "Armoury.RogueOps.dll", "Armoury.CrontabParser.dll") or r[1] in ("Armoury.Economy.RFM", "Armoury.Security", "Armoury.Offers") and not r[2].endswith("View"), 90)
show_group("CLOUD / PLAYFAB / AWS / SIDELOADING / GAMECLOCK / PRIVILEGE / DEBUGGERUI", lambda r: r[0] in ("Armoury.Cloud.dll", "Armoury.Cloud.GooglePlay.dll", "Armoury.Aws.dll", "Armoury.BackendSupport.dll", "Armoury.BackendSupport.PlayFabSupport.dll", "Armoury.Economy.PlayFab.dll", "Armoury.RemoteSaveSnapshots.dll", "Armoury.SaveQueue.dll", "Armoury.GameClock.dll", "Armoury.Sideloading.dll", "Armoury.UserPrivilege.dll", "Armoury.DebuggerUI.dll", "Armoury.Paperdoll.dll"), 110)
show_group("DYNAMIC NUMBERS CATALOG (sample 50)", lambda r: r[1] in ("Game.DynamicNumbers", "Armoury.DynamicNumbers"), 50)
show_group("GAME.MAP & SANCTUARY ROOMS & BUILDINGS", lambda r: r[1] == "Game.Map" or (r[1] == "Game" and any(k in r[2].lower() for k in ["building", "witchroom", "sanctuary", "plot", "cauldron", "recipe", "potion", "spell", "coven", "offline"])), 70)

# Decompress assets/shop and inspect ALL non-TypeTree strings (actual product/SKU IDs!)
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

def dump_bundle_data_strings(rel_path):
    buf = open(os.path.join(BASE, rel_path), "rb").read()
    p = 12
    p = buf.index(b"\x00", p) + 1
    p = buf.index(b"\x00", p) + 1
    _, cblk_sz, ublk_sz, flags = struct.unpack_from(">QIII", buf, p); p += 20
    p = (p + 15) & ~15
    ublk = lz4_decompress_block(buf[p:p+cblk_sz], ublk_sz)
    data_off = (p + cblk_sz + 15) & ~15
    q = 16
    blk_cnt = struct.unpack_from(">I", ublk, q)[0]; q += 4
    blocks = [struct.unpack_from(">IIH", ublk, q + i*10) for i in range(blk_cnt)]
    q += blk_cnt * 10
    node_cnt = struct.unpack_from(">I", ublk, q)[0]; q += 4
    noff, nsz, _ = struct.unpack_from(">QQI", ublk, q)
    stream = bytearray(); cur = data_off
    for us, cs, bf in blocks:
        ct = bf & 0x3F
        chunk = buf[cur:cur+cs]; cur += cs
        stream.extend(lz4_decompress_block(chunk, us) if ct in (2, 3) else chunk)
    blob = bytes(stream[noff:noff+nsz])
    # Skip serialized header/typetree: Unity SerializedFile header has m_DataOffset at bytes 12..16 (big endian) or v22+ at 36..44
    # Just grab all length-prefixed Unity strings in the second half (object data region)
    # In Unity SerializedFile v22: metadataSize(4), fileSize(4), version(4), dataOffset(4), ... if version >= 22, large header at offset 20: metadataSize(4), fileSize(8), dataOffset(8)
    ver = struct.unpack_from(">I", blob, 8)[0]
    if ver >= 22:
        data_offset = struct.unpack_from(">Q", blob, 32)[0]
    else:
        data_offset = struct.unpack_from(">I", blob, 12)[0]
    obj_data = blob[data_offset:]
    strs = re.findall(rb"[A-Za-z0-9_./:\-+ ]{4,120}", obj_data)
    clean = []
    seen = set()
    for s in strs:
        st = s.decode("ascii", "ignore").strip()
        if len(st) >= 4 and st not in seen and re.search(r"[A-Za-z]{3,}", st) and not re.match(r"^[0-9a-f]{24,}$", st):
            seen.add(st); clean.append(st)
    return ver, len(obj_data), clean

print("\n=== ACTUAL SERIALIZED DATA INSIDE assets/shop ===")
ver, sz, strs = dump_bundle_data_strings("assets/shop")
print(f"SerializedFile v{ver}, objectData={sz:,} bytes, {len(strs)} unique strings:")
for s in strs[:150]:
    print(" ", s)

print("\n=== ACTUAL SERIALIZED DATA INSIDE assets/seasons/sea_scorpio ===")
ver, sz, strs = dump_bundle_data_strings("assets/seasons/sea_scorpio")
print(f"SerializedFile v{ver}, objectData={sz:,} bytes, {len(strs)} unique strings:")
for s in strs[:80]:
    print(" ", s)

print("\n=== ACTUAL SERIALIZED DATA INSIDE assets/guidance (first 80 strings) ===")
ver, sz, strs = dump_bundle_data_strings("assets/guidance")
print(f"SerializedFile v{ver}, objectData={sz:,} bytes, {len(strs)} unique strings:")
for s in strs[:80]:
    print(" ", s)

print("\n=== ACTUAL SERIALIZED DATA INSIDE assets/storyboard (first 80 strings) ===")
ver, sz, strs = dump_bundle_data_strings("assets/storyboard")
print(f"SerializedFile v{ver}, objectData={sz:,} bytes, {len(strs)} unique strings:")
for s in strs[:80]:
    print(" ", s)

# Check PlayFab / RogueBackend / Amplitude / Singular / AppLovin / Helpshift / Analytics constants in global-metadata.dat
print("\n=== KEY CONFIG & ANALYTICS CONSTANTS FROM GAMEANALYTICSOBSERVERMANAGER ===")
for asm, ns, cls, body in records:
    if cls in ("GameAnalyticsObserverManager", "GameEconomyAnalyticsObserver", "GameGeneralAnalyticsObserver", "GameShopSystem", "AppLovinMaxApi", "RewardedAdGateService", "SideloadingService", "RogueBackendData"):
        print(f"\n[{asm}:{ns}] {cls}")
        print(" ", body)
