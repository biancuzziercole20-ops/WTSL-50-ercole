"""Traduzione meccanica MQL5 -> C++ per il controllo con g++ su mt5_shim.hpp.

Copre solo i costrutti usati dall'EA: input, #define di stringhe, letterali D'...',
array dinamici e parametri array, prototipi per le funzioni usate prima della
definizione. Controlla anche che ogni StringFormat/PrintFormat abbia tanti argomenti
quanti specificatori di formato.
"""
import calendar
import re
import sys

CONTROL = {"if", "for", "while", "switch", "return", "else", "do", "sizeof"}


def _split_args(s: str):
    """Divide gli argomenti di una chiamata (stringa senza parentesi esterne)."""
    args, depth, cur, i, q = [], 0, "", 0, None
    while i < len(s):
        c = s[i]
        if q:
            cur += c
            if c == "\\":
                cur += s[i + 1]
                i += 1
            elif c == q:
                q = None
        elif c in "\"'":
            q = c
            cur += c
        elif c in "([{":
            depth += 1
            cur += c
        elif c in ")]}":
            depth -= 1
            cur += c
        elif c == "," and depth == 0:
            args.append(cur.strip())
            cur = ""
        else:
            cur += c
        i += 1
    if cur.strip():
        args.append(cur.strip())
    return args


def _call_body(src: str, start: int):
    """Restituisce il testo tra la parentesi aperta in start e la sua chiusura."""
    depth, i, q = 0, start, None
    while i < len(src):
        c = src[i]
        if q:
            if c == "\\":
                i += 1
            elif c == q:
                q = None
        elif c in "\"'":
            q = c
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return src[start + 1:i]
        i += 1
    return None


def check_formats(src: str):
    problems = []
    for m in re.finditer(r"\b(StringFormat|PrintFormat)\s*\(", src):
        body = _call_body(src, m.end() - 1)
        if body is None:
            continue
        args = _split_args(body)
        fmt_parts = re.findall(r'"((?:[^"\\]|\\.)*)"', args[0]) if args else []
        if not fmt_parts or not args[0].lstrip().startswith('"'):
            continue
        fmt = "".join(fmt_parts)
        specs = re.findall(r"%(?:%|[-+ #0]*\d*(?:\.\d+)?(?:I64|l|ll|h)?[diouxXeEfgGcs])", fmt)
        n = sum(1 for s in specs if s != "%%")
        if n != len(args) - 1:
            line = src.count("\n", 0, m.start()) + 1
            problems.append(f"riga {line}: {m.group(1)} con {n} specificatori e {len(args) - 1} argomenti")
    return problems


def translate(src: str) -> str:
    out = []
    for line in src.splitlines():
        s = line.strip()
        if s.startswith("#property") or s.startswith("#include <Trade"):
            out.append("")
            continue
        if re.match(r"input\s+group\b", s):
            out.append("")
            continue
        line = re.sub(r"^input\s+", "const ", line)
        m = re.match(r'#define\s+(\w+)\s+("(?:[^"\\]|\\.)*")\s*$', s)
        if m:
            line = f"#define {m.group(1)} std::string({m.group(2)})"
        out.append(line)
    cpp = "\n".join(out)

    def dlit(m):
        y, mo, d = int(m.group(1)), int(m.group(2)), int(m.group(3))
        return f"((datetime){calendar.timegm((y, mo, d, 0, 0, 0))})"
    cpp = re.sub(r"D'(\d{4})\.(\d{2})\.(\d{2})'", dlit, cpp)

    # parametri array
    cpp = re.sub(r"\bconst\s+(\w+)\s*&\s*(\w+)\[\]", r"const std::vector<\1> &\2", cpp)
    cpp = re.sub(r"\b(\w+)\s*&\s*(\w+)\[\]", r"std::vector<\1> &\2", cpp)

    # dichiarazioni di array dinamici (anche multiple: double hs[], ls[];)
    def arrdecl(m):
        indent, static, typ, names = m.group(1), m.group(2) or "", m.group(3), m.group(4)
        decl = ", ".join(n.strip()[:-2] for n in names.split(","))
        return f"{indent}{static}std::vector<{typ}> {decl};"
    cpp = re.sub(r"^(\s*)(static\s+)?(\w+)\s+(\w+\[\](?:\s*,\s*\w+\[\])*)\s*;", arrdecl, cpp, flags=re.M)

    # prototipi: le funzioni MQL5 possono essere usate prima della definizione
    lines = cpp.split("\n")
    protos, first_def = [], None
    sig = re.compile(r"^([A-Za-z_][\w]*)\s+([A-Za-z_]\w*)\s*\((.*)\)\s*$")
    for i, line in enumerate(lines):
        m = sig.match(line)
        if not m or m.group(1) in CONTROL or m.group(2) in CONTROL:
            continue
        nxt = next((l for l in lines[i + 1:] if l.strip()), "")
        if nxt.strip() != "{":
            continue
        if first_def is None:
            first_def = i
        protos.append(f"{m.group(1)} {m.group(2)}({m.group(3)});")
        params = _split_args(m.group(3))
        params = [re.sub(r"\s*=\s*.+$", "", p) for p in params]
        lines[i] = f"{m.group(1)} {m.group(2)}({', '.join(params)})"
    if first_def is not None:
        lines[first_def:first_def] = ["// prototipi generati"] + protos + [""]
    return '#include "mt5_shim.hpp"\n' + "\n".join(lines) + "\n"


if __name__ == "__main__":
    text = open(sys.argv[1], encoding="utf-8-sig").read()
    problems = check_formats(text)
    for p in problems:
        print("FORMATO:", p)
    sys.stdout.write(translate(text))
