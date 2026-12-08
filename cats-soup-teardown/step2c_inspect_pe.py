import os
import struct

EXT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown\extracted"
files = [os.path.join(EXT_DIR, "eg1.bin")]
tp_dir = os.path.join(EXT_DIR, "tp1_dlls")
for fn in sorted(os.listdir(tp_dir)):
    files.append(os.path.join(tp_dir, fn))

for p in files:
    with open(p, "rb") as f:
        data = f.read()
    e_lfanew = struct.unpack_from("<I", data, 0x3C)[0]
    nt_sig = data[e_lfanew:e_lfanew+4] if e_lfanew + 4 <= len(data) else b"<OOB>"
    pe_pos = data.find(b"PE\x00\x00")
    bsjb_pos = data.find(b"BSJB")
    mscoree = data.find(b"_CorDllMain")
    text_sec = data.find(b".text\x00")
    print(f"=== {os.path.basename(p)} ({len(data)} B) ===")
    print(f"  e_lfanew=0x{e_lfanew:x}, bytes@e_lfanew={nt_sig}, find(PE\\0\\0)=0x{pe_pos if pe_pos>=0 else 0:x} ({pe_pos})")
    print(f"  find(BSJB)={bsjb_pos} (0x{bsjb_pos:x} if >=0), find(_CorDllMain)={mscoree}, find(.text)={text_sec}")
    print(f"  0x00..0x40: {data[:64].hex()}")
    print(f"  0x40..0x90: {data[64:144].hex()}")
    if bsjb_pos >= 0:
        print(f"  BSJB+0..64: {data[bsjb_pos:bsjb_pos+64]}")
    else:
        # Check if XORed with single byte or small key around 0x80
        print(f"  0x80..0xC0 ascii: {data[0x80:0xC0]}")
        # Look for common strings
        for s in [b"Assembly", b"UnityEngine", b"System", b"EngineGame", b"Place", b"Cat"]:
            pos = data.find(s)
            if pos >= 0:
                print(f"  found {s!r} at {pos}")
