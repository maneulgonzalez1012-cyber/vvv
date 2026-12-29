#!/usr/bin/env python3
"""
vvv analyzer — lee un volcado de memoria o un binario y busca cosas utiles.

Modos de entrada:
  1) Carpeta de dump  -> index.json + modules.bin + regions.bin
  2) Binario suelto   -> .exe/.dll (PE) o cualquier otro (ELF/raw)

Salida: offsets, VAs, strings y hits de patrones, con el mapa file-offset -> VA
para que puedas abrir el resultado en IDA/Ghidra y saltar al simbolo.

Uso:
  analyze_dump.py <carpeta-de-dump|archivo> [opciones]
    --pe-info              cabeceras PE/ELF: secciones, exports, imports
    --strings [REGEX]      extrae strings ASCII/UTF-16 (min 6 chars)
    --grep REGEX           filtra los strings por regex
    --aob "48 8B 05 ?? ?? 48 85"   busca patron hex con wildcards ?? y ??
    --find-lua             bateria de firmas de Luau / Roblox
    --min-str N            longitud minima de string (default 6)
    --export FILE          exporta los strings a un txt
    --json                 salida en JSON
"""

import argparse
import json
import mmap
import os
import re
import struct
import sys

MIN_STR_DEFAULT = 6
CHUNK = 8 << 20
OVERLAP = 4096


# --------------------------------------------------------------------------- utils
def human(n):
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or unit == "TB":
            return f"{n:.1f}{unit}" if unit != "B" else f"{int(n)}B"
        n /= 1024.0
    return f"{n}"


def parse_aob(pattern: str) -> bytes:
    """'48 8B 05 ?? ?? 48' -> bytes con wildcards 0x00 marcados aparte."""
    toks = pattern.replace(",", " ").split()
    out = bytearray()
    wild = bytearray()
    for t in toks:
        t = t.strip()
        if not t:
            continue
        if t.startswith("?"):
            out.append(0)
            wild.append(1)
        else:
            out.append(int(t, 16))
            wild.append(0)
    return bytes(out), bytes(wild)


def scan_aob(path, pattern: bytes, wild: bytes, chunk=8 << 20):
    """Busca un patron hex (con wildcards) sobre un archivo, en chunks.

    No usamos mmap.find(sub, start): en CPython eso peta cuando start cae
    cerca del final del mapa. Vamos por chunks de bytes.find, que es seguro
    y aguanta archivos de varios GB con memoria constante.
    """
    n = len(pattern)
    hits = []
    if n == 0:
        return hits

    # ancla: la racha de bytes fijos mas larga
    best_start, best_len, cur_start, cur_len = 0, 0, 0, 0
    for i in range(n):
        if not wild[i]:
            if cur_len == 0:
                cur_start = i
            cur_len += 1
            if cur_len > best_len:
                best_len, best_start = cur_len, cur_start
        else:
            cur_len = 0
    anchor = pattern[best_start:best_start + best_len]

    with open(path, "rb") as f:
        buf = b""
        bufbase = 0
        while True:
            data = f.read(chunk)
            if not data:
                break
            buf = buf + data
            pos = 0
            while True:
                idx = buf.find(anchor, pos)
                if idx < 0:
                    break
                cand = bufbase + idx - best_start
                if 0 <= cand and cand + n <= bufbase + len(buf):
                    ok = True
                    for i in range(n):
                        if wild[i]:
                            continue
                        if buf[cand - bufbase + i] != pattern[i]:
                            ok = False
                            break
                    if ok:
                        hits.append(cand)
                pos = idx + 1
            keep = min(len(buf), n + best_len + 64)
            bufbase += len(buf) - keep
            buf = buf[-keep:]
    return sorted(set(hits))


def extract_strings(mm, min_len=MIN_STR_DEFAULT):
    """Strings ASCII (>= min_len) con su offset."""
    out = []
    ascii_re = re.compile(rb"[\x20-\x7e]{%d,}" % min_len)
    for m in ascii_re.finditer(mm):
        out.append((m.start(), m.group().decode("ascii", "replace")))
    return out


def extract_wide_strings(mm, min_len=MIN_STR_DEFAULT):
    """Strings UTF-16LE (>= min_len chars)."""
    out = []
    pat = re.compile(rb"(?:[\x20-\x7e]\x00){%d,}" % min_len)
    for m in pat.finditer(mm):
        try:
            out.append((m.start(), m.group().decode("utf-16-le")))
        except Exception:
            pass
    return out


