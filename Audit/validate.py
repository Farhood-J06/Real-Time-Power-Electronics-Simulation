"""Reproduce the evidence tables in isolation and compare named measurements."""
from pathlib import Path
import csv
import math
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TABLES = ["Captures", "Tracking", "Phasors", "Offline_Study", "Long_Run_Check",
          "Timer_Check", "Original_Table_Check"]


def read(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def equivalent(left, right, tolerance):
    if left == right:
        return True
    try:
        return math.isclose(float(left), float(right), rel_tol=1e-8, abs_tol=tolerance)
    except ValueError:
        return False


def main():
    if not __debug__:
        raise RuntimeError("Run with Python assertions enabled")
    with tempfile.TemporaryDirectory(prefix="dpc-") as directory:
        base = Path(directory)
        audit = base / "Audit"
        audit.mkdir()
        for row in read(ROOT / "Audit/Inputs.csv"):
            path = Path(row["File"])
            if path.is_absolute() or ".." in path.parts:
                raise ValueError(path)
            if path.suffix not in {".mat", ".csv", ".pdf"}:
                continue
            (base / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / path, base / path)
        for name in ["recompute", "readmat", "check_tables", "figures"]:
            shutil.copyfile(ROOT / "Audit" / (name+".py"), audit / (name+".py"))
        env = dict(os.environ, OPENBLAS_NUM_THREADS="1")
        for script in ("recompute.py", "check_tables.py", "figures.py"):
            subprocess.run([sys.executable, "-B", str(audit / script)],
                           check=True, cwd=base, env=env)
        for name in TABLES:
            path = Path("Audit") / (name + ".csv")
            expected, actual = read(ROOT/path), read(base/path)
            if len(expected) != len(actual):
                raise ValueError(f"{name}: row count")
            for number, (a, b) in enumerate(zip(expected, actual), 2):
                if a.keys() != b.keys():
                    raise ValueError(f"{name}: columns")
                for key in a:
                    # At round-off scale different math libraries may change a peak index.
                    if key == "MaxAt_ms" and float(a.get("MaxError") or 1) < 1e-12:
                        continue
                    if name=="Original_Table_Check" and key=="Disposition":
                        if b[key] == "Review":
                            raise ValueError(f"Unresolved table entry {number}")
                        continue
                    tolerance = 1e-9 if name == "Original_Table_Check" else 1e-11
                    if not equivalent(a[key], b[key], tolerance):
                        raise ValueError(f"{path}:{number} {key}: {a[key]} versus {b[key]}")
        for figure in ["control.svg", "timing.svg"]:
            file = Path("Documentation/figures") / figure
            if (ROOT/file).read_bytes() != (base/file).read_bytes():
                raise ValueError(f"Rebuild {figure} with Audit/figures.py")
    print("PASS: seven tables and both README figures match the archived evidence.")


if __name__ == "__main__":
    main()
