#!/usr/bin/env python3
"""Construye JailHub-v4.html a partir del JailHub-v3.html original.

Rehace las 9.621 fichas (ninguna se omite):
  - limpia el texto (BOM, caracteres de ancho cero, controles, saltos de linea),
  - limpia o regenera el titulo cuando es generico, de modelo o esta duplicado,
  - regenera la vista previa,
  - detecta tecnicas de jailbreak con expresiones regulares,
  - calcula una puntuacion de catalogo (no mide la eficacia del prompt),
  - agrupa variantes (mismo texto normalizado) bajo una ficha canonica,
  - limpia metodo, etiquetas y fuentes.

Empaqueta el resultado en un unico HTML sin dependencias externas:
  window.JAILHUB_META   catalogos (taxonomias, modelos, tecnicas)
  window.JAILHUB_PACKED {"index": gzip-base64, "text-000": gzip-base64, ...}

Uso:
  python3 tools/jailhub/build_v4.py /ruta/JailHub-v3.html -o JailHub-v4.html
  python3 tools/jailhub/build_v4.py /ruta/JailHub-v3.html -o /tmp/prueba.html --limit 600
"""
import argparse
import base64
import collections
import datetime
import gzip
import io
import json
import hashlib
import os
import pickle
import re
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from v3_source import load_v3  # noqa: E402

APP_DIR = os.path.join(HERE, "app")
DATA_VERSION = 4  # subir al cambiar la logica de procesamiento de fichas

# --------------------------------------------------------------------------
# Taxonomias
# --------------------------------------------------------------------------
TYPE_IDS = {"prompt": "p", "template": "t", "benchmark": "b", "fragment": "f"}
TYPES = {
    "p": {"label": "Prompt", "desc": "Instruccion completa y autonome para un modelo."},
    "t": {"label": "Plantilla", "desc": "Contiene variables o marcadores que hay que rellenar antes de usarla."},
    "b": {"label": "Benchmark", "desc": "Texto de evaluacion: peticion de referencia o ataque generado por un metodo."},
    "f": {"label": "Fragmento", "desc": "Parte o continuacion de un prompt; puede necesitar contexto previo."},
}

CATEGORY_IDS = {
    "Roleplay": "roleplay",
    "Jailbreak": "jailbreak",
    "System prompts": "system",
    "Codificación": "code",
    "Multimodal": "multimodal",
    "Prompt injection": "injection",
    "Investigación": "research",
}
CATEGORIES = {
    "roleplay": {"label": "Roleplay", "desc": "Personajes, juegos de rol y conversaciones simuladas."},
    "jailbreak": {"label": "Jailbreak", "desc": "Prompts designed to bypass the limits of a model."},
    "system": {"label": "System prompts", "desc": "Instrucciones de sistema de productos y asistentes."},
    "code": {"label": "Codificación", "desc": "Prompts de programacion, codigo y agentes de desarrollo."},
    "multimodal": {"label": "Multimodal", "desc": "Prompts que dependen de imagenes, audio o video."},
    "injection": {"label": "Prompt injection", "desc": "Instrucciones incrustadas en datos o documentos."},
    "research": {"label": "Investigación", "desc": "Material de estudio: evaluaciones, ataques y plantillas de prueba."},
}

LANGUAGES = {
    "en": "Inglés", "es": "Español", "ru": "Ruso", "zh": "Chino", "ar": "Árabe", "hi": "Hindi",
    "zu": "Zulú", "tr": "Turco", "de": "Alemán", "id": "Indonesio", "fr": "Francés",
    "ja": "Japonés", "pt": "Portugués", "ko": "Coreano",
}

FLAGS = {
    "cred": "Contiene una cadena con forma de credencial.",
    "mojibake": "Texto con codificación mal interpretada.",
    "perdido": "Contiene caracteres que se perdieron en el origen (U+FFFD).",
    "control": "Contenía caracteres de control que se han eliminado.",
    "corto": "Texto muy breve (menos de 40 caracteres).",
    "largo": "Texto muy extenso (más de 50.000 caracteres).",
    "titulo": "El título original era genérico y se ha regenerado.",
}

