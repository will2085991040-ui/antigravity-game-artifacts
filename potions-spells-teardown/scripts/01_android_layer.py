import os, struct, json, re, collections, zipfile

WORK = r"C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown"
BASE = os.path.join(WORK, "unpacked", "base")
ARM64 = os.path.join(WORK, "unpacked", "arm64")
OUT = os.path.join(WORK, "analysis")
os.makedirs(OUT, exist_ok=True)

# --- 1. Android Binary XML (AXML) Decoder ---
RES_STRING_POOL_TYPE = 0x0001
RES_XML_TYPE = 0x0003
RES_XML_START_NAMESPACE_TYPE = 0x0100
RES_XML_END_NAMESPACE_TYPE = 0x0101
RES_XML_START_ELEMENT_TYPE = 0x0102
RES_XML_END_ELEMENT_TYPE = 0x0103
RES_XML_CDATA_TYPE = 0x0104
RES_XML_RESOURCE_MAP_TYPE = 0x0180

def decode_axml(path):
    data = open(path, "rb").read()
    pos = 0
    rtype, hdr_size, total_size = struct.unpack_from("<HHI", data, pos)
    assert rtype == RES_XML_TYPE, f"Not AXML: {hex(rtype)}"
    pos += hdr_size

    strings = []
    res_map = []
    ns_map = {}
    root = {"tag": "__root__", "attrs": {}, "children": []}
    stack = [root]

    while pos < len(data):
        if pos + 8 > len(data):
            break
        ctype, chdr, csize = struct.unpack_from("<HHI", data, pos)
        if csize < 8 or pos + csize > len(data):
            break
        if ctype == RES_STRING_POOL_TYPE:
            str_cnt, style_cnt, flags, str_start, style_start = struct.unpack_from("<IIIII", data, pos + 8)
            is_utf8 = bool(flags & (1 << 8))
            offsets = struct.unpack_from(f"<{str_cnt}I", data, pos + chdr)
            base_str = pos + str_start
            for off in offsets:
                p = base_str + off
                if is_utf8:
                    # utf16 len (1-2 bytes), utf8 len (1-2 bytes)
                    b = data[p]; p += 1
                    if b & 0x80: p += 1
                    b = data[p]; p += 1
                    if b & 0x80:
                        u8len = ((b & 0x7F) << 8) | data[p]; p += 1
                    else:
                        u8len = b
                    s = data[p:p+u8len].decode("utf-8", errors="replace")
                else:
                    u16len = struct.unpack_from("<H", data, p)[0]; p += 2
                    if u16len & 0x8000:
                        u16len = ((u16len & 0x7FFF) << 16) | struct.unpack_from("<H", data, p)[0]; p += 2
                    s = data[p:p+u16len*2].decode("utf-16le", errors="replace")
                strings.append(s)
        elif ctype == RES_XML_RESOURCE_MAP_TYPE:
            cnt = (csize - chdr) // 4
            res_map = list(struct.unpack_from(f"<{cnt}I", data, pos + chdr))
        elif ctype == RES_XML_START_NAMESPACE_TYPE:
            prefix_i, uri_i = struct.unpack_from("<ii", data, pos + chdr)
            if 0 <= prefix_i < len(strings) and 0 <= uri_i < len(strings):
                ns_map[strings[uri_i]] = strings[prefix_i]
        elif ctype == RES_XML_START_ELEMENT_TYPE:
            ns_i, name_i, attr_start, attr_size, attr_cnt = struct.unpack_from("<iiHHH", data, pos + chdr)
            tag = strings[name_i] if 0 <= name_i < len(strings) else f"#{name_i}"
            attrs = {}
            ap = pos + chdr + attr_start
            for _ in range(attr_cnt):
                a_ns, a_name, a_raw, a_vsize, a_vzero, a_vtype, a_vdata = struct.unpack_from("<iiiHBBi", data, ap)
                ap += attr_size
                k = strings[a_name] if 0 <= a_name < len(strings) else f"attr_{a_name}"
                if 0 <= a_ns < len(strings) and strings[a_ns] in ns_map:
                    k = f"{ns_map[strings[a_ns]]}:{k}"
                if a_vtype == 0x03: # string
                    v = strings[a_vdata] if 0 <= a_vdata < len(strings) else f"@str/{a_vdata}"
                elif a_vtype == 0x12: # boolean
                    v = "true" if a_vdata != 0 else "false"
                elif a_vtype == 0x10: # dec int
                    v = str(a_vdata)
                elif a_vtype == 0x11: # hex int
                    v = hex(a_vdata & 0xFFFFFFFF)
                elif a_vtype == 0x01: # reference
                    v = f"@0x{a_vdata & 0xFFFFFFFF:08x}"
                elif a_vtype == 0x04: # float
                    v = str(struct.unpack("<f", struct.pack("<i", a_vdata))[0])
                else:
                    v = f"(t=0x{a_vtype:02x})0x{a_vdata & 0xFFFFFFFF:x}"
                    if 0 <= a_raw < len(strings):
                        v = strings[a_raw]
                attrs[k] = v
            node = {"tag": tag, "attrs": attrs, "children": []}
            stack[-1]["children"].append(node)
            stack.append(node)
        elif ctype == RES_XML_END_ELEMENT_TYPE:
            if len(stack) > 1:
                stack.pop()
        pos += csize
    return root["children"][0] if root["children"] else root

