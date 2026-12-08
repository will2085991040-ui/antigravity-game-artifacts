import os
import struct
import dnfile

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
DLL_PATH = os.path.join(OUT_DIR, "extracted", "eg1_fixed.dll")

pe = dnfile.dnPE(DLL_PATH)
td_tbl = pe.net.mdtables.TypeDef
const_tbl = pe.net.mdtables.Constant

field_consts = {}
if const_tbl:
    for row in const_tbl:
        if row.Parent and row.Parent.table and row.Parent.table.name == "Field":
            raw = row.Value.value if hasattr(row.Value, 'value') else row.Value
            t = row.Type
            if isinstance(raw, (bytes, bytearray)):
                if t == 0x08 and len(raw) == 4: v = struct.unpack("<i", raw)[0]
                elif t == 0x0C and len(raw) == 4: v = round(struct.unpack("<f", raw)[0], 5)
                elif t == 0x0D and len(raw) == 8: v = round(struct.unpack("<d", raw)[0], 6)
                elif t == 0x0E: v = raw.decode("utf-16le", errors="replace")
                else: v = raw.hex()
            else:
                v = raw
            field_consts[row.Parent.row_index] = v

# 1. Find where BUILDLV, RECIPELV, MAX*, LIMIT*, etc. are defined!
print("=== KEY LIMIT CONSTANTS ===")
for td in td_tbl:
    if not td.FieldList:
        continue
    tname = f"{td.TypeNamespace}.{td.TypeName}" if td.TypeNamespace else str(td.TypeName)
    for fl in td.FieldList:
        fn = str(fl.row.Name)
        if fn in ("BUILDLV", "RECIPELV", "MAX_WORK_LV", "MAX_RECIPE_LV", "MAXFOOD", "MAX_FOOD", "FOOD_MAX", "MAX_CAT", "MAX_UNIT") or ("BUILDLV" in fn or "RECIPELV" in fn or "MAX_LEVEL" in fn or "LIMIT" in fn.upper() and tname in ("BALANCE", "DataManager", "GameManager", "UI_Stage", "Spawn", "DEFINE", "Define", "GameConst", "Const", "Global")):
            val = field_consts.get(fl.row_index, "<non-const>")
            print(f"  {tname}.{fn} = {val}")

# 2. Check classes named *Define*, *Const*, *Control*, *Cam*
print("\n=== DEFINE / CONST / CAMERA / CONTROL CLASSES ===")
for td in td_tbl:
    ns = str(td.TypeNamespace) if td.TypeNamespace else ""
    n = str(td.TypeName)
    if ns.startswith(("Cysharp", "DG.", "Shapes", "EnhancedUI", "ScratchCard", "SleekRender", "System", "UnityEngine")):
        continue
    if n in ("DEFINE", "Define", "Const", "GameConst", "GameControl", "Control", "Controller", "CamControl", "CameraControl", "StageControl", "MainControl", "PressLongButton") or "GameControl" in n or n.endswith("Controller"):
        fc = len(td.FieldList) if td.FieldList else 0
        mc = len(td.MethodList) if td.MethodList else 0
        print(f"\n[{ns}.{n}] F:{fc} M:{mc}")
        if td.FieldList:
            flist = []
            for fl in td.FieldList:
                fn = str(fl.row.Name)
                if fl.row_index in field_consts:
                    flist.append(f"{fn}={field_consts[fl.row_index]!r}")
                else:
                    flist.append(fn)
            print("  Fields:", ", ".join(flist[:60]))
        if td.MethodList:
            mlist = [str(ml.row.Name) for ml in td.MethodList if not str(ml.row.Name).startswith(("get_", "set_", ".", "<"))]
            print("  Methods:", ", ".join(mlist[:60]))

# 3. Inspect Spawn.gameController field signature or search all MonoBehaviours with pinch/zoom/pan/drag
print("\n=== CAMERA / PINCH / ZOOM CLASSES ===")
for td in td_tbl:
    ns = str(td.TypeNamespace) if td.TypeNamespace else ""
    n = str(td.TypeName)
    if ns.startswith(("Cysharp", "DG.", "Shapes", "EnhancedUI", "ScratchCard", "SleekRender", "System", "UnityEngine")):
        continue
    if not td.MethodList:
        continue
    mnames = [str(ml.row.Name) for ml in td.MethodList]
    fnames = [str(fl.row.Name) for fl in td.FieldList] if td.FieldList else []
    joined = " ".join(mnames + fnames).lower()
    if ("pinch" in joined or ("zoom" in joined and "cam" in joined)) and not n.startswith(("UI_Aquarium", "UI_MoveMode")):
        print(f"\n[{ns}.{n}] F:{len(fnames)} M:{len(mnames)}")
        print("  F:", ", ".join(fnames[:45]))
        print("  M:", ", ".join([m for m in mnames if not m.startswith(("get_","set_",".","<"))][:45]))
