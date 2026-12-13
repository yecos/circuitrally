"""Aplica una variante del experimento sobre el código (solo en la CI)."""
import pathlib, re, sys
v = sys.argv[1]
audio = ["presentation/audio/engine_audio.gd", "presentation/audio/vehicle_fx_audio.gd", "presentation/audio/storm_audio.gd"]
for name in audio:
    p = pathlib.Path(name)
    s = p.read_text(encoding="utf-8")
    if v == "sin-audio":
        s, n = re.subn(r"(func _ready\(\) -> void:\n)", r"\1\treturn\n", s)
        assert n == 1, name
    elif v == "cierre-audio":
        assert "_exit_tree" not in s, name
        s += "\nfunc _exit_tree() -> void:\n\tplayback = null\n\tstop()\n\tstream = null\n"
    p.write_text(s, encoding="utf-8", newline="\n")
if v == "espera-larga":
    p = pathlib.Path("core/integration/clean_exit.gd")
    s = p.read_text(encoding="utf-8")
    assert "AUDIO_RELEASE_SEC := 0.25" in s
    p.write_text(s.replace("AUDIO_RELEASE_SEC := 0.25", "AUDIO_RELEASE_SEC := 2.0"), encoding="utf-8", newline="\n")
