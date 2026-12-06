"""Load the real QuestieDB (baked TOC-metadata mode) into a lupa Lua state."""
import base64, os, struct, zlib

def cbor_decode(b):
    pos = 0
    def read(n):
        nonlocal pos
        v = b[pos:pos + n]; pos += n; return v
    def arg(ai):
        if ai < 24: return ai
        if ai == 24: return read(1)[0]
        if ai == 25: return struct.unpack(">H", read(2))[0]
        if ai == 26: return struct.unpack(">I", read(4))[0]
        if ai == 27: return struct.unpack(">Q", read(8))[0]
        if ai == 31: return None
        raise ValueError("cbor ai %d" % ai)
    def item():
        nonlocal pos
        ib = read(1)[0]; mt, ai = ib >> 5, ib & 31
        if mt == 0: return arg(ai)
        if mt == 1: return -1 - arg(ai)
        if mt in (2, 3):
            n = arg(ai)
            if n is None:
                parts = []
                while b[pos] != 0xff: parts.append(item())
                pos += 1
                return (b"" if mt == 2 else "").join(parts)
            v = read(n)
            return v if mt == 2 else v.decode("utf-8", "replace")
        if mt == 4:
            n = arg(ai)
            if n is None:
                out = []
                while b[pos] != 0xff: out.append(item())
                pos += 1
                return out
            return [item() for _ in range(n)]
        if mt == 5:
            n = arg(ai); out = {}
            if n is None:
                while b[pos] != 0xff: k = item(); out[k] = item()
                pos += 1
                return out
            for _ in range(n): k = item(); out[k] = item()
            return out
        if mt == 6: arg(ai); return item()
        if mt == 7:
            if ai == 20: return False
            if ai == 21: return True
            if ai in (22, 23): return None
            if ai == 25:
                h = struct.unpack(">e", read(2))[0]; return h
            if ai == 26: return struct.unpack(">f", read(4))[0]
            if ai == 27: return struct.unpack(">d", read(8))[0]
            return None
    return item()

def to_lua(lua, v, new_table):
    if isinstance(v, list):
        t = new_table()
        for i, x in enumerate(v):
            if x is not None: t[i + 1] = to_lua(lua, x, new_table)
        return t
    if isinstance(v, dict):
        t = new_table()
        for k, x in v.items():
            if x is not None: t[to_lua(lua, k, new_table) if isinstance(k, (list, dict)) else k] = to_lua(lua, x, new_table)
        return t
    if isinstance(v, bytes):
        return v.decode("latin-1")
    return v

def load(lua, qdb_dir, read):
    meta, files = {}, []
    toc = [f for f in os.listdir(qdb_dir) if f.endswith(".toc")][0]
    for line in open(os.path.join(qdb_dir, toc), encoding="utf-8", errors="replace"):
        line = line.rstrip("\r\n")
        if line.startswith("## "):
            k, _, v = line[3:].partition(":")
            meta[k.strip()] = v.strip()
        elif line.strip() and not line.startswith("#"):
            files.append(line.strip())
    blobs = {}
    new_table = lua.eval("function() return {} end")
    def b64(s):
        key = "B#%d" % len(blobs); blobs[key] = base64.b64decode(s); return key
    def decompress(key, method=None):
        raw = blobs[key]
        for wbits in (15, -15, 31):
            try:
                out = zlib.decompress(raw, wbits); break
            except zlib.error:
                out = None
        k2 = "B#%d" % len(blobs); blobs[k2] = out; return k2
    def cbor(key):
        return to_lua(lua, cbor_decode(blobs[key]), new_table)
    g = lua.globals()
    g.PYMETA = lambda addon, key: meta.get(key)
    g.PYB64, g.PYZ, g.PYCBOR = b64, decompress, cbor
    lua.execute("""
      C_AddOns = C_AddOns or {}
      C_AddOns.GetAddOnMetadata = function(a, k) return PYMETA(a, k) end
      GetAddOnMetadata = C_AddOns.GetAddOnMetadata
      C_EncodingUtil = { DecodeBase64 = function(s) return PYB64(s) end,
                         DecompressString = function(s, m) return PYZ(s, m) end,
                         DeserializeCBOR = function(s) return PYCBOR(s) end }
      QDBNS = {}
      UnitClassBase = UnitClassBase or function() return "WARRIOR", 1 end
      UnitRace = UnitRace or function() return "Human", "Human", 1 end
      UnitFactionGroup = UnitFactionGroup or function() return "Alliance" end
    """)
    loader = lua.eval("function(src, name) local f, e = loadstring(src, name); if not f then error(e) end; return f('QuestieDB', QDBNS) end")
    for f in files:
        loader(read(os.path.join(qdb_dir, *f.split("\\"))), "@" + f)
    return meta
