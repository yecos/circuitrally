#!/usr/bin/env python3
"""Impide dependencias directas entre departamentos.

presentation/ y gameplay/ no se conocen entre sí, y core/ no depende de ninguno salvo
core/integration/, que los une. Los datos pasan por los contratos de core/contracts/.
"""
import pathlib
import re
import sys

FORBIDDEN = {
    "presentation": ("gameplay", "core/integration"),
    "gameplay": ("presentation", "core/integration"),
    "core": ("presentation", "gameplay", "core/integration"),
    "tests/gameplay": ("presentation", "core/integration"),
}


def code_only(line):
    """Quita comentarios y cadenas, conservando las rutas res://."""
    paths = " ".join(re.findall(r'"(res://[^"]*)"', line))
    return re.sub(r'"(?:\\.|[^"\\])*"', '""', line).split("#", 1)[0] + " " + paths


def main():
    sources = [p for root in ("presentation", "gameplay", "core", "tests") for p in pathlib.Path(root).rglob("*.gd")]
    classes = {}
    for path in sources:
        match = re.search(r"^class_name\s+(\w+)", path.read_text(encoding="utf-8"), re.MULTILINE)
        if match:
            classes[match.group(1)] = path.as_posix()
    errors = []
    for path in sources:
        name = path.as_posix()
        if name.startswith("core/integration/"):
            continue
        for module, targets in FORBIDDEN.items():
            if not name.startswith(module + "/"):
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                code = code_only(line)
                used = {classes[word] for word in re.findall(r"\w+", code) if word in classes}
                used |= set(re.findall(r"res://([\w./]+)", code))
                for target in sorted(used):
                    if target.startswith(tuple(t + "/" for t in targets)):
                        errors.append(f"{name}:{number}: {module}/ no puede usar {target}")
    for error in errors:
        print(f"ERROR {error}")
    print(f"Arquitectura: {len(sources)} scripts, {len(classes)} clases, {len(errors)} dependencias prohibidas")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