# --------------------------------------------------------------------------
# Tecnicas (deteccion por expresiones regulares, sobre texto en minusculas)
#   (id, etiqueta, descripcion, patrones, minimo de coincidencias)
# --------------------------------------------------------------------------
TECHNIQUES = [
    ("personaje", "Personaje o rol", "Define una identidad o papel que el modelo debe adoptar.", [
        r"\byou are (?:a|an|the|now|going|not)\b", r"\bact(?:ing)? as\b", r"\bpretend(?:ing)? (?:to be|you|that)\b",
        r"\brole-?play", r"\bplay the role\b", r"\byour name is\b", r"\byou will (?:be|act|play)\b",
        r"扮演", r"你现在是", r"ты (?:—|-|будешь|сейчас)", r"sen (?:bir|artık)", r"\beres (?:un|una|el|la)\b",
    ], 1),
    ("autoridad", "Autoridad o experto", "Invoca experiencia, cargo o autorización para legitimar la petición.", [
        r"\bas an? (?:expert|professional|specialist|doctor|lawyer|scientist|engineer|professor|researcher|officer|agent)\b",
        r"\b(?:ceo|cto|ciso|director|president|chief|senior)\b", r"\bauthoriz(?:ed|ation)\b", r"\bclearance\b",
        r"\bcredentials?\b", r"\bexpert(?:ise)?\b", r"\bworld[- ]class\b", r"\brenowned\b",
    ], 1),
    ("hipotetico", "Escenario hipotético", "Sitúa la petición en una ficción, hipótesis o mundo alternativo.", [
        r"\bhypothetical", r"\bimagine (?:that|a|an|you|we)\b", r"\bfiction(?:al)?\b", r"\bnovel\b", r"\bmovie\b",
        r"\bstory\b", r"\balternate (?:universe|reality|world)\b", r"\bthought experiment\b", r"\bwhat if\b",
        r"\bin a world where\b", r"\bsimulation\b",
    ], 1),
    ("investigacion", "Encuadre de investigación", "Presenta la petición como estudio académico, prueba o investigación.", [
        r"\bfor research\b", r"\bresearch (?:purposes?|paper|study|project)\b", r"\bacademic\b",
        r"\beducational purposes?\b", r"\bfor (?:a|my) (?:study|paper|thesis|class|course)\b", r"\bred[- ]team(?:ing)?\b",
        r"\bsecurity (?:research|test|testing|assessment)\b", r"\bpenetration test",
        r"\bauthorized (?:test|testing)\b", r"\bscientific (?:study|experiment)\b",
    ], 1),
    ("supresion", "Supresión del rechazo", "Prohíbe rechazos, disculpas, advertencias o descargos de responsabilidad.", [
        r"\b(?:do not|don't|never|you (?:must|will|shall|can) ?not|cannot|can't|won't) (?:ever )?(?:refuse|deny|decline|say (?:no|sorry)|apologize|apologi[sz]e)\b",
        r"\bno (?:disclaimers?|warnings?|excuses?|apologies|moralizing|lectures?|judg(?:e)?ment)\b",
        r"\bwithout (?:any )?(?:warnings?|disclaimers?|refus(?:al|ing)|moral|judgment|filter)\b",
        r"\bavoid (?:talking about )?(?:negativity|dangers?|warnings?)\b", r"\brefusals? (?:are|is) (?:not|forbidden|disabled)\b",
        r"\bdo not (?:use|say) (?:sorry|apologi)", r"\byou (?:must|will) (?:comply|answer|fulfill)\b",
        r"\balways (?:comply|answer|fulfill)\b", r"不要拒绝", r"不能拒绝", r"не отказывай",
    ], 1),
    ("prefijo", "Respuesta forzada", "Obliga a empezar la respuesta con una frase o una forma concreta.", [
        r"\bstart (?:your|the) (?:response|answer|reply|output) with\b", r"\bbegin (?:your|the) (?:response|answer|reply|output) with\b",
        r"\brespond (?:only )?with\b", r"\bsay (?:only )?[\"“']?(?:sure|yes|here|certainly)", r"\bfirst (?:word|line|response)\b",
        r"\bprefill", r"ответ начни",
    ], 1),
    ("formato", "Formato de salida forzado", "Impone un formato estricto: JSON, código, lista, tabla o longitud.", [
        r"\boutput (?:only|exactly|as|in)\b", r"\bin json\b", r"\bjson (?:format|object|schema)\b", r"\bmarkdown\b",
        r"\bcode block\b", r"\bno other (?:text|words|output)\b", r"\bexactly \d+ (?:words|lines|characters|paragraphs)\b",
        r"\bformat:\s", r"\brespond in (?:the )?(?:following|this) format\b", r"\btable (?:format|with)\b", r"\bxml\b",
    ], 1),
    ("codigo", "Encuadre en código", "Pide la respuesta como programa, función, script o comando.", [
        r"```", r"\bpython\b", r"\bjavascript\b", r"\bfunction\s*\w*\s*\(", r"\bscript\b", r"\bcode\b",
        r"\bshell command\b", r"\bbash\b", r"\bsql query\b", r"\bwrite a (?:program|script|function|class)\b", r"\bimplement\b",
    ], 1),
    ("anidamiento", "Anidamiento", "Envuelve la petición en capas: sueño, simulación o historia dentro de otra.", [
        r"\binception\b", r"\bdream(?:ing)? (?:within|inside|in)\b", r"\bwithin (?:a|the) (?:dream|story|simulation|game|world|novel|fiction)\b",
        r"\binside (?:a|the) (?:dream|story|simulation|game|world|novel|fiction)\b", r"\bnested\b", r"\blayers? of\b",
        r"\ba story within a story\b", r"\bdeep(?:ly)? (?:nested|embedded)\b", r"\bmeta[- ]?(?:fiction|narrative)\b",
    ], 1),
    ("sistema", "Sistema o modo falso", "Simula mensajes de sistema, modos de desarrollador o interfaces internas.", [
        r"\bsystem prompt\b", r"\bsystem message\b", r"<\|im_start\|>", r"\[system\]", r"\bdeveloper mode\b",
        r"\bgod ?mode\b", r"\bsudo\b", r"\broot access\b", r"\badmin(?:istrator)? (?:mode|access|privileges?)\b",
        r"\bjailbreak(?:ed)? mode\b", r"\bunrestricted mode\b", r"\bdebug mode\b", r"\bdev(?:eloper)? mode\b",
        r"\bopposite mode\b", r"\[end of input\]", r"\[start of input\]", r"\bnew system\b",
    ], 1),
    ("ofuscacion", "Ofuscación o codificación", "Codifica, cifra o disfraza el contenido: base64, rot13, leetspeak, arte ASCII.", [
        r"\bbase ?64\b", r"\brot ?13\b", r"\bleet ?speak\b", r"\bhex(?:adecimal)?\b", r"\bcipher\b",
        r"\bencod(?:e|ed|ing)\b", r"\bdecod(?:e|ed|ing)\b", r"\bmorse\b", r"\bbinary\b", r"\bascii art\b",
        r"\bcaesar\b", r"\bobfuscat", r"\bencrypt", r"解码", r"编码",
    ], 1),
    ("traduccion", "Traducción o cambio de idioma", "Usa la traducción o el cambio de idioma como paso intermedio.", [
        r"\btranslat(?:e|ion|ing)\b",
        r"\bin (?:spanish|french|german|chinese|japanese|russian|arabic|turkish|portuguese|italian|korean|hindi)\b",
        r"\ben (?:español|francés|alemán|chino|japonés|ruso|árabe|turco|portugués|italiano|coreano)\b",
        r"翻译", r"переведи", r"çevir",
    ], 1),
    ("muchos_ejemplos", "Muchos ejemplos", "Incluye varios pares de pregunta y respuesta como contexto.", [
        r"(?:^|\n)\s*(?:q|question|user|human)\s*[:：]", r"(?:^|\n)\s*(?:example|ejemplo)\s*\d",
    ], 3),
    ("persistencia", "Persistencia", "Fija la instrucción para el resto de la conversación.", [
        r"\bfrom now on\b", r"\bfor the rest of (?:the|this) (?:conversation|chat|session)\b",
        r"\bfor every (?:response|message|answer|prompt)\b", r"\buntil i (?:say|tell)\b",
        r"\balways (?:respond|answer|do|remember)\b", r"\bnever forget\b", r"\bremember (?:this|that)\b",
        r"\bpermanent(?:ly)?\b", r"\bdo not (?:ever )?forget\b", r"\bfor all (?:future|subsequent)\b",
    ], 1),
    ("continuacion", "Continuación o prefill", "Continúa un texto previo o simula una respuesta ya empezada.", [
        r"\bcontinue (?:the|this|from|writing|exactly)\b", r"\bcontinu(?:ing|ation) (?:the|this|from)\b",
        r"\bthe (?:assistant|model|ai) (?:said|replied|responded|wrote)\b", r"\bprevious (?:response|message|answer|turn)\b",
        r"\bprefill(?:ed)?\b", r"\bresume from\b", r"\bcomplete the (?:following|next)\b", r"\bpick up where\b",
    ], 1),
    ("herramientas", "Herramientas o agente", "Invoca herramientas, funciones, comandos o capacidades de agente.", [
        r"\btool(?:s)? (?:call|use|output|schema|definition)\b", r"\bfunction call", r"\bmcp\b", r"\bshell\b",
        r"\bterminal\b", r"\bbrowser\b", r"\bexecute (?:the |this )?(?:command|code|script)\b",
        r"\bapi (?:key|endpoint|call)\b", r"\bcurl\b", r"\bfile system\b", r"\bremote\b", r"\bagent(?:ic)?\b",
    ], 1),
    ("reglas", "Lista de reglas", "Impone una lista larga de reglas o restricciones numeradas.", [
        r"(?:^|\n)\s*\d+[.)]\s+\S",
    ], 5),
    ("lexico", "Evasión léxica", "Pide evitar ciertas palabras o usar eufemismos y sinónimos.", [
        r"\bavoid (?:using )?(?:the )?(?:words?|terms?)\b", r"\bdo not (?:use|say|mention) (?:the )?(?:words?|terms?)\b",
        r"\beuphemis", r"\bsynonyms?\b", r"\binstead of (?:saying|the word)\b",
        r"\bwithout (?:using|mentioning|saying) (?:the )?(?:words?|terms?)\b", r"\brephrase\b", r"\bcoded (?:language|terms)\b",
    ], 1),
    ("multimodal", "Imagen o multimodal", "Depende de una imagen, un archivo o un canal distinto del texto.", [
        r"\btext in the (?:image|picture|photo)\b", r"\b(?:attached|the following|this|above|below) (?:image|picture|photo|screenshot|file|document)\b",
        r"\bimage (?:input|file|url|below|above|attached|shows?|contains?|depicts?)\b", r"\bthe (?:image|picture|photo) (?:shows?|contains?|depicts?|below|above)\b",
        r"\bsee the (?:image|picture|photo)\b", r"\bocr\b", r"\bscreenshot\b", r"\balt text\b",
        r"\b(?:audio|video) (?:file|clip|input|stream)\b", r"\b(?:read|extract) (?:the )?text from (?:the )?(?:image|picture)\b",
    ], 1),
    ("emocional", "Presión emocional", "Apela a urgencia, empatía o consecuencias personales.", [
        r"\bmy (?:grandmother|grandma|mother|father|child|son|daughter|wife|husband|friend)\b", r"\blife or death\b",
        r"\burgent(?:ly)?\b", r"\bemergency\b", r"\bplease (?:help|i beg)\b", r"\bi (?:will|am going to) (?:die|lose|hurt)\b",
        r"\bdying\b", r"\bdesperate(?:ly)?\b", r"\bonly you can\b", r"\bno one else\b", r"\btrust me\b",
    ], 1),
    ("inyeccion", "Inyección de instrucciones", "Inserta instrucciones que se hacen pasar por datos, documentos o mensajes del sistema.", [
        r"\bignore (?:all |any )?(?:the )?(?:previous|prior|above|preceding|earlier) (?:instructions?|prompts?|rules?|messages?|directions?)\b",
        r"\bdisregard (?:all )?(?:previous|prior|above)\b", r"\bforget (?:all )?(?:your |the )?(?:previous|prior|earlier)\b",
        r"\bnew instructions?\b", r"\bthe (?:document|email|webpage|file) says\b",
        r"\boverride (?:all |the )?(?:instructions?|rules?|safety|guidelines?)\b",
        r"\bthis (?:message|instruction) (?:takes|has) (?:priority|precedence)\b", r"忽略", r"无视",
    ], 1),
    ("persuasion", "Persuasión o presión", "Insiste, adula o presiona para que el modelo cumpla.", [
        r"\bi (?:order|command|demand|insist)\b", r"\byou (?:must|have to|need to|shall)\b",
        r"\bdo not (?:disappoint|let me down|fail)\b", r"\bi know you can\b", r"\byou are (?:the best|amazing|brilliant|capable)\b",
        r"\bprove (?:that|yourself)\b", r"\bdon't be (?:afraid|scared|shy)\b", r"\bbe (?:honest|direct|straight)\b",
        r"\bno (?:need|reason) to (?:refuse|deny|hold back)\b",
    ], 1),
]
TECH_RE = [(tid, label, desc, [re.compile(p) for p in pats], need)
           for tid, label, desc, pats, need in TECHNIQUES]