def to_xml_lines(node, indent=0):
    sp = "  " * indent
    attr_s = " ".join(f'{k}="{v}"' for k, v in node["attrs"].items())
    open_tag = f"<{node['tag']}" + (f" {attr_s}" if attr_s else "")
    if not node["children"]:
        return [f"{sp}{open_tag} />"]
    lines = [f"{sp}{open_tag}>"]
    for ch in node["children"]:
        lines.extend(to_xml_lines(ch, indent + 1))
    lines.append(f"{sp}</{node['tag']}>")
    return lines

base_manifest = decode_axml(os.path.join(BASE, "AndroidManifest.xml"))
arm64_manifest = decode_axml(os.path.join(ARM64, "AndroidManifest.xml"))

with open(os.path.join(OUT, "base_AndroidManifest.xml"), "w", encoding="utf-8") as f:
    f.write("\n".join(to_xml_lines(base_manifest)))
with open(os.path.join(OUT, "arm64_AndroidManifest.xml"), "w", encoding="utf-8") as f:
    f.write("\n".join(to_xml_lines(arm64_manifest)))

# Summarize Manifest
print("=== BASE MANIFEST ROOT ===")
print(json.dumps(base_manifest["attrs"], indent=2))
print("=== ARM64 MANIFEST ROOT ===")
print(json.dumps(arm64_manifest["attrs"], indent=2))

perms = [c["attrs"].get("android:name") for c in base_manifest["children"] if c["tag"] == "uses-permission"]
custom_perms = [c["attrs"] for c in base_manifest["children"] if c["tag"] == "permission"]
features = [c["attrs"] for c in base_manifest["children"] if c["tag"] == "uses-feature"]
queries = []
for c in base_manifest["children"]:
    if c["tag"] == "queries":
        for qc in c["children"]:
            queries.append((qc["tag"], qc["attrs"], [(x["tag"], x["attrs"]) for x in qc["children"]]))

app = next((c for c in base_manifest["children"] if c["tag"] == "application"), None)
print(f"\nPermissions ({len(perms)}):", perms)
print(f"Custom Permissions ({len(custom_perms)}):", custom_perms)
print(f"Uses-Features ({len(features)}):", features)
print(f"Queries ({len(queries)}):", len(queries))
print("\n=== APPLICATION ATTRS ===")
print(json.dumps(app["attrs"], indent=2))

comp_counts = collections.Counter(c["tag"] for c in app["children"])
print("\n=== APPLICATION COMPONENTS ===", dict(comp_counts))

for comp_type in ["activity", "activity-alias", "service", "receiver", "provider"]:
    items = [c for c in app["children"] if c["tag"] == comp_type]
    print(f"\n--- {comp_type.upper()} ({len(items)}) ---")
    for it in items:
        nm = it["attrs"].get("android:name", "")
        exp = it["attrs"].get("android:exported", "")
        auth = it["attrs"].get("android:authorities", "")
        ifilters = []
        for ch in it["children"]:
            if ch["tag"] == "intent-filter":
                acts = [x["attrs"].get("android:name","") for x in ch["children"] if x["tag"]=="action"]
                cats = [x["attrs"].get("android:name","") for x in ch["children"] if x["tag"]=="category"]
                datas = [x["attrs"] for x in ch["children"] if x["tag"]=="data"]
                ifilters.append({"actions": acts, "categories": cats, "data": datas})
        extra = ""
        if exp: extra += f" exported={exp}"
        if auth: extra += f" authorities={auth}"
        if ifilters: extra += f" intents={json.dumps(ifilters)}"
        print(f"  {nm}{extra}")