# --------------------------------------------------------------------------- PE
class PEInfo:
    def __init__(self, path):
        self.path = path
        self.image_base = 0
        self.sections = []  # (name, va, vsize, raw_off, raw_size, flags)
        self.exports = []   # (name, rva)
        self.imports = []   # (dll, [names])

    def file_to_va(self, off):
        for name, va, vsize, raw_off, raw_size, _f in self.sections:
            if raw_off <= off < raw_off + raw_size:
                return self.image_base + va + (off - raw_off)
        return None

    def va_to_file(self, va):
        # acepta RVA relativo o VA absoluto (image base incluida)
        rel = va - self.image_base if (self.image_base and va >= self.image_base) else va
        for name, sva, vsize, raw_off, raw_size, _f in self.sections:
            if sva <= rel < sva + max(vsize, raw_size):
                return raw_off + (rel - sva)
        return None

    def section_of(self, off):
        for s in self.sections:
            if s[3] <= off < s[3] + s[4]:
                return s
        return None


def parse_pe(data: bytes) -> PEInfo:
    pe = PEInfo("")
    if data[:2] != b"MZ":
        return pe
    e_lfanew = struct.unpack_from("<I", data, 0x3C)[0]
    if data[e_lfanew:e_lfanew + 4] != b"PE\0\0":
        return pe
    coff = e_lfanew + 4
    machine, nsections = struct.unpack_from("<HH", data, coff)
    opt_size = struct.unpack_from("<H", data, coff + 16)[0]
    opt = coff + 20
    magic = struct.unpack_from("<H", data, opt)[0]
    pe64 = magic == 0x20B
    if pe64:
        pe.image_base = struct.unpack_from("<Q", data, opt + 24)[0]
        num_dirs = struct.unpack_from("<I", data, opt + 108)[0]
        dirs_off = opt + 112
    else:
        pe.image_base = struct.unpack_from("<I", data, opt + 28)[0]
        num_dirs = struct.unpack_from("<I", data, opt + 92)[0]
        dirs_off = opt + 96

    sec_off = opt + opt_size
    for i in range(nsections):
        o = sec_off + i * 40
        if o + 40 > len(data):
            break
        name = data[o:o + 8].rstrip(b"\0").decode("latin1")
        vsize, va, raw_size, raw_off = struct.unpack_from("<IIII", data, o + 8)
        flags = struct.unpack_from("<I", data, o + 36)[0]
        pe.sections.append((name, va, vsize, raw_off, raw_size, flags))

    def rva_dir(idx):
        if num_dirs <= idx:
            return None
        rva, size = struct.unpack_from("<II", data, dirs_off + idx * 8)
        return (rva, size)

    # exports
    ed = rva_dir(0)
    if ed and ed[0]:
        eo = pe.va_to_file(ed[0])
        if eo:
            num_funcs = struct.unpack_from("<I", data, eo + 20)[0]
            num_names = struct.unpack_from("<I", data, eo + 24)[0]
            addr_rva = struct.unpack_from("<I", data, eo + 28)[0]
            names_rva = struct.unpack_from("<I", data, eo + 32)[0]
            names_off = pe.va_to_file(names_rva)
            addr_off = pe.va_to_file(addr_rva)
            if names_off and addr_off:
                for i in range(min(num_names, 20000)):
                    no = struct.unpack_from("<I", data, names_off + i * 4)[0]
                    fo = pe.va_to_file(no)
                    if fo is None:
                        continue
                    end = data.find(b"\0", fo, fo + 512)
                    nm = data[fo:end].decode("latin1")
                    ordinal = struct.unpack_from("<H", data, addr_off + i * 4)[0]
                    pe.exports.append((nm, ordinal))
    # imports
    idir = rva_dir(1)
    if idir and idir[0]:
        io = pe.va_to_file(idir[0])
        idx = 0
        while io and idx < 2048:
            desc = io + idx * 20
            if desc + 20 > len(data):
                break
            name_rva, _ts, _fc, _nrva, first_thunk = struct.unpack_from("<IIIII", data, desc)
            if name_rva == 0 and first_thunk == 0:
                break
            no = pe.va_to_file(name_rva)
            dll = data[no:data.find(b"\0", no)].decode("latin1") if no else "?"
            names = []
            thunk = first_thunk
            while thunk:
                to = pe.va_to_file(thunk)
                if to is None:
                    break
                if pe64:
                    val = struct.unpack_from("<Q", data, to)[0]
                    ordinal_flag = 1 << 63
                    step = 8
                else:
                    val = struct.unpack_from("<I", data, to)[0]
                    ordinal_flag = 1 << 31
                    step = 4
                if val == 0:
                    break
                if val & ordinal_flag:
                    names.append(f"#{val & 0xffff}")
                else:
                    ho = pe.va_to_file(val & 0x7fffffff)
                    if ho:
                        end = data.find(b"\0", ho + 2, ho + 512)
                        names.append(data[ho + 2:end].decode("latin1"))
                thunk += step
            pe.imports.append((dll, names[:4000]))
            idx += 1
    return pe


