import os, struct, json, re, collections

WORK = r"C:\Users\mine\.gemini\antigravity\scratch\potions-spells-teardown"
BASE = os.path.join(WORK, "unpacked", "base")
ARM64 = os.path.join(WORK, "unpacked", "arm64", "lib", "arm64-v8a")
OUT = os.path.join(WORK, "analysis")

# --- 1. Pure-Python LZ4 Block Decompressor for UnityFS ---
def lz4_decompress_block(src, uncompressed_size):
    out = bytearray()
    i = 0
    n = len(src)
    while i < n:
        token = src[i]; i += 1
        lit_len = token >> 4
        if lit_len == 15:
            while i < n:
                b = src[i]; i += 1
                lit_len += b
                if b != 255: break
        out.extend(src[i:i+lit_len])
        i += lit_len
        if i >= n:
            break
        offset = src[i] | (src[i+1] << 8); i += 2
        if offset == 0:
            break
        match_len = (token & 0x0F) + 4
        if (token & 0x0F) == 15:
            while i < n:
                b = src[i]; i += 1
                match_len += b
                if b != 255: break
        # Copy overlapping match
        pos = len(out) - offset
        for _ in range(match_len):
            out.append(out[pos])
            pos += 1
    return bytes(out[:uncompressed_size])

def parse_unityfs_toc(path_or_bytes, max_read=None):
    if isinstance(path_or_bytes, str):
        with open(path_or_bytes, "rb") as f:
            buf = f.read(max_read) if max_read else f.read()
    else:
        buf = path_or_bytes
    if not buf.startswith(b"UnityFS\x00"):
        return None
    p = 8
    ver = struct.unpack_from(">I", buf, p)[0]; p += 4
    e1 = buf.index(b"\x00", p); player = buf[p:e1].decode(); p = e1 + 1
    e2 = buf.index(b"\x00", p); rev = buf[p:e2].decode(); p = e2 + 1
    total_size, cblk_sz, ublk_sz, flags = struct.unpack_from(">QIII", buf, p); p += 20
    # UnityFS v7+ aligns blocksInfo header to 16 bytes
    if ver >= 7:
        p = (p + 15) & ~15
    comp_type = flags & 0x3F
    info_at_end = bool(flags & 0x80)
    if info_at_end:
        cblk = buf[len(buf) - cblk_sz : len(buf)]
        data_offset = p
    else:
        cblk = buf[p : p + cblk_sz]
        data_offset = p + cblk_sz
        if flags & 0x200: # kBlockInfoNeedPaddingAtStart
            data_offset = (data_offset + 15) & ~15
    if comp_type in (2, 3): # LZ4 / LZ4HC
        ublk = lz4_decompress_block(cblk, ublk_sz)
    elif comp_type == 0:
        ublk = cblk
    else:
        return {"ver": ver, "rev": rev, "flags": hex(flags), "comp": comp_type, "error": f"unsupported comp {comp_type}"}
    # Parse blocksInfo: 16-byte hash, blockCount, blocks[(uSize, cSize, bFlags)], nodeCount, nodes[(off, size, nFlags, name)]
    q = 16
    blk_cnt = struct.unpack_from(">I", ublk, q)[0]; q += 4
    blocks = []
    for _ in range(blk_cnt):
        us, cs, bf = struct.unpack_from(">IIH", ublk, q); q += 10
        blocks.append((us, cs, bf))
    node_cnt = struct.unpack_from(">I", ublk, q)[0]; q += 4
    nodes = []
    for _ in range(node_cnt):
        noff, nsz, nfl = struct.unpack_from(">QQI", ublk, q); q += 20
        ne = ublk.index(b"\x00", q)
        nname = ublk[q:ne].decode("utf-8", errors="replace"); q = ne + 1
        nodes.append({"name": nname, "offset": noff, "size": nsz, "flags": nfl})
    return {
        "ver": ver, "rev": rev, "total_size": total_size, "flags": hex(flags),
        "block_count": blk_cnt, "data_offset": data_offset, "blocks": blocks, "nodes": nodes
    }

def decompress_unityfs_node(path, node_idx=0):
    buf = open(path, "rb").read()
    toc = parse_unityfs_toc(buf)
    if not toc or "error" in toc: return None, toc
    # Reconstruct uncompressed stream
    stream = bytearray()
    cur = toc["data_offset"]
    for us, cs, bf in toc["blocks"]:
        ct = bf & 0x3F
        chunk = buf[cur:cur+cs]; cur += cs
        if ct in (2, 3):
            stream.extend(lz4_decompress_block(chunk, us))
        elif ct == 0:
            stream.extend(chunk)
        else:
            return None, toc
    nd = toc["nodes"][node_idx]
    return bytes(stream[nd["offset"] : nd["offset"] + nd["size"]]), toc

