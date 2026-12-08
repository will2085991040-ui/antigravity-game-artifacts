import os
import sys
import zipfile
import struct
from collections import Counter, defaultdict

APK_PATH = r"C:\Users\mine\Documents\xwechat_files\wxid_irs4a7nyhcfq22_ec04\msg\file\2026-12\base.apk.1"
OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
EXT_DIR = os.path.join(OUT_DIR, "extracted")
os.makedirs(EXT_DIR, exist_ok=True)

with zipfile.ZipFile(APK_PATH, 'r') as zf:
    infos = zf.infolist()
    print(f"Total ZIP entries: {len(infos)}")

    top_counts = Counter()
    top_sizes = Counter()
    asset_subdirs = Counter()
    clr_files = []
    non_model_assets = []
    model_paths = []

    for info in infos:
        name = info.filename
        parts = name.split('/')
        top = parts[0] if len(parts) > 1 else '<root>'
        top_counts[top] += 1
        top_sizes[top] += info.file_size
        if name.startswith("assets/"):
            sub = "/".join(parts[:3]) if len(parts) >= 3 else "/".join(parts[:2])
            asset_subdirs[sub] += 1
            if name.startswith("assets/android/clr/"):
                clr_files.append((name, info.file_size))
            elif name.startswith("assets/android/model/"):
                model_paths.append((name[len("assets/android/model/"):], info.file_size))
            else:
                non_model_assets.append((name, info.file_size))

    print("\n=== Top-level ZIP dirs ===")
    for k, v in top_counts.most_common():
        print(f"  {k}: {v} files ({top_sizes[k]/1024/1024:.2f} MB)")

    print("\n=== assets/ subdirs ===")
    for k, v in asset_subdirs.most_common(50):
        print(f"  {k}: {v} files")

    print("\n=== assets/android/clr/ ===")
    for name, sz in clr_files:
        data = zf.read(name)
        head = data[:32]
        out_p = os.path.join(EXT_DIR, os.path.basename(name))
        with open(out_p, "wb") as f:
            f.write(data)
        print(f"  {name}: {sz} bytes ({sz/1024/1024:.2f} MB) | head={head[:16].hex()} | ascii={head[:16]}")

    print(f"\n=== Non-model assets ({len(non_model_assets)} total, showing first 120) ===")
    for name, sz in sorted(non_model_assets)[:120]:
        print(f"  {name} ({sz} B)")

    # Save full model path list
    with open(os.path.join(OUT_DIR, "model_bundles.txt"), "w", encoding="utf-8") as f:
        for p, sz in sorted(model_paths):
            f.write(f"{sz}\t{p}\n")
    print(f"\nSaved {len(model_paths)} model bundle paths to model_bundles.txt")

    # Also check if global-metadata.dat exists
    for info in infos:
        if "global-metadata" in info.filename or info.filename.endswith(".json") or info.filename.endswith(".bytes") or info.filename.endswith(".csv") or info.filename.endswith(".db"):
            if not info.filename.startswith("assets/android/model/"):
                print(f"  [INTERESTING] {info.filename} ({info.file_size} B)")