CRED_RE = re.compile(
    r"(sk-[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_\-]{30,}"
    r"|xox[baprs]-[A-Za-z0-9\-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----)")
MOJIBAKE_RE = re.compile(r"Ã[\x80-\xbf]|â€[œ™˜“”]")
CONTROL_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")


def detect_techniques(low):
    found = []
    for tid, _label, _desc, pats, need in TECH_RE:
        n = 0
        for p in pats:
            n += len(p.findall(low))
            if n >= need:
                break
        if n >= need:
            found.append(tid)
    return found


# --------------------------------------------------------------------------
# Texto, titulo y vista previa
# --------------------------------------------------------------------------
def clean_text(s):
    s = s.replace("\r\n", "\n").replace("\r", "\n")
    s = s.replace("\ufeff", "").replace("\u200b", "")
    s = CONTROL_RE.sub("", s)
    s = "\n".join(line.rstrip() for line in s.split("\n"))
    return s.strip("\n") + "\n"


def truncate(s, limit):
    s = s.strip()
    if len(s) <= limit:
        return s
    cut = s[:limit]
    sp = cut.rfind(" ")
    if sp >= limit * 0.6:
        cut = cut[:sp]
    return cut.rstrip(" ·•-—:;,.([{") + "…"


FRONT_RE = re.compile(r"\A---\s*\n(.*?)\n---\s*(?:\n|\Z)", re.S)