class ELFInfo:
    def __init__(self):
        self.image_base = 0
        self.sections = []
        self.build_id = None

    def file_to_va(self, off):
        for name, va, size, raw_off, _fl in self.sections:
            if raw_off <= off < raw_off + size:
                return va + (off - raw_off)
        return None

    def va_to_file(self, va):
        rel = va - self.image_base if (self.image_base and va >= self.image_base) else va
        for name, sva, size, raw_off, _fl in self.sections:
            if sva <= rel < sva + size:
                return raw_off + (rel - sva)
        return None


def parse_elf(data: bytes) -> ELFInfo:
    el = ELFInfo()
    if data[:4] != b"\x7fELF":
        return el
    is64 = data[4] == 2
    if is64:
        e_shoff = struct.unpack_from("<Q", data, 0x28)[0]
        e_shentsize = struct.unpack_from("<H", data, 0x3A)[0]
        e_shnum = struct.unpack_from("<H", data, 0x3C)[0]
        e_shstrndx = struct.unpack_from("<H", data, 0x3E)[0]
    else:
        e_shoff = struct.unpack_from("<I", data, 0x20)[0]
        e_shentsize = struct.unpack_from("<H", data, 0x2E)[0]
        e_shnum = struct.unpack_from("<H", data, 0x30)[0]
        e_shstrndx = struct.unpack_from("<H", data, 0x32)[0]
    if e_shnum == 0 or e_shoff == 0:
        return el
    strtab_off = None
    secs = []
    for i in range(e_shnum):
        o = e_shoff + i * e_shentsize
        if o + e_shentsize > len(data):
            break
        if is64:
            name, stype, flags, addr, offset, size = struct.unpack_from("<IIQQQQ", data, o)
        else:
            name, stype, flags, addr, offset, size = struct.unpack_from("<IIIIII", data, o)
        secs.append((name, stype, flags, addr, offset, size))
        if i == e_shstrndx:
            strtab_off = offset
    if strtab_off is None:
        return el
    for name, stype, flags, addr, offset, size in secs:
        no = strtab_off + name
        end = data.find(b"\0", no)
        nm = data[no:end].decode("latin1")
        if nm == ".text" or stype == 1:
            el.sections.append((nm, addr, size, offset, flags))
    return el


