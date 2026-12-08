import os
import struct
import zipfile
import json

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
EXT_DIR = os.path.join(OUT_DIR, "extracted")
TP1_DIR = os.path.join(EXT_DIR, "tp1_dlls")
os.makedirs(TP1_DIR, exist_ok=True)

APK_PATH = r"C:\Users\mine\Documents\xwechat_files\wxid_irs4a7nyhcfq22_ec04\msg\file\2026-12\base.apk.1"
with zipfile.ZipFile(APK_PATH, 'r') as zf:
    for p in ["assets/bin/Data/ScriptingAssemblies.json", "assets/bin/Data/RuntimeInitializeOnLoads.json"]:
        print(f"=== {p} ===")
        print(zf.read(p).decode('utf-8', errors='replace')[:4000])

# Unpack tp1.bin
tp1_path = os.path.join(EXT_DIR, "tp1.bin")
with open(tp1_path, "rb") as f:
    data = f.read()

print(f"\n=== Unpacking tp1.bin ({len(data)} bytes) ===")
offset = 0
idx = 0
while offset + 4 <= len(data):
    sz = struct.unpack_from("<I", data, offset)[0]
    offset += 4
    if sz == 0 or offset + sz > len(data):
        print(f"  [STOP] idx={idx} offset={offset-4} sz={sz} remaining={len(data)-offset}")
        break
    chunk = data[offset:offset+sz]
    offset += sz
    magic = chunk[:2]
    out_file = os.path.join(TP1_DIR, f"tp_{idx:03d}.dll")
    with open(out_file, "wb") as out:
        out.write(chunk)
    print(f"  tp_{idx:03d}.dll: {sz} bytes, magic={magic}")
    idx += 1

print(f"Unpacked {idx} DLLs from tp1.bin. Consumed {offset}/{len(data)} bytes.")