print("=== 1. data.unity3d INTERNAL STRUCTURE (UnityFS TOC) ===")
import zipfile
apk_path = os.path.join(WORK, "xapk", "com.rogueharbour.potionsandspells.apk")
with zipfile.ZipFile(apk_path, "r") as zf:
    info = zf.getinfo("assets/bin/Data/data.unity3d")
    with open(apk_path, "rb") as f:
        f.seek(info.header_offset)
        lh = f.read(30)
        fn_len, ex_len = struct.unpack_from("<HH", lh, 26)
        data_start = info.header_offset + 30 + fn_len + ex_len
        f.seek(data_start)
        # Header + compressed blocksInfo is at start (flags=0x243, bit 0x80 is NOT set!)
        head_chunk = f.read(262144)
        toc = parse_unityfs_toc(head_chunk)
        if toc and "nodes" in toc:
            print(f"UnityFS v{toc['ver']}, rev={toc['rev']}, blocks={toc['block_count']}, nodes={len(toc['nodes'])}")
            for nd in toc["nodes"]:
                print(f"  {nd['name']:45s} off=0x{nd['offset']:09x} size={nd['size']:11,d} ({nd['size']/1048576:6.2f} MB) flags=0x{nd['flags']:x}")
            # Also decompress the first few small blocks to inspect globalgamemanagers (scenes, build settings, productName, companyName)!
            f.seek(data_start + toc["data_offset"])
            raw_stream = bytearray()
            need_bytes = 0
            for nd in toc["nodes"]:
                if nd["name"] in ("globalgamemanagers", "globalgamemanagers.assets"):
                    need_bytes = max(need_bytes, nd["offset"] + nd["size"])
            need_bytes = min(need_bytes, 4 * 1024 * 1024)
            u_acc = 0
            for us, cs, bf in toc["blocks"]:
                chunk = f.read(cs)
                ct = bf & 0x3F
                if ct in (2, 3):
                    raw_stream.extend(lz4_decompress_block(chunk, us))
                elif ct == 0:
                    raw_stream.extend(chunk)
                u_acc += us
                if u_acc >= need_bytes:
                    break
            ggm_node = next((nd for nd in toc["nodes"] if nd["name"] == "globalgamemanagers"), None)
            if ggm_node and ggm_node["offset"] + ggm_node["size"] <= len(raw_stream):
                ggm = bytes(raw_stream[ggm_node["offset"] : ggm_node["offset"] + ggm_node["size"]])
                scenes = re.findall(rb"Assets/[A-Za-z0-9_/# \-\.]+\.unity", ggm)
                print("\n  [globalgamemanagers] Build Scenes:")
                for sc in scenes:
                    print("   ", sc.decode("utf-8", "replace"))
                # Extract notable strings like company/product/bundleId/analytics/PlayFab
                ascii_s = re.findall(rb"[A-Za-z0-9_.\-/: ]{6,100}", ggm)
                interesting = [s.decode("ascii","ignore") for s in ascii_s if any(w in s.lower() for w in [b"rogue", b"potion", b"spell", b"all aces", b"playfab", b"unity", b"armoury", b"scene", b"bundle", b"cloud"])]
                print("  [globalgamemanagers] Notable strings (deduped, top 40):")
                for s in list(dict.fromkeys(interesting))[:40]:
                    print("   ", s)

print("\n=== 2. INSPECT LIVE ASSETBUNDLE SERIALIZED DATA (shop, guidance, storyboard, seasons, events) ===")
for rel_b in ["assets/shop", "assets/seasons/sea_scorpio", "assets/events/lte_winter", "assets/tarot", "assets/hatchery"]:
    bp = os.path.join(BASE, rel_b)
    if not os.path.exists(bp): continue
    blob, btoc = decompress_unityfs_node(bp, 0)
    if blob:
        print(f"\n--- Bundle {rel_b} (decompressed node0={len(blob):,} bytes, nodes={len(btoc['nodes'])}) ---")
        strs = re.findall(rb"[A-Za-z0-9_./:\-+ ]{5,100}", blob)
        uniq_s = []
        seen = set()
        for s in strs:
            st = s.decode("ascii", "ignore").strip()
            if len(st) >= 5 and st not in seen and not re.match(r"^[0-9a-f]{24,}$", st):
                seen.add(st); uniq_s.append(st)
        # Show most informative strings (filtering binary noise)
        good = [s for s in uniq_s if re.search(r"[A-Za-z]{4,}", s) and not re.search(r"[^A-Za-z0-9_./:\-+ ,\'()!?#$%]", s)]
        print(f"  Extracted {len(good)} clean strings; sample 45:")
        for s in good[:45]:
            print(f"    {s}")

