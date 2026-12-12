#!/usr/bin/env python3
"""Formatea un diseño de ruta de rally (JSON) para que sea legible y dé diffs pequeños.

Un elemento de trazado por línea; pares numéricos (perfil, rasantes) agrupados.

    python3 tools/dev/format_rally_design.py core/track_data/rally/valle_andino.json
"""
import json
import sys

WIDTH = 110


def fmt(o, ind=0):
    one = json.dumps(o, ensure_ascii=False)
    expand_dict = isinstance(o, dict) and ("elements" in o or "sectors" in o)
    if not isinstance(o, (list, dict)) or (len(one) + ind * 4 < WIDTH and not expand_dict):
        return one
    pad = "\t" * (ind + 1)
    end = "\t" * ind
    if isinstance(o, dict):
        rows = [pad + json.dumps(k, ensure_ascii=False) + ": " + fmt(v, ind + 1) for k, v in o.items()]
        return "{\n" + ",\n".join(rows) + "\n" + end + "}"
    numeric_rows = all(
        isinstance(x, list) and len(json.dumps(x)) < 60 and not any(isinstance(y, (dict, str)) for y in x)
        for x in o
    )
    if numeric_rows:
        rows, line = [], []
        for x in o:
            line.append(json.dumps(x))
            if len(line) == 6:
                rows.append(", ".join(line))
                line = []
        if line:
            rows.append(", ".join(line))
        return "[\n" + ",\n".join(pad + r for r in rows) + "\n" + end + "]"
    return "[\n" + ",\n".join(pad + fmt(v, ind + 1) for v in o) + "\n" + end + "]"


for path in sys.argv[1:]:
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    with open(path, "w", encoding="utf-8") as f:
        f.write(fmt(data) + "\n")
