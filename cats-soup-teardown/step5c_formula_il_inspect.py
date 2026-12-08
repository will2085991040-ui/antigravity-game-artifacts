import os
import struct
import dnfile

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
DLL_PATH = os.path.join(OUT_DIR, "extracted", "eg1_fixed.dll")

pe = dnfile.dnPE(DLL_PATH)
td_tbl = pe.net.mdtables.TypeDef
mr_tbl = pe.net.mdtables.MemberRef
md_tbl = pe.net.mdtables.MethodDef
fld_tbl = pe.net.mdtables.Field
tr_tbl = pe.net.mdtables.TypeRef
us_stream = pe.net.user_strings

# Helper: resolve token to human-readable name
def resolve_token(tok):
    tbl_id = (tok >> 24) & 0xFF
    rid = tok & 0xFFFFFF
    try:
        if tbl_id == 0x06 and 1 <= rid <= len(md_tbl): # MethodDef
            r = md_tbl.rows[rid - 1]
            return f"MethodDef:{r.Name}"
        elif tbl_id == 0x0A and 1 <= rid <= len(mr_tbl): # MemberRef
            r = mr_tbl.rows[rid - 1]
            cls = ""
            if r.Class and r.Class.row:
                cls = str(getattr(r.Class.row, "TypeName", getattr(r.Class.row, "Name", "")))
            return f"{cls}.{r.Name}"
        elif tbl_id == 0x04 and 1 <= rid <= len(fld_tbl): # Field
            r = fld_tbl.rows[rid - 1]
            return f"Field:{r.Name}"
        elif tbl_id == 0x70: # UserString
            s = us_stream.get_us(rid)
            return f"US:{repr(s.value if s else '')}"
    except Exception:
        pass
    return f"tok(0x{tok:08x})"

def dump_method_summary(class_name, method_names):
    lines = []
    for td in td_tbl:
        if str(td.TypeName) != class_name:
            continue
        lines.append(f"\n=== {td.TypeNamespace}.{td.TypeName} ===")
        if not td.MethodList:
            continue
        for ml in td.MethodList:
            mr = ml.row
            mn = str(mr.Name)
            if method_names is not None and mn not in method_names:
                continue
            rva = mr.Rva
            if rva == 0:
                continue
            off = pe.get_offset_from_rva(rva)
            if off is None:
                continue
            # Read IL header
            raw = pe.__data__
            b0 = raw[off]
            if (b0 & 0x3) == 0x2: # Tiny
                code_size = b0 >> 2
                code_off = off + 1
            elif (b0 & 0x3) == 0x3: # Fat
                hdr_size = ((raw[off+1] >> 4) & 0xF) * 4
                code_size = struct.unpack_from("<I", raw, off + 4)[0]
                code_off = off + hdr_size
            else:
                continue
            code = raw[code_off:code_off+code_size]
            # Minimal IL walker extracting constants & calls!
            i = 0
            nums = []
            calls = []
            fields = []
            while i < len(code):
                op = code[i]
                i += 1
                if op == 0xFE:
                    if i >= len(code): break
                    op2 = code[i]; i += 1
                    # 2-byte opcodes operand lengths
                    if op2 in (0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E): i += 2
                    elif op2 in (0x06, 0x07, 0x15, 0x16, 0x1C): i += 4
                    elif op2 == 0x12: i += 1
                    continue
                # 1-byte opcodes
                if 0x15 <= op <= 0x1E:
                    nums.append(op - 0x16)
                elif op == 0x1F: # ldc.i4.s
                    if i < len(code): nums.append(struct.unpack_from("<b", code, i)[0]); i += 1
                elif op == 0x20: # ldc.i4
                    if i + 4 <= len(code): nums.append(struct.unpack_from("<i", code, i)[0]); i += 4
                elif op == 0x21: # ldc.i8
                    if i + 8 <= len(code): nums.append(struct.unpack_from("<q", code, i)[0]); i += 8
                elif op == 0x22: # ldc.r4
                    if i + 4 <= len(code): nums.append(round(struct.unpack_from("<f", code, i)[0], 5)); i += 4
                elif op == 0x23: # ldc.r8
                    if i + 8 <= len(code): nums.append(round(struct.unpack_from("<d", code, i)[0], 6)); i += 8
                elif op in (0x28, 0x6F, 0x73): # call, callvirt, newobj
                    if i + 4 <= len(code):
                        tok = struct.unpack_from("<I", code, i)[0]; i += 4
                        calls.append(resolve_token(tok))
                elif op in (0x7B, 0x7C, 0x7D, 0x7E, 0x7F, 0x80): # ldfld/stfld/ldsfld/stsfld
                    if i + 4 <= len(code):
                        tok = struct.unpack_from("<I", code, i)[0]; i += 4
                        fields.append(resolve_token(tok))
                elif op == 0x72: # ldstr
                    if i + 4 <= len(code):
                        tok = struct.unpack_from("<I", code, i)[0]; i += 4
                        nums.append(resolve_token(tok))
                elif op in (0x0E, 0x0F, 0x10, 0x11, 0x12, 0x13, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F, 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0xDE):
                    i += 1
                elif op in (0x29, 0x38, 0x39, 0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x41, 0x42, 0x43, 0x44, 0x70, 0x71, 0x74, 0x75, 0x79, 0x81, 0x8C, 0x8D, 0x8F, 0xA3, 0xA4, 0xA5, 0xC2, 0xC6, 0xD0, 0xDD):
                    i += 4
                elif op == 0x45: # switch
                    if i + 4 <= len(code):
                        cnt = struct.unpack_from("<I", code, i)[0]; i += 4 + cnt * 4
            # Filter out tiny noise ints 0, 1 unless few
            interesting_nums = [x for x in nums if not (isinstance(x, int) and x in (0, 1))]
            lines.append(f"\n  METHOD {mn} (code={code_size}B):")
            if interesting_nums:
                lines.append(f"    Consts: {interesting_nums[:40]}")
            if fields:
                # unique preserving order
                uf = list(dict.fromkeys(fields))
                lines.append(f"    Fields: {', '.join(uf[:35])}")
            if calls:
                uc = list(dict.fromkeys(calls))
                lines.append(f"    Calls:  {', '.join(uc[:40])}")
    return lines

