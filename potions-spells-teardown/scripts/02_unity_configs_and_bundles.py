import os, json, re, struct, collections

WORK = r"C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown"
BASE = os.path.join(WORK, "unpacked", "base")
OUT = os.path.join(WORK, "analysis")
os.makedirs(OUT, exist_ok=True)

def read_text_safe(rel):
    p = os.path.join(BASE, rel)
    if not os.path.exists(p): return None
    return open(p, "r", encoding="utf-8", errors="replace").read()

print("=== 1. UNITY RUNTIME CONFIG FILES ===")
for rel in [
    "assets/bin/Data/boot.config",
    "assets/bin/Data/unity_app_guid",
    "assets/UnityServicesProjectConfiguration.json",
    "assets/google-services-desktop.json",
    "assets/info.txt",
    "info.txt",
    "assets/bm_networks/gam.bmnetwork",
    "assets/bm_networks/gam_dynamic.bmnetwork",
    "assets/template/metadata.json",
    "assets/iads/controllerVersion",
]:
    txt = read_text_safe(rel)
    if txt is not None:
        # Redact long api_key values in google-services-desktop.json
        if "google-services" in rel:
            txt = re.sub(r'("current_key"\s*:\s*")([^"]{8})[^"]+([^"]{4}")', r'\1\2***REDACTED***\3', txt)
        print(f"\n--- {rel} ---")
        print(txt.strip())

# ScriptingAssemblies.json
sa_raw = read_text_safe("assets/bin/Data/ScriptingAssemblies.json")
if sa_raw:
    sa = json.loads(sa_raw)
    names = sa.get("names", [])
    types = sa.get("types", [])
    print(f"\n=== 2. SCRIPTING ASSEMBLIES ({len(names)} assemblies) ===")
    # Group by type bitmask (16=user, 2=unity, etc.)
    by_type = collections.defaultdict(list)
    for n, t in zip(names, types):
        by_type[t].append(n)
    for t, lst in sorted(by_type.items()):
        print(f"  [type={t}] ({len(lst)}): " + ", ".join(lst))

# RuntimeInitializeOnLoads.json
riol_raw = read_text_safe("assets/bin/Data/RuntimeInitializeOnLoads.json")
if riol_raw:
    riol = json.loads(riol_raw)
    roots = riol.get("root", [])
    print(f"\n=== 3. RUNTIME INITIALIZE ON LOADS ({len(roots)} hooks) ===")
    for r in roots:
        print(f"  [{r.get('loadType')}] {r.get('assemblyName')} :: {r.get('nameSpace')}.{r.get('className')}.{r.get('methodName')} (unity={r.get('isUnityClass')})")

# Inspect data.unity3d header directly from APK (since it's stored uncompressed ctype=0!)
print("\n=== 4. data.unity3d HEADER & INTERNAL FILES ===")
apk_path = os.path.join(WORK, "xapk", "com.rogueharbour.potionsandspells.apk")
import zipfile
with zipfile.ZipFile(apk_path, "r") as zf:
    info = zf.getinfo("assets/bin/Data/data.unity3d")
    with open(apk_path, "rb") as f:
        f.seek(info.header_offset)
        lh = f.read(30)
        fn_len, ex_len = struct.unpack_from("<HH", lh, 26)
        data_start = info.header_offset + 30 + fn_len + ex_len
        f.seek(data_start)
        hdr = f.read(4096)
    print("  data.unity3d first 128 bytes ascii:", re.sub(rb"[^\x20-\x7e]", b".", hdr[:128]).decode())
    if hdr.startswith(b"UnityWebData1.0\x00"):
        head_len = struct.unpack_from("<I", hdr, 16)[0]
        print(f"  UnityWebData1.0 headerLen={head_len}")
        pos = 20
        entries = []
        while pos < head_len and pos + 12 <= len(hdr):
            off, sz, nlen = struct.unpack_from("<III", hdr, pos); pos += 12
            nm = hdr[pos:pos+nlen].decode("utf-8", errors="replace"); pos += nlen
            entries.append((nm, off, sz))
            print(f"    {nm:45s} off=0x{off:08x} size={sz:10,d} ({sz/1048576:.2f} MB)")
    elif hdr.startswith(b"UnityFS\x00"):
        # Parse UnityFS header
        p = 8
        ver = struct.unpack_from(">I", hdr, p)[0]; p += 4
        e1 = hdr.index(b"\x00", p); unity_ver = hdr[p:e1].decode(); p = e1 + 1
        e2 = hdr.index(b"\x00", p); unity_rev = hdr[p:e2].decode(); p = e2 + 1
        size, cblk, ublk, flags = struct.unpack_from(">QIII", hdr, p)
        print(f"  UnityFS v{ver}, player={unity_ver}, revision={unity_rev}, totalSize={size:,}, cblk={cblk}, ublk={ublk}, flags=0x{flags:x}")