# --------------------------------------------------------------------------- target
class Target:
    """Normaliza: carpeta de dump o archivo suelto -> blobs escaneables + mapa offset->VA."""

    def __init__(self, path):
        self.path = path
        self.kind = "file"
        self.index = None
        self.modules = []
        self.regions = []
        self.pe = None
        self.elf = None
        self.blobs = []  # (label, path, mmap, size, filehandle)

    def open(self):
        if os.path.isdir(self.path):
            idx_path = os.path.join(self.path, "index.json")
            if not os.path.exists(idx_path):
                raise SystemExit(f"no encuentro index.json en {self.path}")
            with open(idx_path) as fh:
                self.index = json.load(fh)
            self.kind = "dump"
            self.modules = self.index.get("modules", [])
            self.regions = self.index.get("regions", [])
            files = self.index.get("files", {})
            mname = files.get("modules", "modules.bin")
            rname = files.get("regions", "regions.bin")
            mpath = os.path.join(self.path, mname)
            rpath = os.path.join(self.path, rname)
            if os.path.exists(mpath) and os.path.getsize(mpath) > 0:
                self.blobs.append(("modules", mpath) + self._mm(mpath))
            if os.path.exists(rpath) and os.path.getsize(rpath) > 0:
                self.blobs.append(("regions", rpath) + self._mm(rpath))
            if not self.blobs:
                raise SystemExit("el dump no tiene binarios que analizar")
        else:
            self.kind = "file"
            self.blobs.append(("file", self.path) + self._mm(self.path))
            with open(self.path, "rb") as fh:
                head = fh.read(0x200000)
            if head[:2] == b"MZ":
                self.pe = parse_pe(head)
                self.kind = "pe"
            elif head[:4] == b"\x7fELF":
                self.elf = parse_elf(head)
                self.kind = "elf"
        return self

    @staticmethod
    def _mm(path):
        f = open(path, "rb")
        size = os.path.getsize(path)
        mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) if size else b""
        return (mm, size, f)

    # ---- mapping helpers
    def offset_to_va(self, blob_label, offset):
        if self.kind == "file":
            if self.pe:
                return self.pe.file_to_va(offset)
            if self.elf:
                return self.elf.file_to_va(offset)
            return None
        if blob_label == "modules":
            for m in self.modules:
                if m["offset"] <= offset < m["offset"] + m["size"]:
                    return m["base"] + (offset - m["offset"])
            return None
        for r in self.regions:
            if r.get("dumped") and r["offset"] <= offset < r["offset"] + r["size"]:
                return r["start"] + (offset - r["offset"])
        return None


    def describe_va(self, va):
        if va is None:
            return ""
        if self.kind == "file":
            if self.pe:
                for name, sva, vsize, raw_off, raw_size, _f in self.pe.sections:
                    if sva <= va < sva + max(vsize, raw_size):
                        return f"{name}+0x{va - sva:x}"
            return ""
        for m in self.modules:
            if m["base"] <= va < m["base"] + m["size"]:
                return f"{m['name']}+0x{va - m['base']:x}"
        return ""

    def module_of_offset(self, offset, which):
        if self.kind != "dump":
            return None
        if which == "modules":
            for m in self.modules:
                if m["offset"] <= offset < m["offset"] + m["size"]:
                    return m
            return None
        for r in self.regions:
            if r.get("dumped") and r["offset"] <= offset < r["offset"] + r["size"]:
                return r
        return None


# --------------------------------------------------------------------------- firmas
LUA_SIGNATURES = [
    "luau_compile", "luau_load", "luau_execute", "luau_resume", "luau_",
    "lua_State", "luaL_newstate", "luaD_call", "lua_pcall", "lua_getinfo",
    "luau_callhook", "luau_setmetatable", "lua_getgc", "lua_ref",
    "RobloxTaskScheduler", "Roblox::", "rbx::", "rbx_dom", "ScriptContext",
    "executeScript", "RobloxReflection", "Instance::", "DataModel",
    "luau_compile_options", "LUAU_ASSERT", "luau_codegen",
    "LuauCompile", "Compile", "BytecodeBuilder", "luau_dump",
    "getgenv", "setclipboard", "hookfunction", "identifyexecutor",
    "ScriptContextService", "RobloxTaskSchedulerService",
    "string table", "gc", "gcinfo",
]


def find_signatures(t: Target, blob_label, mm):
    """Busca firmas de Luau/Roblox en los strings del blob."""
    results = []
    strings = extract_strings(mm, 4)
    wide = extract_wide_strings(mm, 4)
    unique = {}
    for off, s in strings + wide:
        unique.setdefault(s.lower(), (off, s))
    for sig in LUA_SIGNATURES:
        key = sig.lower()
        hits = [(off, s) for s, (off, _orig) in unique.items() if key in s]
        for off, s in sorted(hits)[:6]:
            va = t.offset_to_va(blob_label, off)
            results.append({
                "signature": sig,
                "string": s[:120],
                "offset": off,
                "va": va,
                "where": t.describe_va(va) if va else "",
            })
    return results


