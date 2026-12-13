"""Segunda ronda: qué parte del audio provoca la caída (solo en la CI)."""
import pathlib, sys
v = sys.argv[1]
audio = ["presentation/audio/engine_audio.gd", "presentation/audio/vehicle_fx_audio.gd", "presentation/audio/storm_audio.gd"]
WAV = ("var silent := AudioStreamWAV.new()\n\tvar data := PackedByteArray()\n\tdata.resize(4410)\n"
       "\tsilent.data = data\n\tsilent.loop_mode = AudioStreamWAV.LOOP_FORWARD\n\tsilent.loop_end = 4410\n\tstream = silent")
PLAY = "\tplay()\n\tplayback = get_stream_playback() as AudioStreamGeneratorPlayback\n"
for name in audio:
    p = pathlib.Path(name)
    s = p.read_text(encoding="utf-8")
    if v == "sin-play":
        assert PLAY in s, name
        s = s.replace(PLAY, "")
    elif v == "sin-escribir":
        assert "playback.push_frame(Vector2(sample, sample))" in s, name
        s = s.replace("playback.push_frame(Vector2(sample, sample))", "pass")
    elif v == "sonido-fijo":
        assert "stream = generator" in s, name
        s = s.replace("stream = generator", WAV)
    p.write_text(s, encoding="utf-8", newline="\n")