# --- 3. ARM64 Native ELF Analysis ---
print("\n=== 3. ARM64 NATIVE LIBRARIES ELF ANALYSIS (23 .so files) ===")
def parse_elf64(path):
    data = open(path, "rb").read()
    if data[:4] != b"\x7fELF" or data[4] != 2:
        return {"error": "not ELF64"}
    e_machine = struct.unpack_from("<H", data, 18)[0]
    e_shoff = struct.unpack_from("<Q", data, 40)[0]
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<HHH", data, 58)
    sections = []
    strtab_off = 0
    if e_shoff and e_shnum and e_shstrndx < e_shnum:
        sh_str_hdr = e_shoff + e_shstrndx * e_shentsize
        shstr_off = struct.unpack_from("<Q", data, sh_str_hdr + 24)[0]
        for i in range(e_shnum):
            h = e_shoff + i * e_shentsize
            sh_name, sh_type, sh_flags, sh_addr, sh_offset, sh_size, sh_link = struct.unpack_from("<IIQQQQI", data, h)
            ne = data.find(b"\x00", shstr_off + sh_name)
            sname = data[shstr_off + sh_name : ne].decode("ascii", "ignore")
            sections.append((sname, sh_type, sh_offset, sh_size, sh_link))
    # Find .dynamic (SHT_DYNAMIC=6) and .dynstr
    needed = []
    soname = ""
    dyn_sec = next((s for s in sections if s[1] == 6), None)
    if dyn_sec:
        _, _, doff, dsz, dlink = dyn_sec
        dynstr_off = sections[dlink][2] if dlink < len(sections) else 0
        for p in range(doff, doff + dsz, 16):
            tag, val = struct.unpack_from("<qQ", data, p)
            if tag == 0: break
            if tag == 1: # DT_NEEDED
                ne = data.find(b"\x00", dynstr_off + val)
                needed.append(data[dynstr_off + val : ne].decode("ascii", "ignore"))
            elif tag == 14: # DT_SONAME
                ne = data.find(b"\x00", dynstr_off + val)
                soname = data[dynstr_off + val : ne].decode("ascii", "ignore")
    # Build ID (.note.gnu.build-id)
    build_id = ""
    bid_sec = next((s for s in sections if s[0] == ".note.gnu.build-id"), None)
    if bid_sec:
        _, _, boff, bsz, _ = bid_sec
        if bsz >= 16:
            namesz, descsz, ntype = struct.unpack_from("<III", data, boff)
            desc_off = boff + 12 + ((namesz + 3) & ~3)
            build_id = data[desc_off : desc_off + descsz].hex()
    # Count exported functions in .dynsym (SHT_DYNSYM=11)
    dynsym_sec = next((s for s in sections if s[1] == 11), None)
    exports = []
    if dynsym_sec:
        _, _, soff, ssz, slink = dynsym_sec
        dynstr_off = sections[slink][2] if slink < len(sections) else 0
        for p in range(soff, soff + ssz, 24):
            st_name, st_info, st_other, st_shndx, st_val, st_size = struct.unpack_from("<IBBHQQ", data, p)
            if st_shndx != 0 and (st_info >> 4) in (1, 2) and st_name:
                ne = data.find(b"\x00", dynstr_off + st_name)
                exports.append(data[dynstr_off + st_name : ne].decode("ascii", "ignore"))
    # Compiler/NDK comment
    comment = ""
    cmt_sec = next((s for s in sections if s[0] == ".comment"), None)
    if cmt_sec:
        _, _, coff, csz, _ = cmt_sec
        comment = " | ".join(x.decode("ascii","ignore") for x in data[coff:coff+csz].split(b"\x00") if x)[:140]
    stripped = not any(s[0] == ".symtab" for s in sections)
    return {
        "size": len(data), "machine": e_machine, "soname": soname, "stripped": stripped,
        "build_id": build_id[:20], "needed": needed, "export_count": len(exports),
        "sample_exports": exports[:10], "comment": comment
    }

so_summary = []
for fn in sorted(os.listdir(ARM64)):
    if not fn.endswith(".so"): continue
    info = parse_elf64(os.path.join(ARM64, fn))
    info["name"] = fn
    so_summary.append(info)
    print(f"  {fn:40s} {info['size']/1048576:6.2f}MB stripped={str(info['stripped']):5s} exports={info['export_count']:5d} needed={info['needed']}")
    if info["comment"]:
        print(f"      compiler: {info['comment']}")
    if fn in ("libunitycoherencenative.so", "lib_burst_generated.so", "libapplovin-native-crash-reporter.so", "libpglarmor.so", "libnms.so"):
        print(f"      sample_exports: {info['sample_exports'][:8]}")

# Check strings in libunitycoherencenative.so and libil2cpp.so (key markers)
print("\n=== 4. SPECIAL NATIVE INSPECTIONS ===")
coh_path = os.path.join(ARM64, "libunitycoherencenative.so")
if os.path.exists(coh_path):
    cdata = open(coh_path, "rb").read()
    cstrs = [s.decode("ascii","ignore") for s in re.findall(rb"[A-Za-z0-9_./:\- ]{10,120}", cdata) if any(k in s.lower() for k in [b"coherence", b"unity", b"http", b"socket", b"sync", b"profiler", b"live", b"version", b"cloud"])]
    print("  libunitycoherencenative.so strings (top 25):")
    for s in list(dict.fromkeys(cstrs))[:25]:
        print("   ", s)

with open(os.path.join(OUT, "native_and_unityfs.json"), "w", encoding="utf-8") as f:
    json.dump({"so_files": so_summary}, f, indent=2)
print("\nSaved native_and_unityfs.json")
