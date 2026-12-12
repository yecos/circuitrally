#!/usr/bin/env python3
"""Comprueba referencias res://, archivos .uid y capitalización exacta de rutas.

Windows ignora mayúsculas y minúsculas; Linux y los juegos exportados no. Por eso se
compara contra la lista exacta de archivos versionados en Git y no contra el disco.
"""
import re
import subprocess
import sys

REFERENCE = re.compile(r'res://([^"\'\s)<>|*]+)')
UID = re.compile(r"uid://[a-z0-9]+")
TEXT = (".gd", ".tscn", ".tres", ".godot", ".cfg", ".import")
# Estas rutas se comprueban en tiempo de ejecución porque pueden no existir.
OPTIONAL = {"core/integration/track_assembly.gd"}


def main() -> int:
    listed = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
        check=True, capture_output=True).stdout.decode("utf-8")
    files = {name for name in listed.split("\0") if name}
    deleted = subprocess.run(["git", "ls-files", "-z", "--deleted"], check=True,
                             capture_output=True).stdout.decode("utf-8")
    files -= set(deleted.split("\0"))
    directories = {name.rsplit("/", i)[0] for name in files for i in range(1, name.count("/") + 1)}
    errors, references, uids = [], 0, {}

    lowered = {}
    for name in files:
        other = lowered.setdefault(name.lower(), name)
        if other != name:
            errors.append(f"{name}: solo se diferencia en mayúsculas de {other}")

    for name in sorted(files):
        if name.endswith(".uid"):
            uid = open(name, encoding="utf-8").read().strip()
            if uid in uids:
                errors.append(f"{name}: UID duplicado con {uids[uid]}")
            uids[uid] = name
            if name[:-4] not in files:
                errors.append(f"{name}: .uid huérfano, falta {name[:-4]}")
        if name.endswith(".gd") and name + ".uid" not in files:
            errors.append(f"{name}: falta su archivo .uid (abrir el proyecto en Godot lo genera)")
        if name.endswith(".import"):
            match = UID.search(open(name, encoding="utf-8").read())
            if match:
                uids[match.group()] = name
            if name[:-7] not in files:
                errors.append(f"{name}: .import huérfano, falta {name[:-7]}")
        if name.endswith((".glb", ".gltf", ".png", ".jpg", ".wav", ".ogg", ".mp3")) and name + ".import" not in files:
            errors.append(f"{name}: falta su archivo .import")
        if name.endswith((".tscn", ".tres")):
            match = re.match(r"\[gd_\w+[^\]]*uid=\"(uid://[a-z0-9]+)\"", open(name, encoding="utf-8").read())
            if match:
                uids[match.group(1)] = name

    for name in sorted(files):
        if not name.endswith(TEXT):
            continue
        for number, line in enumerate(open(name, encoding="utf-8"), 1):
            for path in REFERENCE.findall(line):
                path = path.split("::")[0].rstrip("/.,;:")
                if not path or path.startswith(".godot/") or path in OPTIONAL or "%" in path:
                    continue
                references += 1
                if path not in files and path not in directories:
                    hint = lowered.get(path.lower())
                    detail = f" (¿{hint}?)" if hint else ""
                    errors.append(f"{name}:{number}: no existe res://{path}{detail}")
            if name.endswith((".tscn", ".tres", ".godot")) and "ext_resource" in line:
                match = UID.search(line)
                if match and match.group() not in uids:
                    errors.append(f"{name}:{number}: UID desconocido {match.group()}")

    for error in errors:
        print(f"ERROR {error}")
    print(f"Recursos: {len(files)} archivos, {references} referencias res://, {len(errors)} errores")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