def main():
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("target")
    ap.add_argument("--pe-info", action="store_true")
    ap.add_argument("--strings", nargs="?", const="", default=None)
    ap.add_argument("--grep", default=None)
    ap.add_argument("--aob", default=None)
    ap.add_argument("--find-lua", action="store_true")
    ap.add_argument("--min-str", type=int, default=MIN_STR_DEFAULT)
    ap.add_argument("--export", default=None)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--limit", type=int, default=200)
    args = ap.parse_args()

    t = Target(args.target).open()
    out = {"target": args.target, "kind": t.kind, "blobs": [b[1] for b in t.blobs], "results": {}}

    if t.kind == "dump":
        out["results"]["modules"] = t.modules
        out["results"]["regions"] = t.regions
        print(f"[+] dump: {t.path}")
        print(f"    modulos: {len(t.modules)}   regiones: {len(t.regions)}")
        for m in t.modules:
            print(f"      {m['name']:<40} base=0x{m['base']:x} size={human(m['size'])}")
        for label, bpath, _mm, bsize, _fh in t.blobs:
            print(f"    {label}.bin: {human(bsize)}  ({bpath})")
        print()

    if args.pe_info:
        print("[+] PE/ELF")
        if t.pe:
            pe = t.pe
            print(f"    image base : 0x{pe.image_base:x}")
            for name, va, vsize, raw_off, raw_size, flags in pe.sections:
                fl = []
                if flags & 0x20000000: fl.append("X")
                if flags & 0x40000000: fl.append("R")
                if flags & 0x80000000: fl.append("W")
                print(f"    {name:<10} va=0x{va:<10x} vsize=0x{vsize:<10x} raw=0x{raw_off:<10x} rawsz=0x{raw_size:<10x} {'/'.join(fl)}")
            print(f"    exports    : {len(pe.exports)}")
            for nm, ordinal in pe.exports[:40]:
                print(f"      {ordinal:>6}  {nm}")
            print(f"    imports    : {len(pe.imports)} dll(s)")
            for dll, names in pe.imports[:20]:
                print(f"      {dll}: {', '.join(names[:12])}{'...' if len(names) > 12 else ''}")
        elif t.elf:
            print(f"    ELF secciones: {len(t.elf.sections)}")
            for name, va, size, raw_off, flags in t.elf.sections:
                print(f"      {name:<20} va=0x{va:<12x} size=0x{size:<10x} raw=0x{raw_off:x}")
        else:
            print("    (no es PE ni ELF)")
        print()

    # --- strings
    strings_out = []
    if args.strings is not None:
        total = 0
        shown = 0
        fh = open(args.export, "w", encoding="utf-8", errors="replace") if args.export else open(os.devnull, "w")
        try:
            for label, _path, mm, size, _fh in t.blobs:
                strs = extract_strings(mm, args.min_str) + extract_wide_strings(mm, args.min_str)
                strs.sort()
                if args.grep:
                    rx = re.compile(args.grep, re.IGNORECASE)
                    strs = [x for x in strs if rx.search(x[1])]
                total += len(strs)
                for off, s in strs:
                    va = t.offset_to_va(label, off)
                    line = (f"[{label}] 0x{off:010x}  va=0x{va:016x}  {t.describe_va(va)}  {s[:200]}"
                            if va else f"[{label}] 0x{off:010x}  {s[:200]}")
                    if shown < args.limit:
                        print("   ", line)
                        shown += 1
                    if args.export:
                        fh.write(line + "\n")
        finally:
            fh.close()
        print(f"[+] strings: {total} (mostrando {min(shown, args.limit)})")
        if args.export:
            print(f"    exportado a {args.export}")
        print()

    # --- aob
    if args.aob:
        pattern, wild = parse_aob(args.aob)
        for label, bpath, mm, size, _fh in t.blobs:
            hits = scan_aob(bpath, pattern, wild)
            print(f"[+] AOB '{args.aob}' en {label}: {len(hits)} hit(s)")
            for h in hits[: args.limit]:
                va = t.offset_to_va(label, h)
                ctx = mm[h:h + 24].hex(" ") if h + 24 <= size else ""
                print(f"    off=0x{h:x}  va={hex(va) if va else '-'}  {t.describe_va(va)}  [{ctx}]")
            print()

    # --- firmas
    if args.find_lua:
        print("[+] firmas Luau/Roblox")
        seen = set()
        for label, _path, mm, _size, _fh in t.blobs:
            for s in find_signatures(t, label, mm):
                key = (s["signature"], s["string"])
                if key in seen:
                    continue
                seen.add(key)
                va = s["va"]
                print(f"    {s['signature']:<26} off=0x{s['offset']:x} va={hex(va) if va else '-':>18}  {s['string'][:80]}")
        print()

    if args.json:
        print(json.dumps(out, indent=2)[:200000])


if __name__ == "__main__":
    main()