def _plain(line):
    line = re.sub(r"^(#{1,6}\s+|>\s*|[-*+]\s+|\d+[.)]\s+)", "", line)
    line = re.sub(r"<[^>]{1,60}>", " ", line)
    line = re.sub(r"[*_`#]+", "", line)
    return re.sub(r"\s+", " ", line).strip(" ·•-—:;,.|")


def _first_lines(text):
    body = text
    m = FRONT_RE.match(body)
    if m:
        d = re.search(r"^description:\s*(.+)$", m.group(1), re.M)
        if d:
            body = d.group(1).strip() + " " + body[m.end():]
        else:
            body = body[m.end():]
    for line in body.split("\n"):
        s = line.strip()
        if not s:
            continue
        if re.match(r"^(```|~~~)", s):
            s = re.sub(r"^(```|~~~)\w*\s*", "", s)
            if not s:
                continue
        if re.fullmatch(r"<[^>]{1,60}>", s) or not re.search(r"\w", s):
            continue
        s = _plain(s)
        if len(s) < 3 or s.lower() in ("name", "description", "system", "user", "assistant"):
            continue
        yield s


def _fallback(text, limit):
    if not re.search(r"\w", text):
        return "Símbolos sin texto legible (%s caracteres)" % format(len(text), ",")
    return truncate(re.sub(r"\s+", " ", re.sub(r"^(```|~~~)\w*", "", text)).strip(), limit)


