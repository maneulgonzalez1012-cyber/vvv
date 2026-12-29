#!/usr/bin/env python3
"""
vvv client_report — genera un JSON compacto con lo que interesa del cliente
de Roblox, para pegar el texto por chat (un .zip no pasa).

    python3 client_report.py "C:\\Users\\TU\\AppData\\Local\\Roblox\\Versions" --out reporte.json
    python3 client_report.py RobloxPlayerBeta.exe --out reporte.json
    python3 client_report.py dump_01/ --out reporte.json

Que sale:
  - inventario de archivos (tamano, sha256, timestamp del PE)
  - tabla de secciones, imports (dll + muestra), exports
  - hits de firmas Luau / Roblox / scheduler / anti-cheat, con offset, RVA, VA,
    seccion y los bytes alrededor (para fabricar patrones AoB)
  - strings "interesantes" (nombres de funcion, rutas, versiones)
  - resumen al final

Tamano: se recorta solo (--max-hits, --max-strings). El JSON completo queda en
--max-kb para no pegar 40 MB en un chat.
"""

import argparse
import hashlib
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import analyze_dump as A  # parser PE/ELF ya hecho

# ----------------------------------------------------------------- firmas
SIGNATURES = {
    "luau": [
        "luau_compile", "luau_load", "luau_execute", "luau_resume", "luau_callhook",
        "luau_getmemory", "luau_stackoverflow", "luau_newstate", "luau_clone",
        "luau_setmemory", "luau_getcallinfo", "luau_getmetatable", "luau_setmetatable",
        "luau_ref", "luau_unref", "luau_dump", "luau_codegen", "luau_codegen_compile",
        "luau_optimize", "luau_compile_options", "luau_load_bc",
    ],
    "lua": [
        "lua_State", "luaD_call", "luaD_pcall", "lua_pcall", "luaL_traceback",
        "lua_getinfo", "lua_newstate", "lua_setreadonly", "lua_ref", "lua_unref",
        "luaL_newstate", "lua_getstack", "lua_getupvalue", "lua_setupvalue",
    ],
    "scheduler": [
        "RobloxTaskScheduler", "RobloxTaskSchedulerService", "JobScheduler",
        "MainThread", "RenderThread", "PhysicsThread", "WorkerThread",
        "ExecuteInRobloxThread", "JobStart", "JobFinish", "Scheduler",
    ],
    "script": [
        "ScriptContext", "ScriptService", "ExecuteScript", "CompileScript",
        "LoadScript", "ProtectedString", "RobloxService", "ScriptSignal",
        "ScriptContextService", "RobloxLuaSourceContainer",
    ],
    "anticheat": [
        "Hyperion", "Sentinel", "Byfron", "HyperionSdk", "AntiCheat",
        "EasyAntiCheat", "Overclock",
    ],
    "reflexion": [
        "ReflectionCache", "rbx_dom", "rbx::", "Roblox::", "Reflection",
        "FastArray", "Instance", "DataModel",
    ],
}

# nombres que parecen simbolos (para el listado de strings)
RE_SYMBOL = re.compile(r"^[A-Za-z_][A-Za-z0-9_:<>~.]{4,63}$")
RE_VERSION = re.compile(r"\d+\.\d+", re.I)


def sha256_file(path, limit=None):
    h = hashlib.sha256()
    try:
        with open(path, "rb") as fh:
            while True:
                chunk = fh.read(1 << 20)
                if not chunk:
                    break
                h.update(chunk)
    except OSError:
        return ""
    return h.hexdigest()


def load_bytes(path, head=0):
    """Carga el archivo entero si es manejable; si no, solo la cabecera + bloques."""
    size = os.path.getsize(path)
    with open(path, "rb") as fh:
        data = fh.read()
    return data


def strings_of(data, min_len=5):
    out = []
    ascii_re = re.compile(rb"[\x20-\x7e]{%d,}" % min_len)
    for m in ascii_re.finditer(data):
        out.append((m.start(), m.group().decode("ascii", "replace")))
    wide_re = re.compile(rb"(?:[\x20-\x7e]\x00){%d,}" % min_len)
    for m in wide_re.finditer(data):
        try:
            out.append((m.start(), m.group().decode("utf-16-le")))
        except Exception:
            pass
    return out


def context_hex(data, off, before=8, after=16):
    lo = max(0, off - before)
    hi = min(len(data), off + after)
    return data[lo:hi].hex(" ")


