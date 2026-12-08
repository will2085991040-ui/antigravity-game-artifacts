import os, struct, json, re, collections

WORK = r"C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown"
META = os.path.join(WORK, "unpacked", "base", "assets", "bin", "Data", "Managed", "Metadata", "global-metadata.dat")
OUT = os.path.join(WORK, "analysis")
os.makedirs(OUT, exist_ok=True)

data = open(META, "rb").read()
magic, ver = struct.unpack_from("<II", data, 0)
assert magic == 0xFAB11BAF and ver == 39, f"Unexpected metadata {hex(magic)} v{ver}"

def hdr(off):
    return struct.unpack_from("<3I", data, off)

sl_off, sl_sz, sl_cnt = hdr(8)
sld_off, sld_sz, sld_cnt = hdr(20)
str_off, str_sz, str_cnt = hdr(32)
ev_off, ev_sz, ev_cnt = hdr(44)
pr_off, pr_sz, pr_cnt = hdr(56)
me_off, me_sz, me_cnt = hdr(68)
fi_off, fi_sz, fi_cnt = hdr(140)
td_off, td_sz, td_cnt = hdr(236)
im_off, im_sz, im_cnt = hdr(248)

str_cache = {}
def get_str(idx):
    if idx in str_cache:
        return str_cache[idx]
    if idx < 0 or idx >= str_sz:
        return ""
    end = data.find(b"\x00", str_off + idx, str_off + str_sz)
    if end == -1:
        end = str_off + str_sz
    s = data[str_off + idx : end].decode("utf-8", errors="replace")
    str_cache[idx] = s
    return s

# Parse images (36 bytes each)
images = []
total_td_check = 0
for i in range(im_cnt):
    u = struct.unpack_from("<9I", data, im_off + i * 36)
    name = get_str(u[0])
    type_start = u[2] & 0xFFFF
    type_count = (u[2] >> 16) & 0xFFFF
    total_td_check += type_count
    images.append({
        "index": i,
        "name": name,
        "typeStart": type_start,
        "typeCount": type_count,
    })

# Verify typeStart continuity (note if total types > 65535 wouldn't happen since td_cnt=19918)
print(f"IL2CPP Metadata v{ver}: {im_cnt} images, {td_cnt} types (sum={total_td_check}), {me_cnt} methods, {fi_cnt} fields, {pr_cnt} properties, {ev_cnt} events, {sld_cnt} string literals")

# Helper to read type definition (76 bytes)
def read_td(idx):
    base = td_off + idx * 76
    # <13I (52 bytes) + 8H (16 bytes) + 2I (8 bytes)? Let's verify exact counts at 52..68
    u = struct.unpack_from("<13I", data, base)
    # bytes 52..68 = 8 uint16s: method_count, property_count, field_count, event_count, nested_count, vtable_count, interfaces_count, interface_offsets_count
    h = struct.unpack_from("<8H", data, base + 52)
    bitfield, token = struct.unpack_from("<II", data, base + 68)
    return {
        "idx": idx,
        "name": get_str(u[0]),
        "namespace": get_str(u[1]),
        "flags": u[4],
        "fieldStart": u[5] if u[5] != 0xFFFFFFFF else -1,
        "methodStart": u[6] if u[6] != 0xFFFFFFFF else -1,
        "eventStart": u[7] if u[7] != 0xFFFFFFFF else -1,
        "propertyStart": u[8] if u[8] != 0xFFFFFFFF else -1,
        "methodCount": h[0],
        "propertyCount": h[1],
        "fieldCount": h[2],
        "eventCount": h[3],
        "nestedCount": h[4],
        "vtableCount": h[5],
        "ifaceCount": h[6],
        "ifaceOffCount": h[7],
        "bitfield": bitfield,
        "token": token,
    }

def get_method_names(start, cnt):
    if start < 0 or cnt == 0: return []
    res = []
    for k in range(cnt):
        if start + k >= me_cnt: break
        name_idx = struct.unpack_from("<I", data, me_off + (start + k) * 30)[0]
        res.append(get_str(name_idx))
    return res

def get_field_names(start, cnt):
    if start < 0 or cnt == 0: return []
    res = []
    for k in range(cnt):
        if start + k >= fi_cnt: break
        name_idx = struct.unpack_from("<I", data, fi_off + (start + k) * 10)[0]
        res.append(get_str(name_idx))
    return res

def get_prop_names(start, cnt):
    if start < 0 or cnt == 0: return []
    res = []
    for k in range(cnt):
        if start + k >= pr_cnt: break
        name_idx = struct.unpack_from("<I", data, pr_off + (start + k) * 20)[0]
        res.append(get_str(name_idx))
    return res

