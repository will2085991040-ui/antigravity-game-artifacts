import os
import sys
import json
from collections import defaultdict
import dnfile

OUT_DIR = r"C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown"
EXT_DIR = os.path.join(OUT_DIR, "extracted")
DUMP_DIR = os.path.join(OUT_DIR, "clr_dump")
os.makedirs(DUMP_DIR, exist_ok=True)

def parse_dll(dll_path, label):
    print(f"\n=== Parsing {label} ({os.path.basename(dll_path)}, {os.path.getsize(dll_path)} B) ===")
    pe = dnfile.dnPE(dll_path)
    if not pe.net or not pe.net.mdtables:
        print("  Not a valid .NET metadata assembly!")
        return

    asm_tbl = pe.net.mdtables.Assembly
    if asm_tbl and len(asm_tbl) > 0:
        asm_name = str(asm_tbl[0].Name)
        print(f"  Assembly Name: {asm_name} v{asm_tbl[0].MajorVersion}.{asm_tbl[0].MinorVersion}.{asm_tbl[0].BuildNumber}.{asm_tbl[0].RevisionNumber}")
    else:
        asm_name = label

    typedefs = pe.net.mdtables.TypeDef
    constants = pe.net.mdtables.Constant
    # Build map from parent Field row_index -> constant value
    field_consts = {}
    if constants:
        for c in constants:
            parent = c.Parent
            if parent and parent.table and parent.table.name == "Field":
                val = c.Value
                if val is not None:
                    # decode bytes based on c.Type
                    try:
                        raw = bytes(val)
                        t = c.Type
                        import struct
                        if t == 0x08 and len(raw) == 4: # I4
                            v = struct.unpack("<i", raw)[0]
                        elif t == 0x09 and len(raw) == 4: # U4
                            v = struct.unpack("<I", raw)[0]
                        elif t == 0x06 and len(raw) == 2: # I2
                            v = struct.unpack("<h", raw)[0]
                        elif t == 0x04 and len(raw) == 1: # I1
                            v = struct.unpack("<b", raw)[0]
                        elif t == 0x05 and len(raw) == 1: # U1
                            v = struct.unpack("<B", raw)[0]
                        elif t == 0x0A and len(raw) == 8: # I8
                            v = struct.unpack("<q", raw)[0]
                        elif t == 0x0C and len(raw) == 4: # R4
                            v = round(struct.unpack("<f", raw)[0], 6)
                        elif t == 0x0D and len(raw) == 8: # R8
                            v = round(struct.unpack("<d", raw)[0], 6)
                        elif t == 0x0E: # String (UTF-16LE)
                            v = raw.decode("utf-16le", errors="replace")
                        elif t == 0x02 and len(raw) == 1: # Bool
                            v = bool(raw[0])
                        else:
                            v = raw.hex()
                        field_consts[parent.row_index] = v
                    except Exception:
                        pass

    ns_counts = defaultdict(int)
    types_out = []
    if not typedefs:
        print("  No TypeDef table")
        return

    print(f"  Total TypeDefs: {len(typedefs)}")
    for td in typedefs:
        ns = str(td.TypeNamespace) if td.TypeNamespace else ""
        name = str(td.TypeName) if td.TypeName else ""
        if name == "<Module>" or name.startswith("<PrivateImplementationDetails>") or name.startswith("<>c") or name.startswith("<") and ">d__" in name:
            continue
        ns_counts[ns or "<global>"] += 1

        # Base type
        base_name = ""
        if td.Extends and td.Extends.row:
            br = td.Extends.row
            bns = getattr(br, "TypeNamespace", "") or ""
            bn = getattr(br, "TypeName", "") or ""
            base_name = f"{bns}.{bn}" if bns else str(bn)

        is_enum = base_name == "System.Enum"
        is_struct = base_name == "System.ValueType"
        kind = "enum" if is_enum else ("struct" if is_struct else "class")

        fields = []
        if td.FieldList:
            for fl in td.FieldList:
                fr = fl.row
                fname = str(fr.Name) if fr.Name else ""
                if fname == "value__" and is_enum:
                    continue
                if fname.startswith("<") and ">k__BackingField" in fname:
                    fname = fname[1:fname.index(">k__BackingField")] + " [prop]"
                fval = field_consts.get(fl.row_index, None)
                if fval is not None:
                    fields.append(f"{fname}={repr(fval)}")
                else:
                    fields.append(fname)

        methods = []
        if td.MethodList:
            for ml in td.MethodList:
                mr = ml.row
                mname = str(mr.Name) if mr.Name else ""
                if mname in (".ctor", ".cctor") or mname.startswith("get_") or mname.startswith("set_") or mname.startswith("<"):
                    continue
                params = []
                if mr.ParamList:
                    for pl in mr.ParamList:
                        pr = pl.row
                        if pr.Sequence > 0 and pr.Name:
                            params.append(str(pr.Name))
                methods.append(f"{mname}({', '.join(params)})")

        types_out.append({
            "ns": ns,
            "name": name,
            "kind": kind,
            "base": base_name,
            "fields": fields,
            "methods": methods,
        })

    print("  Top namespaces:")
    for k, v in sorted(ns_counts.items(), key=lambda x: -x[1])[:30]:
        print(f"    {k}: {v}")

    safe_asm = "".join(c if c.isalnum() or c in "._-" else "_" for c in asm_name)
    out_json = os.path.join(DUMP_DIR, f"{label}_{safe_asm}.json")
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump({"assembly": asm_name, "types": types_out}, f, ensure_ascii=False, indent=1)
    print(f"  Wrote {len(types_out)} types to {out_json}")

# Fix header XOR(0xF3) mask on eg1.bin:
# 1) 0x77..0x86 (16 bytes covering PE signature & COFF header)
# 2) 0x217..0x24f stride 3 (covering IMAGE_COR20_HEADER MetaDataSize & zero-padded fields)
eg1_raw = bytearray(open(os.path.join(EXT_DIR, "eg1.bin"), "rb").read())
for i in range(0x77, 0x87):
    eg1_raw[i] ^= 0xF3
for i in range(0x217, 0x250, 3):
    eg1_raw[i] ^= 0xF3
eg1_fixed = os.path.join(EXT_DIR, "eg1_fixed.dll")
with open(eg1_fixed, "wb") as f:
    f.write(eg1_raw)

# Parse eg1_fixed.dll
parse_dll(eg1_fixed, "eg1")

# Parse tp1_dlls
tp1_dir = os.path.join(EXT_DIR, "tp1_dlls")
if os.path.isdir(tp1_dir):
    for fn in sorted(os.listdir(tp1_dir)):
        if fn.endswith(".dll"):
            parse_dll(os.path.join(tp1_dir, fn), fn[:-4])
