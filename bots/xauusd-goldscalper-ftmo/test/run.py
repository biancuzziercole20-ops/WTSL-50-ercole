"""Compila ed esegue le verifiche sulla sezione GSF_PURE dell'EA.

Estrae dal sorgente MQL5 il blocco tra GSF_PURE_BEGIN e GSF_PURE_END, riscrive
soltanto la sintassi degli array dinamici (T &a[] -> MqlArr<T> &a) e lo compila
in C++ con test/gsf_shim.hpp. Le funzioni provate sono quindi quelle dell'EA.
Uso, dalla radice del repository:
    python3 bots/xauusd-goldscalper-ftmo/test/run.py
"""
import os
from pathlib import Path
import re
import subprocess
import tempfile


def main():
    tests = Path(__file__).resolve().parent
    ea = tests.parent / "GoldScalper_FTMO_2Step_Ercole.mq5"
    source = ea.read_text(encoding="utf-8-sig")
    begin = source.index("//==================== GSF_PURE_BEGIN")
    end = source.index("//==================== GSF_PURE_END")
    body = source[begin:end]
    # Parametri array: "const datetime &s[]" / "ulong &ids[]"
    body = re.sub(r"(const\s+)?\b(\w+)\s*&\s*(\w+)\s*\[\s*\]", r"\1MqlArr<\2> &\3", body)
    # Array locali: "string parts[];"
    body = re.sub(r"\b(string|datetime|ulong|double|int|long)\s+(\w+)\s*\[\s*\]\s*;", r"MqlArr<\1> \2;", body)
    with tempfile.TemporaryDirectory() as directory:
        build = Path(directory)
        (build / "pure_body.hpp").write_text(body, encoding="utf-8")
        binary = build / "check_gsf"
        subprocess.run(
            [os.environ.get("CXX", "g++"), "-std=c++17", "-Wall", "-Wno-unused-variable",
             "-I", str(build), "-I", str(tests), str(tests / "check_gsf.cpp"), "-o", str(binary)],
            check=True,
        )
        subprocess.run([str(binary)], check=True, cwd=build)


if __name__ == "__main__":
    main()