# Sanity check first 10 real types in Assembly-CSharp.dll
print("\n=== SANITY CHECK Assembly-CSharp.dll FIRST 12 NON-COMPILER TYPES ===")
ac = images[0]
shown = 0
for ti in range(ac["typeStart"], ac["typeStart"] + ac["typeCount"]):
    td = read_td(ti)
    if td["name"].startswith("<") or td["namespace"].startswith("Microsoft.CodeAnalysis") or td["namespace"].startswith("System.Runtime"):
        continue
    ms = get_method_names(td["methodStart"], td["methodCount"])
    fs = get_field_names(td["fieldStart"], td["fieldCount"])
    ps = get_prop_names(td["propertyStart"], td["propertyCount"])
    print(f"  [{ti}] {td['namespace']}.{td['name']} (F={len(fs)}, P={len(ps)}, M={len(ms)})")
    if fs: print(f"       fields:  {fs[:8]}")
    if ps: print(f"       props:   {ps[:8]}")
    if ms: print(f"       methods: {ms[:8]}")
    shown += 1
    if shown >= 12: break

# Classify all 167 images
studio_imgs = []
third_party_imgs = []
engine_imgs = []

for img in images:
    n = img["name"]
    # Count methods & fields
    mc = 0; fc = 0; real_types = 0
    for ti in range(img["typeStart"], img["typeStart"] + img["typeCount"]):
        td = read_td(ti)
        mc += td["methodCount"]; fc += td["fieldCount"]
        if not td["name"].startswith("<"):
            real_types += 1
    img["realTypes"] = real_types
    img["methods"] = mc
    img["fields"] = fc
    if n in ("Assembly-CSharp.dll",) or n.startswith("Armoury.") or n.startswith("Game."):
        studio_imgs.append(img)
    elif n.startswith(("Unity", "System", "mscorlib", "Mono.", "netstandard", "__Generated")):
        engine_imgs.append(img)
    else:
        third_party_imgs.append(img)

print(f"\n=== STUDIO / GAME ASSEMBLIES ({len(studio_imgs)}) ===")
for img in sorted(studio_imgs, key=lambda x: -x["realTypes"]):
    print(f"  {img['name']:52s} types={img['realTypes']:4d} (raw={img['typeCount']:4d}) methods={img['methods']:5d} fields={img['fields']:5d}")

print(f"\n=== THIRD-PARTY / PLUGIN ASSEMBLIES ({len(third_party_imgs)}) ===")
for img in sorted(third_party_imgs, key=lambda x: -x["realTypes"]):
    print(f"  {img['name']:52s} types={img['realTypes']:4d} (raw={img['typeCount']:4d}) methods={img['methods']:5d} fields={img['fields']:5d}")

# Full namespace & class dump for ALL studio assemblies + MCPForUnity
studio_dump = {}
ns_counts = collections.Counter()

target_imgs = studio_imgs + [im for im in third_party_imgs if "MCPForUnity" in im["name"] or "PlayFab" in im["name"] or "Amplitude" in im["name"] or "Singular" in im["name"]]

for img in target_imgs:
    classes = []
    for ti in range(img["typeStart"], img["typeStart"] + img["typeCount"]):
        td = read_td(ti)
        if td["name"].startswith("<") or td["name"].startswith("__"):
            continue
        if td["namespace"] in ("Microsoft.CodeAnalysis", "System.Runtime.CompilerServices"):
            continue
        ns = td["namespace"] or "(global)"
        if img in studio_imgs:
            ns_counts[f"{img['name']} :: {ns}"] += 1
        classes.append({
            "ns": ns,
            "name": td["name"],
            "fields": get_field_names(td["fieldStart"], td["fieldCount"]),
            "props": get_prop_names(td["propertyStart"], td["propertyCount"]),
            "methods": get_method_names(td["methodStart"], td["methodCount"]),
        })
    studio_dump[img["name"]] = classes

print(f"\n=== STUDIO NAMESPACE BREAKDOWN ({len(ns_counts)} namespaces) ===")
for k, v in ns_counts.most_common(120):
    print(f"  {v:4d}  {k}")

# Dump full readable outline of Assembly-CSharp.dll & Armoury.* & Game.* & MCPForUnity.Runtime.dll
with open(os.path.join(OUT, "studio_classes_outline.txt"), "w", encoding="utf-8") as f:
    for asm_name, classes in studio_dump.items():
        if asm_name == "PlayFab.dll":
            continue # PlayFab is huge standard SDK; summarize separately
        f.write(f"\n==================== {asm_name} ({len(classes)} classes) ====================\n")
        by_ns = collections.defaultdict(list)
        for c in classes:
            by_ns[c["ns"]].append(c)
        for ns in sorted(by_ns):
            f.write(f"\n--- namespace {ns} ({len(by_ns[ns])}) ---\n")
            for c in sorted(by_ns[ns], key=lambda x: x["name"]):
                # Filter compiler backing fields & getters/setters for compactness
                clean_f = [x for x in c["fields"] if not x.startswith("<")]
                clean_m = [x for x in c["methods"] if not x.startswith(("get_", "set_", "add_", "remove_", "<", ".ctor", ".cctor"))]
                f.write(f"  class {c['name']}\n")
                if clean_f:
                    f.write(f"    F({len(clean_f)}): {', '.join(clean_f[:25])}{' ...' if len(clean_f)>25 else ''}\n")
                if c["props"]:
                    f.write(f"    P({len(c['props'])}): {', '.join(c['props'][:20])}{' ...' if len(c['props'])>20 else ''}\n")
                if clean_m:
                    f.write(f"    M({len(clean_m)}): {', '.join(clean_m[:25])}{' ...' if len(clean_m)>25 else ''}\n")

