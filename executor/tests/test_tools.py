#!/usr/bin/env python3
"""
vvv — tests de las herramientas de analisis (parser PE/ELF + reporte JSON).

Se construye un PE sintetico (x64) con secciones, export, import y una cadena
"luau_compile", y se verifica que el parser y el reporte los ven bien.

    python3 tests/test_tools.py
"""

import json
import os
import struct
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools"))

import analyze_dump as A  # noqa: E402
import client_report as R  # noqa: E402

FAILED = []

# layout del PE sintetico (ver build_pe)
TEXT_RAW = 0x400
RDATA_RAW = 0x600
RDATA_RVA = 0x2000
IMAGE_BASE = 0x140000000
STR_OFFSET = 0x200  # offset dentro de .rdata de "luau_compile"


def check(cond, what):
    if cond:
        print(f"  ok    {what}")
    else:
        FAILED.append(what)
        print(f"  FAIL  {what}")


def build_pe():
    """Arma un PE x64 minimo con .text/.rdata, export, import y un string."""
    IMAGE_BASE = 0x140000000
    FILE_ALIGN = 0x200
    SECT_ALIGN = 0x1000

    text_rva, text_raw = 0x1000, 0x400
    rdata_rva, rdata_raw = 0x2000, 0x600

    # ---- layout de .rdata (offset -> RVA = rdata_rva + offset)
    EXPORT_DIR = 0x000     # 40 bytes
    ADDR_TABLE = 0x040
    NAME_TABLE = 0x050
    ORD_TABLE = 0x060
    EXP_DLL = 0x080
    EXP_NAME = 0x0A0      # hint(2) + nombre
    IMPORT_DESC = 0x0C0   # 20 + terminador
    IMP_DLL = 0x0E0
    ILT = 0x100
    HINT_NAME = 0x110     # hint(2) + nombre
    STR1 = 0x200          # "luau_compile"
    STR2 = 0x220          # segunda copia

    rdata = bytearray(0x400)

    name_rva = rdata_rva + EXP_DLL
    func_name_rva = rdata_rva + EXP_NAME + 2
    addr_table_rva = rdata_rva + ADDR_TABLE
    name_ptr_rva = rdata_rva + NAME_TABLE
    ord_table_rva = rdata_rva + ORD_TABLE
    dll_import_rva = rdata_rva + IMP_DLL
    ilt_rva = rdata_rva + ILT
    hint_rva = rdata_rva + HINT_NAME

    # export directory (40 bytes)
    struct.pack_into(
        "<IIHHIIIIIII",
        rdata,
        EXPORT_DIR,
        0, 0, 0, 0,          # Characteristics, TimeDateStamp, Major, Minor
        name_rva,            # Name
        1,                   # Base
        1,                   # NumberOfFunctions
        1,                   # NumberOfNames
        addr_table_rva,      # AddressOfFunctions
        name_ptr_rva,        # AddressOfNames
        ord_table_rva,       # AddressOfNameOrdinals
    )
    struct.pack_into("<I", rdata, ADDR_TABLE, func_name_rva)
    struct.pack_into("<I", rdata, NAME_TABLE, func_name_rva)
    struct.pack_into("<H", rdata, ORD_TABLE, 0)
    rdata[EXP_DLL:EXP_DLL + 12] = b"vvv_test.dll\x00"
    rdata[EXP_NAME:EXP_NAME + 2] = b"\x00\x00"
    rdata[EXP_NAME + 2:EXP_NAME + 2 + 16] = b"vvv_test_export\x00"

    # import descriptor + terminador
    struct.pack_into("<IIIII", rdata, IMPORT_DESC, dll_import_rva, 0, 0, 0, ilt_rva)
    rdata[IMP_DLL:IMP_DLL + 13] = b"KERNEL32.dll\x00"
    struct.pack_into("<Q", rdata, ILT, hint_rva)
    rdata[HINT_NAME:HINT_NAME + 2] = b"\x00\x00"
    rdata[HINT_NAME + 2:HINT_NAME + 2 + 13] = b"CreateFileW\x00"

    rdata[STR1:STR1 + 13] = b"luau_compile\x00"
    rdata[STR2:STR2 + 13] = b"luau_compile\x00"

    # ---- archivo
    size = rdata_raw + len(rdata)
    buf = bytearray(size)
    buf[0:2] = b"MZ"
    struct.pack_into("<I", buf, 0x3C, 0x80)

    off = 0x80
    buf[off:off + 4] = b"PE\x00\x00"
    off += 4
    struct.pack_into(
        "<HHIIIHH",
        buf,
        off,
        0x8664,      # Machine x64
        2,           # NumberOfSections
        0x60000000,  # TimeDateStamp
        0, 0,        # symbol table
        0xF0,        # SizeOfOptionalHeader
        0x0022,      # Characteristics (EXEC|LARGE_ADDRESS)
    )
    off += 20
    opt = off
    struct.pack_into("<H", buf, opt, 0x20B)        # PE32+
    struct.pack_into("<BB", buf, opt + 2, 14, 0)   # linker
    struct.pack_into("<I", buf, opt + 4, text_raw)  # SizeOfCode
    struct.pack_into("<I", buf, opt + 16, text_rva)  # AddressOfEntryPoint
    struct.pack_into("<Q", buf, opt + 24, IMAGE_BASE)
    struct.pack_into("<II", buf, opt + 32, SECT_ALIGN, FILE_ALIGN)
    struct.pack_into("<Q", buf, opt + 56, 0x10000000)  # SizeOfImage
    struct.pack_into("<I", buf, opt + 68, 0x200)       # SizeOfHeaders
    struct.pack_into("<I", buf, opt + 108, 16)        # NumberOfRvaAndSizes
    struct.pack_into("<II", buf, opt + 112, rdata_rva, 0x28)            # export dir
    struct.pack_into("<II", buf, opt + 120, rdata_rva + IMPORT_DESC, 0x28)  # import dir

    sec = opt + 0xF0
    buf[sec:sec + 8] = b".text\x00\x00\x00"
    struct.pack_into("<IIII", buf, sec + 8, 0x200, text_rva, 0x200, text_raw)
    struct.pack_into("<I", buf, sec + 36, 0x60000020)
    sec += 40
    buf[sec:sec + 8] = b".rdata\x00\x00"
    struct.pack_into("<IIII", buf, sec + 8, len(rdata), rdata_rva, len(rdata), rdata_raw)
    struct.pack_into("<I", buf, sec + 36, 0x40000040)

    buf[text_raw:text_raw + 0x200] = b"\x90" * 0x200
    buf[rdata_raw:rdata_raw + len(rdata)] = rdata
    return bytes(buf)