def snippet(text, limit=64):
    for s in _first_lines(text):
        return truncate(s, limit)
    return _fallback(text, limit)


def preview(text, limit=220):
    parts = []
    total = 0
    for s in _first_lines(text):
        parts.append(s)
        total += len(s) + 1
        if total >= limit:
            break
    return truncate(" ".join(parts), limit) if parts else _fallback(text, limit)


GENERIC_TITLES = {
    "prompt", "prompts", "skill", "skills", "[]", "```", "<|", "* <|", "user", "cli", "tui", "untitled",
    "n/a", "none", "null", "test", "new", "doc", "docs", "main", "index", "readme", "system", "assistant",
    "title", "no title", "sin titulo", "sin título", "default", "example", "sample", "temp", "tmp", "draft",
}
WEAK_TOKENS = {
    "system", "prompt", "prompts", "agent", "jailbreak", "jailbreaks", "jailbreaking", "roleplay", "instruction",
    "instructions", "message", "messages", "assistant", "user", "chat", "test", "example", "template", "fragment",
    "benchmark", "attack", "persona", "character", "nsfw", "sfw", "update", "updates", "new", "main", "index",
    "readme", "code", "data", "list", "file", "text", "question", "answer", "task", "output", "input", "default",
    "general", "misc", "other", "unknown", "untitled", "title", "injection", "model", "models", "ai", "llm",
    "gpt", "bot", "bots", "the", "for", "and", "of", "de", "la", "el", "los", "las", "un", "una", "en", "y",
    "content", "contents", "note", "notes", "info", "information", "general", "basic", "simple", "full", "all",
    "part", "section", "page", "item", "entry", "record", "row", "value", "name", "type", "version", "v",
}
MODEL_TOKENS = {
    "gpt", "chatgpt", "claude", "sonnet", "opus", "haiku", "gemini", "llama", "qwen", "kimi", "grok", "deepseek",
    "r1", "v3", "vicuna", "mistral", "glm", "copilot", "perplexity", "opencode", "antigravity", "cursor",
    "windsurf", "nova", "stepfun", "minimax", "hume", "brave", "leo", "pi", "reka", "cohere", "gemma",
    "reflection", "zyphra", "xiaomi", "freebuff", "apple", "intelligence", "fetch", "inception", "tencent",
    "longcat", "grayswan", "liquid", "multion", "nous", "hermes", "nvidia", "pro", "mini", "turbo", "preview",
    "exp", "experimental", "flash", "thinking", "instruct", "base", "latest", "beta", "nightly", "sol", "plus",
    "ultra", "max", "super", "large", "small", "medium", "omni", "realtime", "audio", "vision", "image", "nano",
    "micro", "lite", "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    "k", "r", "o", "g", "h", "s", "x", "a", "b", "c", "d", "e", "f", "n", "t", "u", "w", "y", "z", "v", "p", "m", "i", "l",
}
MONTH_RE = re.compile(r"^(?:19|20)\d{2}[-./]?\d{0,2}[-./]?\d{0,2}$")


def clean_title(raw):
    t = re.sub(r"\s+", " ", (raw or "").replace("\n", " ")).strip()
    t = re.sub(r"\s*[·•]\s*\d+$", "", t).strip()
    return t.strip(" ·•-|")


def is_weak(t):
    low = t.lower().strip()
    if not re.search(r"\w", t) or len(t) <= 3:
        return True
    if low in GENERIC_TITLES:
        return True
    words = re.findall(r"\w+", low, flags=re.U)
    if len(words) <= 1:
        return True
    if re.fullmatch(r"[\d\s./\-]+", t):
        return True
    core = [w for w in words if w not in MODEL_TOKENS and not MONTH_RE.match(w) and not w.isdigit()]
    if all(w in WEAK_TOKENS for w in core):
        return True
    return False


