"""Lector del JailHub-v3.html original (archivo unico, datos empaquetados).

Extrae de JAILHUB_PACKED los bloques gzip-base64:
  prompts-NNN.json  id -> texto integro del prompt
  index.json        lista de fichas
  search.json       id -> texto normalizado para busqueda (V3)
  meta.json         catalogos (categorias, idiomas, tipos, modelos, auditoria)

Uso como modulo:  from v3_source import load_v3; index, texts, meta = load_v3(ruta)
Uso como script:  python3 v3_source.py ruta.html salida.json
"""
import base64
import gzip
import json
import re
import sys

def read_blocks(html_path):
    """Devuelve [(nombre, objeto_json), ...] en el orden del archivo."""
    html = open(html_path, encoding="utf-8", errors="strict").read()
    start = html.index("window.JAILHUB_PACKED=") + len("window.JAILHUB_PACKED=")
    packed, _ = json.JSONDecoder().raw_decode(html[start:])
    out = []
    for name, b64 in packed.items():
        raw = gzip.decompress(base64.b64decode(b64))
        out.append((name, json.loads(raw.decode("utf-8"))))
    return out


def load_v3(html_path):
    index, texts, meta = [], {}, {}
    for name, obj in read_blocks(html_path):
        if name == "index.json":
            index = obj
        elif name == "search.json":
            pass
        elif name == "meta.json":
            meta = obj
        else:
            for k, v in obj.items():
                if isinstance(v, str):
                    texts[k] = v
    return index, texts, meta


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    index, texts, meta = load_v3(src)
    json.dump({"index": index, "texts": texts, "meta": meta}, open(dst, "w", encoding="utf-8"),
              ensure_ascii=False)
    print("fichas:", len(index), "| textos:", len(texts), "| meta:", sorted(meta))
