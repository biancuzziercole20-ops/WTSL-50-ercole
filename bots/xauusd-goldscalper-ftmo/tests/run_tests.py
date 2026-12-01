"""Test di logica di GoldScalper_FTMO_2Step_Ercole.mq5 senza MetaTrader.

1. Estrae dal sorgente il blocco ==PURE-BEGIN== / ==PURE-END== e lo compila come C++
   insieme a test_pure.cpp (casi numerici, quote, prenotazioni, swap, news, fusi orari).
2. Genera da zoneinfo (Europe/Prague, America/New_York) gli istanti di confronto per i
   cambi d'ora.
3. Compila l'intero EA con g++ sopra uno strato fittizio delle API MT5 (mt5_shim.hpp):
   controllo di sintassi, tipi e argomenti. Non sostituisce la compilazione F7 in MetaEditor.

Uso, dalla radice del repository:
    python3 bots/xauusd-goldscalper-ftmo/tests/run_tests.py
"""
import datetime as dt
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from zoneinfo import ZoneInfo

TESTS = Path(__file__).resolve().parent
EA = TESTS.parent / "GoldScalper_FTMO_2Step_Ercole.mq5"
CXX = os.environ.get("CXX", "g++")
UTC = dt.timezone.utc


def pure_block(source: str) -> str:
    m = re.search(r"//==PURE-BEGIN==(.*?)//==PURE-END==", source, re.S)
    if not m:
        sys.exit("blocco PURE non trovato nel sorgente")
    body = m.group(1)
    # Parametri array MQL5 -> std::vector
    body = re.sub(r"const\s+(\w+)\s*&\s*(\w+)\[\]", r"const std::vector<\1> &\2", body)
    return body


def tz_cases(path: Path) -> None:
    prague = ZoneInfo("Europe/Prague")
    ny = ZoneInfo("America/New_York")
    lines = []

    def off(tz, t):
        return int(dt.datetime.fromtimestamp(t, UTC).astimezone(tz).utcoffset().total_seconds())

    # Offset di Praga ogni ora 1981-2037 e attorno a ogni cambio (T-1 s, T).
    start = int(dt.datetime(1981, 1, 1, tzinfo=UTC).timestamp())
    stop = int(dt.datetime(2038, 1, 1, tzinfo=UTC).timestamp())
    prev = None
    for t in range(start, stop, 3600):
        o = off(prague, t)
        lines.append(f"P {t} {o}")
        if prev is not None and o != prev:
            lines.append(f"P {t - 1} {off(prague, t - 1)}")
        prev = o

    # Ora server FTMO = New York + 7 h (GMT+2 / GMT+3), 1987-2037.
    start = int(dt.datetime(1987, 1, 1, tzinfo=UTC).timestamp())
    prev = None
    for t in range(start, stop, 3600):
        o = off(ny, t) + 7 * 3600
        lines.append(f"S {t} {o}")
        if prev is not None and o != prev:
            lines.append(f"S {t - 1} {off(ny, t - 1) + 7 * 3600}")
        prev = o

    # Ogni giorno 1981-2037: mezzanotte di Praga in UTC e (dal 1987) in ora server FTMO.
    d = dt.date(1981, 1, 2)
    while d < dt.date(2038, 1, 1):
        mid = int(dt.datetime(d.year, d.month, d.day, tzinfo=prague).timestamp())
        key = d.year * 10000 + d.month * 100 + d.day
        srv = mid + off(ny, mid) + 7 * 3600 if d.year >= 1987 else 0
        lines.append(f"D {key} {mid} {srv}")
        d += dt.timedelta(days=1)
    path.write_text("\n".join(lines) + "\n")


def run_pure(source: str, build: Path) -> bool:
    (build / "pure_body.hpp").write_text(pure_block(source))
    tz_cases(build / "tz_cases.txt")
    binary = build / "test_pure"
    subprocess.run([CXX, "-std=c++17", "-O1", "-Wall", "-I", str(build), str(TESTS / "test_pure.cpp"),
                    "-o", str(binary)], check=True)
    return subprocess.run([str(binary)], cwd=build).returncode == 0


def run_shim_compile(source: str, build: Path) -> bool:
    sys.path.insert(0, str(TESTS))
    from mql5_to_cpp import check_formats, translate  # noqa: E402
    problems = check_formats(source)
    for p in problems:
        print("FORMATO:", p)
    print(f"Controllo StringFormat/PrintFormat: {len(problems)} chiamate con argomenti non corrispondenti")
    cpp = translate(source)
    (build / "ea_translated.cpp").write_text(cpp)
    cmd = [CXX, "-std=c++17", "-fsyntax-only", "-Wall", "-Wno-unused-variable", "-Wno-unused-but-set-variable",
           "-Wno-sign-compare", "-Wno-unused-function", "-I", str(TESTS), str(build / "ea_translated.cpp")]
    r = subprocess.run(cmd, capture_output=True, text=True)
    out = (r.stdout + r.stderr).strip()
    errors = len(re.findall(r"error:", out))
    warnings = len(re.findall(r"warning:", out))
    if out:
        print(out[:6000])
    print(f"\nControllo g++ con strato MT5 fittizio: {errors} errori, {warnings} warning")
    return r.returncode == 0 and not problems


def main() -> int:
    source = EA.read_text(encoding="utf-8-sig")
    with tempfile.TemporaryDirectory() as directory:
        build = Path(directory)
        print("### Test delle funzioni pure")
        ok_pure = run_pure(source, build)
        print("\n### Compilazione dell'intero EA con g++ su strato MT5 fittizio")
        ok_shim = run_shim_compile(source, build)
    print("\nEsito:", "OK" if ok_pure and ok_shim else "ERRORI")
    return 0 if ok_pure and ok_shim else 1


if __name__ == "__main__":
    sys.exit(main())