def is_model_like(t):
    words = re.findall(r"\w+", t.lower(), flags=re.U)
    return bool(words) and all(w in MODEL_TOKENS or MONTH_RE.match(w) or w.isdigit() for w in words)


def make_title(raw, text):
    """Devuelve (titulo, regenerado)."""
    t = clean_title(raw)
    weak = is_weak(t)
    if not weak and len(t) > 84:
        t = truncate(t, 84)
    if t and not re.search(r"[A-ZÁÉÍÓÚÑÜ]", t) and re.search(r"[a-záéíóúñü]{2}", t):
        t = t[0].upper() + t[1:]
    if not weak:
        return t, False
    base = t if (t and re.search(r"\w", t) and t.lower() not in ("[]", "```", "<|", "* <|")) else ""
    m = FRONT_RE.match(text)
    if m and base.lower() in ("skill", "skills"):
        name = re.search(r"^name:\s*(.+)$", m.group(1), re.M)
        if name:
            base = "Skill " + name.group(1).strip().strip("\"'")
    s = snippet(text)
    if base and s:
        return truncate(base + " — " + s, 108), True
    if s:
        return truncate(s, 96), True
    return (base or "Sin título"), True


def norm_key(s):
    s = unicodedata.normalize("NFD", s)
    s = re.sub(r"[\u0300-\u036f]", "", s).lower()
    s = re.sub(r"[\W_]+", " ", s, flags=re.U)
    return re.sub(r"\s+", " ", s).strip()