def analyze_file(path, args):
    name = os.path.basename(path)
    size = os.path.getsize(path)
    entry = {"name": name, "path": path, "size": size, "sha256": sha256_file(path)}

    with open(path, "rb") as fh:
        head = fh.read(0x200000)
    is_pe = head[:2] == b"MZ"
    is_elf = head[:4] == b"\x7fELF"

    data = head
    if size > len(head):
        # para strings necesitamos el archivo entero; si es enorme, recortamos
        if size <= args.max_scan_bytes:
            data = load_bytes(path)
        else:
            with open(path, "rb") as fh:
                data = fh.read(args.max_scan_bytes)
            entry["truncated"] = True

    pe = None
    if is_pe:
        pe = A.parse_pe(head)
        entry["imageBase"] = hex(pe.image_base)
        entry["sections"] = [
            {"name": s[0], "va": hex(s[1]), "vsize": hex(s[2]), "rawSize": hex(s[4])}
            for s in pe.sections
        ]
        entry["exports"] = {"count": len(pe.exports), "sample": [e[0] for e in pe.exports[:60]]}
        entry["imports"] = [
            {"dll": d, "count": len(n), "sample": n[:25]} for d, n in pe.imports[:40]
        ]
    elif is_elf:
        el = A.parse_elf(head)
        entry["imageBase"] = hex(el.image_base)
        entry["sections"] = [{"name": s[0], "va": hex(s[1]), "size": hex(s[2])} for s in el.sections]

    # -------------------------------------------------------------- strings
    strs = strings_of(data, args.min_str)
    hits = []
    seen = set()
    for off, s in strs:
        low = s.lower()
        for cat, sigs in SIGNATURES.items():
            for sig in sigs:
                if sig.lower() in low:
                    key = (cat, sig, off)
                    if key in seen:
                        continue
                    seen.add(key)
                    hits.append(
                        {
                            "cat": cat,
                            "sig": sig,
                            "string": s[:100],
                            "offset": hex(off),
                            "rva": hex(pe.file_to_va(off)) if (pe and pe.file_to_va(off)) else None,
                            "va": hex(pe.image_base + pe.file_to_va(off))
                            if (pe and pe.file_to_va(off))
                            else None,
                            "section": (pe.section_of(off)[0] if (pe and pe.section_of(off)) else None),
                            "ctx": context_hex(data, off),
                        }
                    )
                    break

    # corta hits por firma
    per_sig = {}
    trimmed = []
    for h in hits:
        k = h["sig"]
        if per_sig.get(k, 0) >= args.max_hits:
            continue
        per_sig[k] = per_sig.get(k, 0) + 1
        trimmed.append(h)
    entry["hits"] = trimmed
    entry["hitsBySignature"] = per_sig

    # strings interesantes (nombres de simbolo, versiones, rutas)
    interesting = []
    for off, s in strs:
        if len(s) > args.max_str_len:
            continue
        low = s.lower()
        is_sym = bool(RE_SYMBOL.match(s)) and (
            "_" in s or ":" in s or "." in s or s[:1].isupper()
        )
        is_hit = any(sig.lower() in low for sigs in SIGNATURES.values() for sig in sigs)
        is_ver = bool(RE_VERSION.search(s)) and any(c.isdigit() for c in s)
        if is_hit or (is_sym and args.symbols) or (is_ver and args.versions):
            interesting.append({"offset": hex(off), "s": s[:120]})
            if len(interesting) >= args.max_strings:
                break
    entry["interestingStrings"] = interesting
    entry["stringCounts"] = {"total": len(strs), "interesting": len(interesting)}

    return entry


def collect_targets(target, args):
    if os.path.isdir(target):
        if os.path.exists(os.path.join(target, "index.json")):
            # es una carpeta de dump: se analyza el binario a pelo
            with open(os.path.join(target, "index.json")) as fh:
                idx = json.load(fh)
            files = idx.get("files", {})
            out = []
            for key in ("modules", "regions"):
                rel = files.get(key)
                if not rel:
                    continue
                p = os.path.join(target, rel)
                if os.path.exists(p):
                    out.append(p)
            return out
        out = []
        for root, _dirs, files in os.walk(target):
            for f in files:
                if f.lower().endswith((".exe", ".dll")):
                    out.append(os.path.join(root, f))
        return out
    return [target]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("target")
    ap.add_argument("--out", default="reporte.json")
    ap.add_argument("--max-hits", type=int, default=6, help="hits maximos por firma y archivo")
    ap.add_argument("--max-strings", type=int, default=120, help="strings maximos por archivo")
    ap.add_argument("--max-str-len", type=int, default=80)
    ap.add_argument("--min-str", type=int, default=5)
    ap.add_argument("--max-scan-bytes", type=int, default=400 << 20)
    ap.add_argument("--no-symbols", dest="symbols", action="store_false")
    ap.add_argument("--no-versions", dest="versions", action="store_false")
    ap.add_argument("--only", default="", help="solo archivos que contengan este texto")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()
    args.symbols = True
    args.versions = True

    targets = collect_targets(args.target, args)
    if args.only:
        targets = [t for t in targets if args.only.lower() in t.lower()]
    if not targets:
        print("[!] no hay archivos que analizar")
        return 1

    report = {
        "tool": "vvv-client-report",
        "version": 1,
        "generated": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "target": args.target,
        "files": [],
    }

    total_hits = {}
    for t in targets:
        if not args.quiet:
            print(f"[+] {t} ({os.path.getsize(t)} bytes)")
        try:
            entry = analyze_file(t, args)
        except Exception as e:  # noqa: BLE001
            report["files"].append({"name": os.path.basename(t), "error": str(e)})
            continue
        report["files"].append(entry)
        for sig, n in entry.get("hitsBySignature", {}).items():
            total_hits[sig] = total_hits.get(sig, 0) + n

    report["summary"] = {
        "files": len(report["files"]),
        "totalBytes": sum(f.get("size", 0) for f in report["files"]),
        "hitsBySignature": dict(sorted(total_hits.items(), key=lambda kv: -kv[1])),
        "signaturesSeen": sorted(total_hits.keys()),
    }

    text = json.dumps(report, indent=1, ensure_ascii=False)
    with open(args.out, "w", encoding="utf-8") as fh:
        fh.write(text)

    kb = len(text.encode("utf-8")) / 1024.0
    print(f"[+] reporte: {args.out}  ({kb:.1f} KB, {len(report['files'])} archivos)")
    print("[+] firmas encontradas:", ", ".join(report["summary"]["signaturesSeen"]) or "(ninguna)")
    print()
    print("pega el contenido del JSON en el chat (si es muy grande, pega por partes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