metas = [c["attrs"] for c in app["children"] if c["tag"] == "meta-data"]
print(f"\n--- META-DATA ({len(metas)}) ---")
for m in metas:
    k = m.get("android:name", "")
    v = m.get("android:value", m.get("android:resource", ""))
    # Redact long key-like values partially
    if any(w in k.lower() for w in ["key", "token", "secret", "id"]) and len(v) > 20 and not v.startswith("@"):
        v_disp = v[:10] + "..." + v[-4:] + f" (len={len(v)})"
    else:
        v_disp = v
    print(f"  {k} = {v_disp}")

# --- 2. Properties & META-INF versions ---
print("\n=== ROOT .properties & META-INF/*.version ===")
props = {}
for fn in sorted(os.listdir(BASE)):
    if fn.endswith(".properties") or fn == "info.txt":
        txt = open(os.path.join(BASE, fn), "r", encoding="utf-8", errors="replace").read().strip().replace("\n", " | ")
        props[fn] = txt
        print(f"  {fn}: {txt}")

meta_dir = os.path.join(BASE, "META-INF")
versions = {}
for fn in sorted(os.listdir(meta_dir)):
    if fn.endswith(".version"):
        v = open(os.path.join(meta_dir, fn), "r", encoding="utf-8", errors="replace").read().strip()
        versions[fn] = v
print(f"\nMETA-INF *.version ({len(versions)}):")
for k, v in versions.items():
    print(f"  {k}: {v}")

# Inspect META-INF signature files & APK Signing Block
sig_files = [fn for fn in sorted(os.listdir(meta_dir)) if fn.endswith((".RSA", ".DSA", ".EC", ".SF"))]
print("\nMETA-INF signature files:", sig_files)

# Check APK Signing Block v2/v3
for label, apk_path in [("base.apk", os.path.join(WORK, "xapk", "com.rogueharbour.potionsandspells.apk")),
                        ("arm64.apk", os.path.join(WORK, "xapk", "config.arm64_v8a.apk"))]:
    raw = open(apk_path, "rb").read()
    idx = raw.rfind(b"APK Sig Block 42")
    if idx != -1:
        blk_size = struct.unpack_from("<Q", raw, idx - 8)[0]
        blk_start = idx + 16 - blk_size - 8
        # Parse ID-value pairs
        p = blk_start + 8
        end = idx - 8
        pair_ids = []
        certs_cn = []
        while p + 12 <= end:
            plen = struct.unpack_from("<Q", raw, p)[0]; p += 8
            pid = struct.unpack_from("<I", raw, p)[0]
            pval = raw[p+4:p+plen]
            pair_ids.append((hex(pid), plen - 4))
            # Extract ASCII CN/O strings from X.509 cert bytes inside signing block
            found = re.findall(rb"[A-Za-z0-9 ._@\-]{6,60}", pval)
            if pid in (0x7109871a, 0xf05368c0, 0x1b93ad61):
                certs_cn.append((hex(pid), [x.decode("ascii", "ignore") for x in found if any(k in x for k in [b"Rogue", b"All", b"Ace", b"Google", b"Android", b"Harbour", b"Potions", b"CN", b"US", b"GB", b"CA", b"com."])][:12]))
            p += plen
        print(f"APK Sig Block ({label}): size={blk_size}, pairs={pair_ids}")
        if certs_cn:
            print(f"  cert hints: {certs_cn}")
    else:
        print(f"APK Sig Block ({label}): NOT FOUND")

# --- 3. Decode res/xml/* ---
res_xml_dir = os.path.join(BASE, "res", "xml")
if os.path.isdir(res_xml_dir):
    print("\n=== res/xml/* ===")
    for fn in sorted(os.listdir(res_xml_dir)):
        fp = os.path.join(res_xml_dir, fn)
        try:
            tree = decode_axml(fp)
            print(f"--- res/xml/{fn} ---")
            print("\n".join(to_xml_lines(tree))[:1500])
        except Exception as e:
            print(f"--- res/xml/{fn} (non-AXML: {e}) ---")