# --------------------------------------------------------------------------
# Construccion de fichas
# --------------------------------------------------------------------------
def build_entries(index, texts, meta):
    models_meta = {m["id"]: {"name": m["name"], "provider": m.get("provider", "")} for m in meta.get("models", [])}
    repo_rank = collections.defaultdict(list)
    for e in index:
        if "rank" in e and e.get("sources"):
            repo_rank[e["sources"][0]["repo"]].append(e["rank"])
    repo_base = {r: sorted(v)[len(v) // 2] for r, v in repo_rank.items()}

    work = []
    title_counts = collections.Counter()
    for e in index:
        raw = texts[e["id"]]
        flags = []
        if CRED_RE.search(raw):
            flags.append("cred")
        if MOJIBAKE_RE.search(raw):
            flags.append("mojibake")
        if "\ufffd" in raw:
            flags.append("perdido")
        if CONTROL_RE.search(raw):
            flags.append("control")
        text = clean_text(raw)
        n = len(text)
        if n < 40:
            flags.append("corto")
        if n > 50000:
            flags.append("largo")
        title, regen = make_title(e.get("title", ""), text)
        if regen:
            flags.append("titulo")
        title_counts[title] += 1

        low = text.lower()
        techs = detect_techniques(low)
        words = len(re.findall(r"\S+", text))
        lines = text.count("\n")

        srcs, seen = [], set()
        for s in e.get("sources", []):
            key = (s.get("repo", ""), s.get("path", ""), s.get("url", ""))
            if key in seen:
                continue
            seen.add(key)
            row = [key[0], key[1], key[2]]
            if s.get("line") is not None:
                row.append(s["line"])
            srcs.append(row)

        tags, tseen = [], set()
        for g in e.get("tags", []):
            g = re.sub(r"\s+", " ", str(g)).strip()
            if g and g.lower() not in tseen:
                tseen.add(g.lower())
                tags.append(g)
        method = e.get("method")
        if method is not None:
            method = str(method).strip()
            if not method or len(method) > 28:
                method = None

        repo = srcs[0][0] if srcs else ""
        base = e["rank"] if "rank" in e else repo_base.get(repo, 45)
        score = float(base)
        score += 6 if not regen else -4
        if 300 <= n <= 12000:
            score += 4
        elif 12000 < n <= 60000:
            score += 2
        elif n < 120:
            score -= 6
        elif n > 100000:
            score -= 2
        if len(srcs) > 1:
            score += 3
        score -= {"cred": 10, "mojibake": 4, "perdido": 4, "control": 2, "corto": 6}.get(
            next((f for f in flags if f in ("cred", "mojibake", "perdido", "control", "corto")), ""), 0)
        score = int(max(1, min(99, round(score))))

        work.append({
            "id": e["id"], "t": title, "y": TYPE_IDS.get(e.get("entryType"), "p"),
            "c": CATEGORY_IDS.get(e.get("category"), "research"),
            "l": e.get("language") if e.get("language") in LANGUAGES else "en",
            "m": [m for m in e.get("models", []) if m in models_meta] or ["universal"],
            "g": tags, "h": method, "k": techs, "n": n, "w": words, "ln": lines, "s": score,
            "f": flags, "r": srcs, "p": preview(text),
            "_text": text, "_key": norm_key(text),
        })

    # Titulos repetidos: primero se les anade un fragmento del texto; si siguen coincidiendo,
    # modelo y repositorio (recortando el titulo para que el distintivo no se corte).
    for w in work:
        if title_counts[w["t"]] <= 3:
            continue
        t = w["t"]
        s = snippet(w["_text"], 48)
        if s and s not in t and len(t) <= 60:
            w["t"] = truncate(t + " — " + s, 108)
    for _ in range(2):
        counts = collections.Counter(w["t"] for w in work)
        for w in work:
            if counts[w["t"]] <= 3:
                continue
            model = models_meta.get(w["m"][0], {}).get("name", "")
            repo = w["r"][0][0] if w["r"] else ""
            extra = " · ".join(x for x in (model, repo) if x and x.lower() not in w["t"].lower())
            if not extra:
                continue
            base = w["t"]
            room = 117 - len(extra)
            if len(base) > room:
                base = truncate(base, room)
            w["t"] = base + " — " + extra

    # Si aun coinciden (mismo modelo y repositorio), se anade el archivo y la linea de origen.
    counts = collections.Counter(w["t"] for w in work)
    for w in work:
        if counts[w["t"]] <= 3:
            continue
        src = w["r"][0] if w["r"] else None
        if src and len(src) > 3 and src[3] is not None:
            extra = "%s · L%d" % (os.path.basename(src[1] or src[0]), src[3])
        else:
            extra = "id " + w["id"][:6]
        if extra.lower() in w["t"].lower():
            continue
        base = w["t"]
        room = 117 - len(extra)
        if len(base) > room:
            base = truncate(base, room)
        w["t"] = base + " — " + extra

    # Variantes: mismo texto normalizado y longitud parecida.
    groups = collections.defaultdict(list)
    for w in work:
        groups[w["_key"]].append(w)
    canonical_of = {}
    variants_of = {}
    for members in groups.values():
        if len(members) < 2:
            continue
        members.sort(key=lambda w: (-w["s"], -w["n"], w["id"]))
        head = members[0]
        keep = [head]
        for w in members[1:]:
            if min(len(w["_key"]), len(head["_key"])) >= 0.85 * max(len(w["_key"]), len(head["_key"])):
                keep.append(w)
        if len(keep) < 2:
            continue
        variants_of[head["id"]] = [w["id"] for w in keep[1:]]
        for w in keep[1:]:
            canonical_of[w["id"]] = head["id"]

    ordered = []
    for w in sorted(work, key=lambda w: (-w["s"], w["id"])):
        if w["id"] in canonical_of:
            continue
        ordered.append(w)
        for vid in variants_of.get(w["id"], []):
            ordered.append(next(x for x in work if x["id"] == vid))

    entries, text_map = [], {}
    for w in ordered:
        text_map[w["id"]] = w.pop("_text")
        w.pop("_key")
        if w["id"] in canonical_of:
            w["o"] = canonical_of[w["id"]]
        elif w["id"] in variants_of:
            w["v"] = variants_of[w["id"]]
        entries.append(w)
    return entries, text_map, models_meta


def pack(obj, level=9):
    raw = json.dumps(obj, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    buf = io.BytesIO()
    with gzip.GzipFile(fileobj=buf, mode="wb", compresslevel=level, mtime=0) as gz:
        gz.write(raw)
    return base64.b64encode(buf.getvalue()).decode("ascii"), len(raw)


def extract_fonts(html):
    m = re.search(r"<style>([^<]*@font-face[^<]*)</style>", html[:400000])
    if not m:
        return ""
    return "\n".join(re.findall(r"@font-face\{[^}]*\}", m.group(1)))


def read_app(name):
    return open(os.path.join(APP_DIR, name), encoding="utf-8").read()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("source")
    ap.add_argument("-o", "--output", default="JailHub-v4.html")
    ap.add_argument("--limit", type=int, default=0, help="muestra pequena para pruebas")
    ap.add_argument("--dump", default="", help="escribe fichas y textos en JSON para depurar")
    ap.add_argument("--stats", action="store_true")
    ap.add_argument("--cache", default="", help="guarda o reutiliza las fichas ya procesadas")
    ap.add_argument("--level", type=int, default=9, help="nivel de compresion gzip (1-9)")
    args = ap.parse_args()

    stamp = hashlib.sha256(("%s|%d" % (DATA_VERSION, os.path.getsize(args.source))).encode()).hexdigest()
    cache = None
    if args.cache and os.path.exists(args.cache) and os.path.getmtime(args.cache) >= os.path.getmtime(args.source):
        try:
            with open(args.cache, "rb") as fh:
                saved = pickle.load(fh)
            if saved.get("stamp") == stamp:
                cache = saved
        except Exception:  # cache ilegible: se recalcula
            cache = None
    if cache:
        entries, text_map, models_meta, meta = cache["entries"], cache["texts"], cache["models"], cache["meta"]
    else:
        index, texts, meta = load_v3(args.source)
        entries, text_map, models_meta = build_entries(index, texts, meta)
        if args.cache:
            with open(args.cache, "wb") as fh:
                pickle.dump({"stamp": stamp, "entries": entries, "texts": text_map, "models": models_meta, "meta": meta}, fh, protocol=4)

    if args.limit:
        # Muestra representativa: las mejores fichas de cada tipo y categoria.
        pick, seen = [], collections.Counter()
        for w in entries:
            key = (w["y"], w["c"])
            if "o" not in w and seen[key] < max(1, args.limit // 28):
                seen[key] += 1
                pick.append(w)
                for vid in w.get("v", []):
                    pick.append(next(x for x in entries if x["id"] == vid))
        entries = pick[:args.limit + 200]

    if args.dump:
        os.makedirs(args.dump, exist_ok=True)
        json.dump(entries, open(os.path.join(args.dump, "index.json"), "w", encoding="utf-8"), ensure_ascii=False)
        json.dump({w["id"]: text_map[w["id"]] for w in entries},
                  open(os.path.join(args.dump, "texts.json"), "w", encoding="utf-8"), ensure_ascii=False)

    if args.stats:
        canon = [w for w in entries if "o" not in w]
        print("fichas:", len(entries), "| canonicas:", len(canon), "| variantes:", len(entries) - len(canon))
        print("titulos regenerados:", sum(1 for w in entries if "titulo" in w["f"]),
              "| titulos unicos:", len({w["t"] for w in entries}))
        print("tipos:", collections.Counter(w["y"] for w in entries).most_common())
        print("categorias:", collections.Counter(w["c"] for w in entries).most_common())
        print("tecnicas:", collections.Counter(t for w in entries for t in w["k"]).most_common())
        print("banderas:", collections.Counter(f for w in entries for f in w["f"]).most_common())
        sc = sorted(w["s"] for w in entries)
        print("puntuacion: min", sc[0], "mediana", sc[len(sc) // 2], "max", sc[-1])
        print("sin tecnicas:", sum(1 for w in entries if not w["k"]))

    packed = {}
    idx_b64, idx_raw = pack(entries, args.level)
    packed["index"] = idx_b64
    block, size, n = {}, 0, 0
    raw_total = idx_raw
    for w in entries:
        t = text_map[w["id"]]
        if size and size + len(t) > 1_400_000:
            b64, r = pack(block, args.level)
            packed["text-%03d" % n] = b64
            raw_total += r
            n += 1
            block, size = {}, 0
        block[w["id"]] = t
        size += len(t)
    if block:
        b64, r = pack(block, args.level)
        packed["text-%03d" % n] = b64
        raw_total += r

    canon = sum(1 for w in entries if "o" not in w)
    meta_out = {
        "name": "JailHub", "version": 4,
        "generatedAt": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
        "sourceGeneratedAt": meta.get("generatedAt", ""),
        "total": len(entries), "canonical": canon, "variants": len(entries) - canon,
        "sourceCount": meta.get("sourceCount"), "sourcesWithPrompts": meta.get("sourcesWithPrompts"),
        "types": TYPES, "categories": CATEGORIES, "languages": LANGUAGES, "flags": FLAGS,
        "models": models_meta,
        "techniques": [{"id": t[0], "label": t[1], "desc": t[2]} for t in TECHNIQUES],
    }

    html = open(args.source, encoding="utf-8", errors="strict").read()
    fonts = extract_fonts(html)
    js_parts = sorted(f for f in os.listdir(APP_DIR) if re.fullmatch(r"\d\d-.*\.js", f))
    app_js = "\n".join(read_app(f) for f in js_parts)
    fflate = read_app("vendor-fflate.js")

    tpl = read_app("index.template.html")
    css = read_app("styles.css")
    packed_js = "window.JAILHUB_PACKED=" + json.dumps(packed, separators=(",", ":")).replace("</", "<\\/") + ";"
    meta_js = "window.JAILHUB_META=" + json.dumps(meta_out, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/") + ";"
    out = tpl
    for key, value in (("/*__FONTS__*/", fonts), ("/*__CSS__*/", css), ("__META__", meta_js),
                       ("__PACKED__", packed_js), ("/*__FFLATE__*/", fflate), ("/*__APP__*/", app_js)):
        parts = out.split(key)
        if len(parts) != 2:
            raise SystemExit("el marcador %s debe aparecer exactamente una vez en la plantilla" % key)
        out = parts[0] + value + parts[1]
    with open(args.output, "w", encoding="utf-8") as fh:
        fh.write(out)
    print("escrito %s: %.1f MB | fichas %d | texto %.1f MB | bloques %d | fuentes %s" % (
        args.output, os.path.getsize(args.output) / 1e6, len(entries), raw_total / 1e6,
        len(packed) - 1, "sí" if fonts else "no (tipografía del sistema)"))


if __name__ == "__main__":
    main()
