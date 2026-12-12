#!/usr/bin/env python3
"""Detecta cambios en archivos cuyo responsable es el otro departamento.

Uso: check_ownership.py --base origin/main --actor CUENTA_GITHUB [--labels a,b] [--body-env VARIABLE]

Termina con error si hay cambios cruzados sin coordinar. Se coordinan con la etiqueta
"coordinado" en el PR o con una línea "Coordinación: #123" en su descripción.
La fuente de responsables es .github/CODEOWNERS.
"""
import argparse
import fnmatch
import os
import re
import subprocess
import sys

COORDINATION = re.compile(r"^\W*coordinaci[oó]n\W*\s*#\d+", re.IGNORECASE | re.MULTILINE)


def load_rules(path=".github/CODEOWNERS"):
    rules = []
    for line in open(path, encoding="utf-8"):
        line = line.split("#", 1)[0].split()
        if line:
            rules.append((line[0], [owner.lstrip("@").lower() for owner in line[1:]]))
    return rules


def matches(pattern, path):
    if pattern == "*":
        return True
    anchored = pattern.lstrip("/")
    if anchored.endswith("/"):
        return path.startswith(anchored)
    return fnmatch.fnmatchcase(path, anchored) or path.startswith(anchored + "/")


def owners_of(path, rules):
    result = []
    for pattern, owners in rules:
        if matches(pattern, path):
            result = owners
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", required=True)
    parser.add_argument("--actor", required=True)
    parser.add_argument("--labels", default="")
    parser.add_argument("--body-env", default="")
    args = parser.parse_args()
    actor = args.actor.lower()

    # --no-renames: mover un archivo ajeno también cuenta como modificarlo.
    changed = subprocess.run(
        ["git", "diff", "--name-only", "--no-renames", "-z", f"{args.base}...HEAD"],
        check=True, capture_output=True).stdout.decode("utf-8").split("\0")
    rules = load_rules()
    own, shared, crossed = [], [], []
    for path in filter(None, changed):
        owners = owners_of(path, rules)
        (shared if len(owners) != 1 else own if owners == [actor] else crossed).append(path)

    print(f"Cambios de {args.actor}: {len(own)} propios, {len(shared)} compartidos, {len(crossed)} del otro departamento")
    for path in shared:
        print(f"  compartido  {path}")
    for path in crossed:
        print(f"  CRUZADO     {path}  ({', '.join(owners_of(path, rules))})")
    if not crossed:
        return 0
    if "coordinado" in [label.strip() for label in args.labels.split(",")]:
        print("Coordinado mediante la etiqueta 'coordinado'.")
        return 0
    if COORDINATION.search(os.environ.get(args.body_env, "") if args.body_env else ""):
        print("Coordinado mediante la descripción del PR.")
        return 0
    print("\nEste cambio toca archivos del otro departamento. Opciones:\n"
          "  1. Retirar esos archivos del PR.\n"
          "  2. Acordarlo en un issue y añadir 'Coordinación: #NÚMERO' a la descripción del PR.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
