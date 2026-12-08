import os
import json
import struct
import dnfile

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
JSON_PATH = os.path.join(OUT_DIR, "clr_dump", "eg1_EngineGame.json")
DLL_PATH = os.path.join(OUT_DIR, "extracted", "eg1_fixed.dll")

# 1. Decode BALANCE constants and static fields from dnfile!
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
                try:
                    if t == 0x08 and len(raw) == 4:
                        v = struct.unpack("<i", raw)[0]
                    elif t == 0x09 and len(raw) == 4:
                        v = struct.unpack("<I", raw)[0]
                    elif t == 0x0A and len(raw) == 8:
                        v = struct.unpack("<q", raw)[0]
                    elif t == 0x0B and len(raw) == 8:
                        v = struct.unpack("<Q", raw)[0]
                    elif t == 0x0C and len(raw) == 4:
                        v = round(struct.unpack("<f", raw)[0], 6)
                    elif t == 0x0D and len(raw) == 8:
                        v = round(struct.unpack("<d", raw)[0], 6)
                    elif t == 0x02 and len(raw) == 1:
                        v = bool(raw[0])
                    elif t == 0x0E:
                        v = raw.decode("utf-16le", errors="replace")
                    else:
                        v = raw.hex()
                except Exception:
                    v = repr(raw)
            else:
                v = raw
            field_consts[row.Parent.row_index] = v

def dump_exact_class(class_names, out_name):
    lines = []
    for td in td_tbl:
        n = str(td.TypeName)
        ns = str(td.TypeNamespace) if td.TypeNamespace else ""
        full = f"{ns}.{n}" if ns else n
        if n in class_names or full in class_names:
            lines.append(f"\n{'='*70}\nCLASS {full}\n{'='*70}")
            if td.FieldList:
                lines.append(f"--- Fields ({len(td.FieldList)}) ---")
                for fl in td.FieldList:
                    fn = str(fl.row.Name)
                    if fn in ("value__",) or ">k__BackingField" in fn:
                        fn = fn.replace("<", "").replace(">k__BackingField", " [prop]")
                    if fl.row_index in field_consts:
                        lines.append(f"  {fn} = {repr(field_consts[fl.row_index])}")
                    else:
                        lines.append(f"  {fn}")
            if td.MethodList:
                mlist = []
                for ml in td.MethodList:
                    mn = str(ml.row.Name)
                    if mn in (".ctor", ".cctor") or mn.startswith(("get_", "set_", "<")):
                        continue
                    params = []
                    if ml.row.ParamList:
                        for pl in ml.row.ParamList:
                            if pl.row.Sequence > 0 and pl.row.Name:
                                params.append(str(pl.row.Name))
                    mlist.append(f"{mn}({', '.join(params)})")
                lines.append(f"--- Methods ({len(mlist)}) ---")
                for m in mlist:
                    lines.append(f"  {m}")
    outp = os.path.join(OUT_DIR, out_name)
    with open(outp, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"Wrote {len(lines)} lines -> {out_name}")

dump_exact_class({"BALANCE", "GameData", "defWorkIndex", "defWorkType", "InitKind"}, "motherlode_01_balance_gamedata.txt")
dump_exact_class({"DataManager"}, "motherlode_02_datamanager.txt")
dump_exact_class({"Spawn", "SpawnRoot", "UnitFactory", "Pet", "Pet_Ground", "CnS.GameMapManager"}, "motherlode_03_spawn_world_ai.txt")
dump_exact_class({"UI_Stage", "UI_MainRoot", "UI_QuickMenu", "UI_MoveMode", "UI_Offline", "UI_BuffInfo", "UI_Bonus", "UI_FrogGift", "UI_SpecialOrder", "UI_Theme", "UI_MusicPlayer"}, "motherlode_04_ui_stage_hud.txt")
dump_exact_class({"UI_Fishpond", "UI_Fishing", "UI_Aquarium", "UI_Crane", "UI_Observatory", "UI_KittyHome", "UI_TravelAlbum", "UI_TradeShop", "UI_BasketBall", "UI_Telescope", "UI_CatPlay", "UI_Gacha", "UI_FurnitureShop", "UI_FittingRoom", "UI_Collection", "UI_Quest", "UI_Screenshot", "Tower_Manager", "Tower_Control", "Tower_Stage", "Tower_Units", "UI_Tower"}, "motherlode_05_function_facilities.txt")