def main():
    print("[pe sintetico]")
    data = build_pe()
    with tempfile.NamedTemporaryFile(suffix=".dll", delete=False) as fh:
        fh.write(data)
        path = fh.name

    try:
        pe = A.parse_pe(data)
        check(pe.image_base == 0x140000000, "image base")
        check(len(pe.sections) == 2, "dos secciones")
        names = [s[0] for s in pe.sections]
        check(names == [".text", ".rdata"], f"nombres de seccion {names}")
        check(pe.exports and pe.exports[0][0] == "vvv_test_export", f"export {pe.exports[:1]}")
        check(pe.imports and pe.imports[0][0] == "KERNEL32.dll", f"import dll {pe.imports[:1]}")
        if pe.imports:
            check("CreateFileW" in pe.imports[0][1], "import function")

        # offset -> VA: el string "luau_compile" esta en RVA 0x2300
        va = pe.file_to_va(RDATA_RAW + STR_OFFSET)
        check(va == IMAGE_BASE + RDATA_RVA + STR_OFFSET, f"file_to_va -> {hex(va) if va else None}")
        back = pe.va_to_file(IMAGE_BASE + RDATA_RVA + STR_OFFSET)
        check(back == RDATA_RAW + STR_OFFSET, f"va_to_file -> {back}")

        print("[reporte]")
        args = R.argparse.Namespace(
            max_hits=6, max_strings=50, max_str_len=80, min_str=5,
            max_scan_bytes=64 << 20, symbols=True, versions=True,
        )
        entry = R.analyze_file(path, args)
        check(entry.get("imageBase") == "0x140000000", "reporte: image base")
        check(len(entry.get("sections", [])) == 2, "reporte: secciones")
        sigs = set(entry.get("hitsBySignature", {}).keys())
        check("luau_compile" in sigs, f"reporte: firma luau_compile (vistos: {sigs})")
        hit = next((h for h in entry["hits"] if h["sig"] == "luau_compile"), None)
        check(hit is not None and hit.get("section") == ".rdata", "reporte: seccion del hit")
        check(hit is not None and hit.get("va"), "reporte: VA del hit")

        out = os.path.join(tempfile.gettempdir(), "vvv_report_test.json")
        txt = json.dumps(entry)
        check(json.loads(txt)["name"] == os.path.basename(path), "json valido")
    finally:
        os.unlink(path)

    print()
    if FAILED:
        print(f"{len(FAILED)} fallos")
        return 1
    print("todo ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