# Inspect AssetBundles & .manifest files
print("\n=== 5. UNITY ASSETBUNDLES & MANIFESTS ===")
assets_dir = os.path.join(BASE, "assets")
manifest_files = []
for root, dirs, files in os.walk(assets_dir):
    for fn in sorted(files):
        if fn.endswith(".manifest"):
            manifest_files.append(os.path.join(root, fn))

bundle_records = []
all_asset_exts = collections.Counter()
all_asset_prefixes = collections.Counter()

for mf in sorted(manifest_files):
    rel_mf = os.path.relpath(mf, assets_dir).replace("\\", "/")
    bundle_path = mf[:-len(".manifest")]
    bsize = os.path.getsize(bundle_path) if os.path.exists(bundle_path) else 0
    txt = open(mf, "r", encoding="utf-8", errors="replace").read()
    # Parse CRC, Assets, Dependencies
    crc_m = re.search(r"^CRC:\s*(\d+)", txt, re.M)
    crc = crc_m.group(1) if crc_m else ""
    assets_list = []
    in_assets = False
    deps = []
    in_deps = False
    for line in txt.splitlines():
        if line.startswith("Assets:"):
            in_assets = True; in_deps = False; continue
        if line.startswith("Dependencies:"):
            in_deps = True; in_assets = False; continue
        if re.match(r"^[A-Za-z]", line):
            in_assets = False; in_deps = False; continue
        if in_assets and line.strip().startswith("- "):
            a = line.strip()[2:]
            assets_list.append(a)
            ext = os.path.splitext(a)[1].lower() or "(noext)"
            all_asset_exts[ext] += 1
            parts = a.split("/")
            if len(parts) >= 3:
                all_asset_prefixes["/".join(parts[:3])] += 1
            elif len(parts) >= 2:
                all_asset_prefixes["/".join(parts[:2])] += 1
        elif in_deps and line.strip().startswith("- "):
            deps.append(line.strip()[2:])
    # Read UnityFS header if exists
    unity_rev = ""
    flags_hex = ""
    if os.path.exists(bundle_path) and bsize > 64:
        bh = open(bundle_path, "rb").read(128)
        if bh.startswith(b"UnityFS\x00"):
            p = 12
            e1 = bh.index(b"\x00", p); p = e1 + 1
            e2 = bh.index(b"\x00", p); unity_rev = bh[p:e2].decode("ascii", "ignore"); p = e2 + 1
            _, _, _, fl = struct.unpack_from(">QIII", bh, p)
            flags_hex = hex(fl)
    bundle_records.append({
        "bundle": rel_mf[:-len(".manifest")],
        "size_bytes": bsize,
        "crc": crc,
        "unity_rev": unity_rev,
        "flags": flags_hex,
        "asset_count": len(assets_list),
        "deps": deps,
        "sample_assets": assets_list[:8],
        "assets": assets_list
    })

print(f"Total AssetBundle manifests: {len(bundle_records)}")
total_bsize = sum(b["size_bytes"] for b in bundle_records)
total_assets = sum(b["asset_count"] for b in bundle_records)
print(f"Total AssetBundle bytes: {total_bsize:,} ({total_bsize/1048576:.2f} MB), Total manifest asset entries: {total_assets}")
print(f"\n{'Bundle':35s} {'MB':>7s} {'Assets':>6s} {'UnityRev':>14s} {'Flags':>7s}  Sample")
for b in sorted(bundle_records, key=lambda x: -x["size_bytes"]):
    samp = b["sample_assets"][0] if b["sample_assets"] else "(manifest bundle)"
    print(f"  {b['bundle']:33s} {b['size_bytes']/1048576:7.2f} {b['asset_count']:6d} {b['unity_rev']:>14s} {b['flags']:>7s}  {samp}")

print("\n=== ASSET EXTENSIONS ACROSS ALL BUNDLES ===")
for k, v in all_asset_exts.most_common(30):
    print(f"  {v:5d}  {k}")

print("\n=== TOP 50 ASSET PATH PREFIXES ===")
for k, v in all_asset_prefixes.most_common(50):
    print(f"  {v:5d}  {k}")

# Also inspect Android.manifest full text
am = read_text_safe("assets/Android.manifest")
if am:
    print("\n=== assets/Android.manifest ===")
    print(am[:4000])

with open(os.path.join(OUT, "unity_bundles.json"), "w", encoding="utf-8") as f:
    json.dump(bundle_records, f, indent=2)
print("\nSaved unity_bundles.json")