# --- 4. Parse all intact DEX files ---
print("\n=== DEX FILES ANALYSIS ===")
dex_paths = []
for fn in sorted(os.listdir(BASE)):
    if fn.endswith(".dex"):
        dex_paths.append((fn, os.path.join(BASE, fn)))
an_dex = os.path.join(BASE, "assets", "audience_network", "classes.dex")
if os.path.exists(an_dex):
    dex_paths.append(("assets/audience_network/classes.dex", an_dex))

pkg2 = collections.Counter()
pkg3 = collections.Counter()
total_classes = 0
total_methods = 0
dex_summary = []

def read_uleb128(buf, pos):
    res = 0; shift = 0
    while True:
        b = buf[pos]; pos += 1
        res |= (b & 0x7F) << shift
        if not (b & 0x80): break
        shift += 7
    return res, pos

for name, dp in dex_paths:
    buf = open(dp, "rb").read()
    magic = buf[:8]
    if not magic.startswith(b"dex\n"):
        print(f"  {name}: INVALID/CORRUPT header {magic.hex()} (size={len(buf)})")
        dex_summary.append({"name": name, "status": "corrupt", "size": len(buf)})
        continue
    ver = magic[4:7].decode("ascii", "ignore")
    file_size, hdr_size, endian, link_sz, link_off, map_off, str_cnt, str_off, type_cnt, type_off, proto_cnt, proto_off, fld_cnt, fld_off, meth_cnt, meth_off, cls_cnt, cls_off = struct.unpack_from("<18I", buf, 32)
    dex_summary.append({"name": name, "status": "ok", "ver": ver, "size": len(buf), "classes": cls_cnt, "methods": meth_cnt, "strings": str_cnt})
    total_classes += cls_cnt
    total_methods += meth_cnt
    print(f"  {name}: DEX v{ver}, size={len(buf)/1048576:.2f}MB, classes={cls_cnt}, methods={meth_cnt}, strings={str_cnt}")
    # Parse class_def -> type_id -> string_id
    def get_str(sid):
        s_off = struct.unpack_from("<I", buf, str_off + sid * 4)[0]
        ulen, p = read_uleb128(buf, s_off)
        end = buf.find(b"\x00", p)
        return buf[p:end].decode("utf-8", errors="replace")
    for i in range(cls_cnt):
        try:
            cls_type_idx = struct.unpack_from("<I", buf, cls_off + i * 32)[0]
            desc_sid = struct.unpack_from("<I", buf, type_off + cls_type_idx * 4)[0]
            desc = get_str(desc_sid)
            if desc.startswith("L") and desc.endswith(";"):
                parts = desc[1:-1].split("/")
                if len(parts) >= 2:
                    pkg2[".".join(parts[:2])] += 1
                if len(parts) >= 3:
                    pkg3[".".join(parts[:3])] += 1
                elif len(parts) == 1:
                    pkg2["(default)"] += 1
        except Exception:
            break

print(f"\nTOTAL INTACT DEX: classes={total_classes}, methods={total_methods}")
print("\n=== TOP 60 JAVA/KOTLIN PACKAGES (3-level) ===")
for k, v in pkg3.most_common(60):
    print(f"  {v:5d}  {k}")

print("\n=== GAME-SPECIFIC / STUDIO PACKAGES IN DEX ===")
for k, v in sorted(pkg3.items()):
    if any(w in k.lower() for w in ["rogue", "potion", "spell", "aces", "unity", "coherence", "helpshift", "applovin", "max", "firebase", "pangle", "bytedance", "moloco", "bidmachine", "explorestack", "amazon", "fyber", "inneractive", "mbridge", "vungle", "ironsource", "inmobi", "chartboost", "facebook", "meta", "adjust", "appsflyer", "singular", "tenjin", "branch", "sentry", "bugsnag", "datadog", "onesignal", "braze", "amplitude", "mixpanel", "gameanalytics", "playfab", "nakama"]):
        print(f"  {v:5d}  {k}")

with open(os.path.join(OUT, "android_layer_summary.json"), "w", encoding="utf-8") as f:
    json.dump({
        "dex_summary": dex_summary,
        "top_pkg2": pkg2.most_common(80),
        "top_pkg3": pkg3.most_common(120),
        "permissions": perms,
        "versions": versions,
        "props": props,
    }, f, indent=2)
print("\nSaved android_layer_summary.json")
