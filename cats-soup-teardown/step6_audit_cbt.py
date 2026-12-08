import os
import json
import re

CBT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower"
OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"

lines = []
lines.append("=== CANDY-BUNNY-TOWER DATA AUDIT ===")
data_dir = os.path.join(CBT_DIR, "data")
for fn in sorted(os.listdir(data_dir)):
    if not fn.endswith(".json"):
        continue
    p = os.path.join(data_dir, fn)
    with open(p, "r", encoding="utf-8") as f:
        obj = json.load(f)
    lines.append(f"\n--- data/{fn} ---")
    if isinstance(obj, dict):
        for k, v in obj.items():
            if isinstance(v, list):
                sample = ""
                if v and isinstance(v[0], dict):
                    keys = list(v[0].keys())
                    names = [str(x.get("id", x.get("name", ""))) for x in v[:8]]
                    sample = f"keys={keys[:10]} | first={names}"
                elif v:
                    sample = f"first={v[:6]}"
                lines.append(f"  {k}: list[{len(v)}] {sample}")
            elif isinstance(v, dict):
                lines.append(f"  {k}: dict[{len(v)}] keys={list(v.keys())[:15]}")
            else:
                lines.append(f"  {k}: {repr(v)}")
    elif isinstance(obj, list):
        lines.append(f"  root list[{len(obj)}]")

# Also summarize every .gd script: class_name, key consts, key funcs!
lines.append("\n\n=== CANDY-BUNNY-TOWER SCRIPTS AUDIT ===")
scripts_dir = os.path.join(CBT_DIR, "scripts")
for root, dirs, files in os.walk(scripts_dir):
    for fn in sorted(files):
        if not fn.endswith(".gd"):
            continue
        p = os.path.join(root, fn)
        rel = os.path.relpath(p, CBT_DIR).replace("\\", "/")
        with open(p, "r", encoding="utf-8") as f:
            txt = f.read()
        lcount = txt.count("\n") + 1
        consts = re.findall(r"^(?:const|enum)\s+(\w+[^\n]{0,80})", txt, re.M)
        funcs = re.findall(r"^func\s+(\w+\([^)]*\))", txt, re.M)
        signals = re.findall(r"^signal\s+(\w+[^\n]{0,60})", txt, re.M)
        lines.append(f"\n--- {rel} ({lcount} lines) ---")
        if signals:
            lines.append("  Signals: " + ", ".join(signals[:25]))
        if consts:
            lines.append("  Consts/Enums: " + " | ".join(consts[:15]))
        lines.append(f"  Funcs ({len(funcs)}): " + ", ".join(funcs[:45]) + (f" ...(+{len(funcs)-45})" if len(funcs)>45 else ""))

outp = os.path.join(OUT_DIR, "cbt_audit.txt")
with open(outp, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))
print(f"Wrote {len(lines)} lines to {outp}")
