import os
import json
import dnfile

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
DLL_PATH = os.path.join(OUT_DIR, "extracted", "eg1_fixed.dll")

pe = dnfile.dnPE(DLL_PATH)
td_tbl = pe.net.mdtables.TypeDef
nc_tbl = pe.net.mdtables.NestedClass
const_tbl = pe.net.mdtables.Constant

# Build map nested_td_idx -> enclosing_td_idx
enclosing_of = {}
if nc_tbl:
    for row in nc_tbl:
        enclosing_of[row.NestedClass.row_index] = row.EnclosingClass.row_index

def get_full_name(td_idx):
    parts = []
    cur = td_idx
    seen = set()
    while cur and cur not in seen:
        seen.add(cur)
        td = td_tbl.rows[cur - 1]
        n = str(td.TypeName)
        ns = str(td.TypeNamespace) if td.TypeNamespace else ""
        parts.append((ns, n))
        cur = enclosing_of.get(cur)
    parts.reverse()
    ns = parts[0][0]
    name = "+".join(p[1] for p in parts)
    return f"{ns}.{name}" if ns else name

# Map field_row_index -> decoded constant value
field_consts = {}
if const_tbl:
    for row in const_tbl:
        if row.Parent and row.Parent.table and row.Parent.table.name == "Field":
            try:
                field_consts[row.Parent.row_index] = row.Value.value if hasattr(row.Value, 'value') else row.Value
            except Exception:
                pass

print(f"Loaded {len(field_consts)} field constants, {len(enclosing_of)} nested classes")

# 1. Dump ALL def* classes and key enums WITH exact integer values!
def_lines = []
# 2. Dump ALL Entity_*+Param nested table schemas!
entity_param_lines = []

for i in range(1, len(td_tbl) + 1):
    td = td_tbl.rows[i - 1]
    fname = get_full_name(i)
    if fname.startswith("def") or fname in ("InitKind", "AbilityKind", "AbilityTypeKind", "WorkKind", "FoodTypeKind", "FoodKind", "EquipTypeKind", "eThemeType", "eEnviSound", "eSFXSoundType", "eSoundType", "eObservatoryMenuType", "eMiniGameType", "eSubGameType", "eNpcType", "eUpgradeType", "UpgradeLevelType", "UpgradeRateType", "defWorkIndex", "defWorkType"):
        def_lines.append(f"\n=== {fname} ===")
        if td.FieldList:
            for fl in td.FieldList:
                fr = fl.row
                n = str(fr.Name)
                if n == "value__":
                    continue
                val = field_consts.get(fl.row_index, "<non-const>")
                def_lines.append(f"  {n} = {val}")

    if "+Param" in fname and fname.startswith("Entity_"):
        fields = []
        if td.FieldList:
            for fl in td.FieldList:
                fields.append(str(fl.row.Name))
        entity_param_lines.append(f"{fname} ({len(fields)} cols): " + ", ".join(fields))

with open(os.path.join(OUT_DIR, "exact_constants.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(def_lines))
with open(os.path.join(OUT_DIR, "entity_table_schemas.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(sorted(entity_param_lines)))

print(f"Wrote {len(def_lines)} lines to exact_constants.txt")
print(f"Wrote {len(entity_param_lines)} table schemas to entity_table_schemas.txt")
