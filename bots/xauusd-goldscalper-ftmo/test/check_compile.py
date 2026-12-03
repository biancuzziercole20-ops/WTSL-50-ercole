"""Controllo di compilazione dell'intero EA senza MetaEditor.

1. Converte la sintassi propria di MQL5 (input, array dinamici, prototipi,
   letterali D'...') e compila tutto il sorgente in C++ con test/mql5_api.hpp,
   che dichiara con i loro tipi le funzioni, gli enum e le strutture MQL5
   usate. Identificatori sbagliati, proprietà del tipo errato, argomenti e
   tipi incompatibili diventano errori del compilatore.
2. Confronta il numero di specificatori e di argomenti in ogni StringFormat e
   PrintFormat.
3. Segnala strutture passate per valore (in MQL5 solo per riferimento) e
   concatenazioni tra soli letterali.

Non sostituisce F7 in MetaEditor: alcune regole MQL5 non hanno equivalente C++.
Uso, dalla radice del repository:
    python3 bots/xauusd-goldscalper-ftmo/test/check_compile.py
"""
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

KEYWORDS = {"if", "for", "while", "switch", "return", "else", "sizeof"}


def strip_comments_and_strings(code):
    out, i, n = [], 0, len(code)
    while i < n:
        if code.startswith("//", i):
            j = code.find("\n", i)
            i = n if j < 0 else j
            continue
        if code.startswith("/*", i):
            j = code.find("*/", i)
            i = n if j < 0 else j + 2
            continue
        if code[i] in "\"'":
            q = code[i]
            j = i + 1
            while j < n and code[j] != q:
                j += 2 if code[j] == "\\" else 1
            out.append(q + "_" * max(0, j - i - 1) + q)
            i = j + 1
            continue
        out.append(code[i])
        i += 1
    return "".join(out)


def split_args(text):
    """Argomenti di primo livello di una chiamata, text inizia dopo '('."""
    depth, args, cur, i = 0, [], "", 0
    while i < len(text):
        c = text[i]
        if c in "\"'":
            q, j = c, i + 1
            while j < len(text) and text[j] != q:
                j += 2 if text[j] == "\\" else 1
            cur += text[i:j + 1]
            i = j + 1
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                args.append(cur.strip())
                return args
            depth -= 1
        elif c == "," and depth == 0:
            args.append(cur.strip())
            cur = ""
            i += 1
            continue
        cur += c
        i += 1
    return None


def check_formats(code):
    problems = []
    spec = re.compile(r"%[-+ #0]*\d*(?:\.\d+)?(?:I64|ll|l|h)?[diouxXeEfgGcs]")
    for m in re.finditer(r"\b(StringFormat|PrintFormat)\s*\(", code):
        args = split_args(code[m.end():])
        if not args or not args[0].startswith('"'):
            continue
        fmt = re.sub(r'"\s*"', "", args[0])
        fmt = fmt.replace("%%", "")
        want = len(spec.findall(fmt))
        got = len(args) - 1
        if want != got:
            line = code.count("\n", 0, m.start()) + 1
            problems.append(f"riga {line}: {m.group(1)} con {want} specificatori e {got} argomenti")
    return problems


def check_struct_params(code, structs):
    problems = []
    for m in re.finditer(r"^[\w<>]+\s+\w+\s*\(([^;{)]*)\)\s*\{", code, re.M):
        for p in m.group(1).split(","):
            p = p.strip()
            for s in structs:
                if re.match(rf"(const\s+)?{s}\s+\w+$", p):
                    line = code.count("\n", 0, m.start()) + 1
                    problems.append(f"riga {line}: struttura {s} passata per valore")
    return problems


def to_cpp(source):
    code = source.replace("\r\n", "\n")
    code = re.sub(r"^#property .*$", "", code, flags=re.M)
    code = re.sub(r"^#include <Trade\\Trade\.mqh>$", "", code, flags=re.M)
    code = re.sub(r"^input group .*$", "", code, flags=re.M)
    code = re.sub(r"^input\s+", "const ", code, flags=re.M)
    code = re.sub(r"D'(\d{4})\.(\d{2})\.(\d{2})'", r"(datetime)0", code)
    code = re.sub(r"(const\s+)?\b(\w+)\s*&\s*(\w+)\s*\[\s*\]", r"\1MqlArr<\2> &\3", code)

    def decl(m):
        names = re.findall(r"(\w+)\s*\[\s*\]", m.group(2))
        return f"MqlArr<{m.group(1)}> {', '.join(names)};"

    code = re.sub(r"\b([A-Za-z_]\w*)\s+(\w+\s*\[\s*\](?:\s*,\s*\w+\s*\[\s*\])*)\s*;", decl, code)
    code = code.replace("ULONG_MAX", "ULONG_MAX_MQL")

    # Prototipi: in MQL5 una funzione si può chiamare prima della sua definizione.
    pure_end = code.index("GSF_PURE_END")
    first = re.search(r"^int OnInit\(\)", code, re.M).start()
    protos = []
    for m in re.finditer(r"^((?:static\s+)?[\w<>]+)\s+(\w+)\s*\(([^;{)]*)\)\s*\{", code[pure_end:], re.M):
        if m.group(2) in KEYWORDS:
            continue
        params = re.sub(r"\s+", " ", m.group(3)).strip()
        protos.append(f"{m.group(1)} {m.group(2)}({params});")
    return '#include "mql5_api.hpp"\n' + code[:first] + "\n".join(protos) + "\n" + code[first:]


def main():
    tests = Path(__file__).resolve().parent
    ea = tests.parent / "GoldScalper_FTMO_2Step_Ercole.mq5"
    source = ea.read_text(encoding="utf-8-sig")
    bare = strip_comments_and_strings(source)
    structs = re.findall(r"^struct\s+(\w+)", bare, re.M) + [
        "MqlTick", "MqlDateTime", "MqlTradeRequest", "MqlTradeResult", "MqlTradeCheckResult",
        "MqlCalendarValue", "MqlCalendarEvent"]
    problems = check_formats(source.replace("\r\n", "\n")) + check_struct_params(bare, structs)
    for m in re.finditer(r'"[^"\n]*"\s*\+\s*"', bare):
        problems.append(f"riga {bare.count(chr(10), 0, m.start()) + 1}: concatenazione di soli letterali")
    for p in problems:
        print("PROBLEMA", p)

    with tempfile.TemporaryDirectory() as directory:
        cpp = Path(directory) / "ea.cpp"
        cpp.write_text(to_cpp(source), encoding="utf-8")
        cmd = [os.environ.get("CXX", "g++"), "-std=c++17", "-fsyntax-only", "-Wall", "-Wextra",
               "-Wno-unused-parameter", "-Wno-unused-but-set-variable", "-Wno-comment",
               "-I", str(tests), str(cpp)]
        res = subprocess.run(cmd, capture_output=True, text=True)
        out = res.stdout + res.stderr
        print(out.replace(str(cpp), "ea.cpp") if out else "Compilazione C++ del sorgente completo: nessun errore né warning")
        if res.returncode != 0 or problems:
            sys.exit(1)
        if "--keep" in sys.argv:
            print(cpp.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