out_lines = []
# 1. Dump GameController class schema first!
for td in td_tbl:
    if str(td.TypeName) in ("GameController", "Controller", "CameraController", "ControlRoot", "WorkController"):
        out_lines.append(f"\n=== SCHEMA {td.TypeNamespace}.{td.TypeName} ===")
        if td.FieldList:
            out_lines.append("  Fields: " + ", ".join(str(fl.row.Name) for fl in td.FieldList))
        if td.MethodList:
            out_lines.append("  Methods: " + ", ".join(str(ml.row.Name) for ml in td.MethodList if not str(ml.row.Name).startswith(("get_","set_","."))))

# 2. Formula & economy IL analysis on DataManager & WorkData & GameManager
out_lines += dump_method_summary("DataManager", {
    "GetWorkGradeValue", "GetMaterialAmount", "GetEnergyAmount",
    "GetWorkBuildCost", "GetWorkUpgradeCost", "GetWorkUpgradeCorrectionCost",
    "GetFoodPrice", "GetFoodPriceFactor", "GetRecipeNeedEnergy",
    "RefreshAverageFoodPrice", "GetAverageGoldIncome", "GetAverageEnergyIncome",
    "GetOfflineGold", "GetOfflineEnergy", "GetOfflineTime",
    "GetJiniIncome", "GetBalloonIncome", "GetFrogEnergy", "GetScreenShotGold",
    "CalculateSpecialOrderReward", "AddNewFood", "SellFood",
    "UpdateAbilityAll", "AddUnitFactor", "GetAbilityValue",
    "CalculateUnitSkill", "GetUnitHeartInfo", "FuctionMaxValue",
    "GetMaxRecipe", "CanUpgradeLevel"
})

out_lines += dump_method_summary("WorkManager", {
    "CanUpgradeLevel", "UpgradeWork", "BeginUpgradeWorkPressLong"
})

out_lines += dump_method_summary("FoodManager", {
    "CalculateFoodPrice", "CalculateRecipeUpgradeLevel", "AddFoodData"
})

out_lines += dump_method_summary("GameManager", {
    "PressLongButton_Coroutine"
})

out_lines += dump_method_summary("UI_Stage", {
    "AddFoodIcon", "OnClickFoodIcon", "CheckMoleSell", "UpgradeNow", "CheckRecommendUpgrade"
})

out_lines += dump_method_summary("Spawn", {
    "Deliver", "DeliverCoroutine", "Impact_Cook", "Impact_Rest", "JudgeWeather", "TimeFlow", "CheckCatGiftOrPhoto", "ShowBalloon"
})

outp = os.path.join(OUT_DIR, "formula_and_loop_analysis.txt")
with open(outp, "w", encoding="utf-8") as f:
    f.write("\n".join(out_lines))
print(f"Wrote {len(out_lines)} lines to {outp}")