# --- Parse ALL 24,645 String Literals ---
sl_offs = struct.unpack_from(f"<{sl_cnt}I", data, sl_off)
literals = []
for i in range(sld_cnt):
    s0 = sl_offs[i]
    s1 = sl_offs[i + 1] if i + 1 < sl_cnt else sld_sz
    if s1 >= s0 and s1 <= sld_sz:
        raw = data[sld_off + s0 : sld_off + s1]
        try:
            s = raw.decode("utf-8")
            if s and all((ord(c) >= 32 or c in "\r\n\t") for c in s):
                literals.append(s)
        except Exception:
            pass

print(f"\n=== STRING LITERALS EXTRACTED: {len(literals)} readable strings (out of {sld_cnt}) ===")

# Categorize interesting string literals (URLs, endpoints, PlayFab, AWS, Analytics, Currencies, Debug, IAP, etc.)
urls = []
endpoints = []
playfab_funcs = []
analytics_ev = []
bundle_refs = []
iap_skus = []
cheat_debug = []
mcp_strings = []

for s in literals:
    sl = s.lower()
    if re.search(r"https?://", s):
        # mask query tokens if any
        urls.append(s)
    if any(k in sl for k in ["amazonaws.com", "playfabapi.com", "rogueharbour", "allaces", "helpshift", "amplitude", "singular", "applovin", "firebase", "cloudfront", "execute-api"]):
        endpoints.append(s)
    if any(k in sl for k in ["com.rogueharbour.", "iap_", "sku_", "pack_", "bundle_", "diamond", "vip_", "season_pass", "battlepass"]):
        if len(s) < 120:
            iap_skus.append(s)
    if any(k in sl for k in ["cheat", "debug_", "dev_mode", "godmode", "mcp", "localhost", "127.0.0.1"]):
        if len(s) < 150:
            cheat_debug.append(s)
    if s.startswith(("Assets/#", "events/lte_", "seasons/sea_", "lte_", "sea_")):
        bundle_refs.append(s)

def uniq(lst):
    seen = set(); out = []
    for x in lst:
        if x not in seen:
            seen.add(x); out.append(x)
    return out

print(f"\n--- URLs ({len(uniq(urls))}) ---")
for u in sorted(uniq(urls))[:80]:
    # Redact potential keys in URLs
    u_safe = re.sub(r"([?&](?:key|token|secret|auth|apikey|api_key)=)[^&\s]+", r"\1***REDACTED***", u, flags=re.I)
    print(f"  {u_safe[:180]}")

print(f"\n--- SERVICE / BACKEND ENDPOINT STRINGS ({len(uniq(endpoints))}) ---")
for e in sorted(uniq(endpoints))[:80]:
    if len(e) < 200:
        print(f"  {e}")

print(f"\n--- IAP / SKU / MONETIZATION STRINGS ({len(uniq(iap_skus))}) ---")
for x in sorted(uniq(iap_skus))[:80]:
    print(f"  {x}")

print(f"\n--- DEBUG / CHEAT / MCP STRINGS ({len(uniq(cheat_debug))}) ---")
for x in sorted(uniq(cheat_debug))[:80]:
    print(f"  {x}")

with open(os.path.join(OUT, "il2cpp_literals.json"), "w", encoding="utf-8") as f:
    json.dump({"count": len(literals), "urls": uniq(urls), "endpoints": uniq(endpoints), "iap_skus": uniq(iap_skus), "cheat_debug": uniq(cheat_debug), "bundle_refs": uniq(bundle_refs)}, f, indent=2, ensure_ascii=False)

with open(os.path.join(OUT, "il2cpp_all_literals.txt"), "w", encoding="utf-8") as f:
    for s in literals:
        f.write(s.replace("\n", "\\n").replace("\r", "") + "\n")

with open(os.path.join(OUT, "il2cpp_assemblies.json"), "w", encoding="utf-8") as f:
    json.dump({"studio": studio_imgs, "third_party": third_party_imgs, "engine": engine_imgs}, f, indent=2)

print("\nSaved studio_classes_outline.txt, il2cpp_literals.json, il2cpp_all_literals.txt, il2cpp_assemblies.json")
