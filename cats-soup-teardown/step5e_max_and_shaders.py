import struct, dnfile, zipfile, re

pe = dnfile.dnPE(r'C:\Users\mine\.gemini\antigravity\scratch\cats-soup-teardown\extracted\eg1_fixed.dll')
td_tbl = pe.net.mdtables.TypeDef
fld_tbl = pe.net.mdtables.Field
const_tbl = pe.net.mdtables.Constant
fconst = {}
for row in const_tbl:
    if row.Parent and row.Parent.table and row.Parent.table.name == 'Field':
        raw = row.Value.value
        t = row.Type
        if isinstance(raw, (bytes, bytearray)):
            if t == 0x08 and len(raw)==4: v = struct.unpack('<i', raw)[0]
            elif t == 0x0C and len(raw)==4: v = round(struct.unpack('<f', raw)[0], 5)
            elif t == 0x0D and len(raw)==8: v = round(struct.unpack('<d', raw)[0], 6)
            elif t == 0x0E: v = raw.decode('utf-16le', errors='replace')
            else: v = raw.hex()
        else: v = raw
        fconst[row.Parent.row_index] = v

for td in td_tbl:
    if str(td.TypeName) == 'MAX':
        print('=== CLASS MAX ===')
        for fl in td.FieldList:
            print(f'  {fl.row.Name} = {fconst.get(fl.row_index, "<cctor>")}')
        for ml in td.MethodList:
            if str(ml.row.Name) == '.cctor' and ml.row.Rva:
                off = pe.get_offset_from_rva(ml.row.Rva)
                raw = pe.__data__
                b0 = raw[off]
                sz = (b0>>2) if (b0&3)==2 else struct.unpack_from('<I',raw,off+4)[0]
                coff = (off+1) if (b0&3)==2 else off + (((raw[off+1]>>4)&0xF)*4)
                code = raw[coff:coff+sz]
                i = 0; last_val = None
                while i < len(code):
                    op = code[i]; i += 1
                    if 0x15 <= op <= 0x1E: last_val = op - 0x16
                    elif op == 0x1F: last_val = struct.unpack_from('<b', code, i)[0]; i += 1
                    elif op == 0x20: last_val = struct.unpack_from('<i', code, i)[0]; i += 4
                    elif op == 0x22: last_val = round(struct.unpack_from('<f', code, i)[0], 5); i += 4
                    elif op == 0x23: last_val = round(struct.unpack_from('<d', code, i)[0], 6); i += 8
                    elif op == 0x80:
                        tok = struct.unpack_from('<I', code, i)[0]; i += 4
                        rid = tok & 0xFFFFFF
                        print(f'  .cctor: {fld_tbl.rows[rid-1].Name} = {last_val}')
                    elif op in (0x28,0x6F,0x72,0x73,0x7B,0x7C,0x7D,0x7E,0x7F,0x8C,0x8D): i += 4
                    elif op in (0x0E,0x0F,0x10,0x11,0x12,0x13,0x2B,0x2C,0x2D,0x2E,0x2F,0x30,0x31,0x32,0x33): i += 1

# Also check PressLongButton_Coroutine nested state machine MoveNext constants (acceleration intervals!)
print('\n=== PressLongButton_Coroutine / Hold-to-Upgrade timing ===')
for td in td_tbl:
    tn = str(td.TypeName)
    if 'PressLongButton' in tn:
        print(f'Type: {tn}')
        for ml in td.MethodList or []:
            if str(ml.row.Name) == 'MoveNext' and ml.row.Rva:
                off = pe.get_offset_from_rva(ml.row.Rva)
                raw = pe.__data__
                b0 = raw[off]
                sz = (b0>>2) if (b0&3)==2 else struct.unpack_from('<I',raw,off+4)[0]
                coff = (off+1) if (b0&3)==2 else off + (((raw[off+1]>>4)&0xF)*4)
                code = raw[coff:coff+sz]
                i = 0; vals = []
                while i < len(code):
                    op = code[i]; i += 1
                    if op == 0x22 and i+4<=len(code): vals.append(round(struct.unpack_from('<f', code, i)[0], 5)); i += 4
                    elif op == 0x20 and i+4<=len(code): vals.append(struct.unpack_from('<i', code, i)[0]); i += 4
                    elif op == 0x1F and i+1<=len(code): vals.append(struct.unpack_from('<b', code, i)[0]); i += 1
                    elif op in (0x28,0x6F,0x72,0x73,0x7B,0x7C,0x7D,0x7E,0x7F,0x80,0x8C,0x8D,0x38,0x39,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F,0x40,0x41,0x42,0x43,0x44): i += 4
                    elif op in (0x0E,0x0F,0x10,0x11,0x12,0x13,0x2B,0x2C,0x2D,0x2E,0x2F,0x30,0x31,0x32,0x33,0x34,0x35,0x36,0x37): i += 1
                print('  Numeric constants:', vals)

# Check SpawnRoot shader field names in .cctor / string literals (already have field names, check US for shader names!)
print('\n=== SHADER NAMES IN EngineGame.dll USER STRINGS ===')
us = pe.net.user_strings
shaders = []
# Scan user strings blob directly for 'Shader' or 'Outline' or 'Toon' or 'Custom/' or 'UI/'
if us:
    raw_us = us.raw_data
    # Decode UTF-16LE entries
    pos = 1
    while pos < len(raw_us):
        b = raw_us[pos]
        if (b & 0x80) == 0:
            ln = b; pos += 1
        elif (b & 0xC0) == 0x80:
            ln = ((b & 0x3F) << 8) | raw_us[pos+1]; pos += 2
        else:
            ln = ((b & 0x1F) << 24) | (raw_us[pos+1] << 16) | (raw_us[pos+2] << 8) | raw_us[pos+3]; pos += 4
        if ln > 1 and pos + ln <= len(raw_us):
            try:
                s = raw_us[pos:pos+ln-1].decode('utf-16le', errors='ignore')
                if any(k in s for k in ('Custom/', 'Shader/', 'Hidden/', 'Unlit/', 'Toon', 'Outline', 'Water', 'Wave', 'Sprite', 'Sleek')):
                    if len(s) < 80 and '/' in s:
                        shaders.append(s)
            except Exception:
                pass
        pos += ln
for s in sorted(set(shaders))[:60]:
    print(' ', s)
