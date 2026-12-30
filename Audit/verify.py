"""Verify repository inputs, publication links and model archives without MATLAB."""
from pathlib import Path
import csv
import hashlib
import json
import re
import zipfile
from xml.etree import ElementTree

root = Path(__file__).resolve().parents[1]
suite = root / "Experiments"


def rows(path):
    with (root / path).open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def inside(base, path):
    target = (base / path).resolve()
    require(target.is_relative_to(root) and target.exists(), f"Missing or invalid path: {path}")
    return target


def main():
    checks = rows("Audit/Inputs.csv")
    require(len(checks) == len({row["File"] for row in checks}) > 150, "Input list")
    for item in checks:
        source = inside(root, item["File"])
        require(hashlib.sha256(source.read_bytes()).hexdigest() == item["SHA256"], source)
        if source.suffix == ".slx":
            with zipfile.ZipFile(source) as model:
                require(model.testzip() is None, source)
                ElementTree.fromstring(model.read("simulink/blockdiagram.xml"))
    experiments = rows("Experiment_Manifest.csv")
    require(len(experiments) == 18, "Report count")
    for item in experiments:
        for key in ["PDF", "Word", "Folder"]:
            inside(root, item[key])
        if item["Baseline"].endswith(".pdf"):
            inside(root, item["Baseline"])
        with zipfile.ZipFile(root / item["Word"]) as doc:
            require(doc.testzip() is None, item["Word"])
        require((root / item["PDF"]).read_bytes().startswith(b"%PDF-"), item["PDF"])
    for index in ("Audit/Captures.csv", "Audit/Offline_Study.csv", "Audit/Entry_Points.csv"):
        for item in rows(index):
            inside(root, item["File"])
    source = (suite / "run_all.m").read_text(encoding="utf-8")
    tests = re.findall(r"^\s*(\d+), '([^']+)', '([^']+)';", source, re.M)
    require([int(i) for i, _, _ in tests] == [1, *range(3,14)], "Suite runner map")
    for i, folder, name in tests:
        path = suite / folder
        runner = (path / (name + ".m")).read_text(encoding="utf-8")
        require(re.search(r"^function\b[^\n]*\b" + name + r"\b",runner,re.M), name)
        require("if nargin==0, mode='offline'; end" in runner, name)
        for suffix in ["", "_RT", "_RT_Jitter"]:
            inside(path, f"templates/T{int(i):02}_Base{suffix}.slx")
    for config in suite.glob("Test_*/Manual/experiment.json"):
        for model in json.loads(config.read_text(encoding="utf-8"))["models"]:
            for key in ("rt","offline"):
                inside(config.parent,model[key]+".slx")
    for md in [*root.glob("*.md"), *root.glob("Documentation/*.md")]:
        for link in re.findall(r"\]\(([^)]+)\)",md.read_text(encoding="utf-8")):
            if not link.startswith(("http:", "https:", "#")):
                inside(md.parent,link.split("#")[0])
    for figure in root.glob("Documentation/figures/*.svg"):
        ElementTree.parse(figure)
    print(f"PASS: {len(checks)} inputs, {len(tests)} automatic experiments, "
          f"{len(experiments)} report pairs and internal links.")


if __name__ == "__main__":
    main()
