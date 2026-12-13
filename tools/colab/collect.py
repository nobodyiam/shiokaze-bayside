"""Generate capture-only versions of the existing Godot tools in a scratch game copy."""

import argparse
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Check Godot baker before patching {old!r}")
    return text.replace(old, new)


def collect(work):
    if work.resolve() == ROOT or not (work / "project.godot").is_file():
        raise ValueError("Use a separate game copy")
    source = (ROOT / "tools/bake_port_reflections.gd").read_text()
    source = replace(
        source,
        "root.add_child(game)",
        'game.display_settings_path = game.profiles.path+".cfg"\n\troot.add_child(game)',
    )
    source = replace(
        source,
        'if "--portal-light" in args or "--ferry" in args or "--bridge-water" in args:\n\t\tgame.primed_port_modes',
        "game.primed_port_modes",
    )
    source = replace(source, '\tvar sky_only := "--open-sky" in args\n', "")
    source = replace(
        source,
        "for night in ([] if sky_only else [false,true]):",
        "for night in [false,true]:",
    )
    source = (
        source[: source.index("\tif not sky_only:")]
        + source[source.index("\t# The S30 intersects") :]
    )
    source = replace(
        source,
        "\t\t\tvar pano := await _probe(game,PROBES[probe])",
        """\t\t\tawait _probe(game,PROBES[probe],args[0].path_join("%s-%s"%[probe,"moon" if night else "dusk"]))""",
    )
    source = (
        source[: source.index('\t\t\tvar name := "%s-%s.jpg"')]
        + """\t\t\tprint("Captured ",probe," ",night)
\tgame.harbor_track.set_weather(game.Profiles.Weather.SUNNY,game.port_sky.sky_material)
\tfor probe: String in PROBES:
\t\tawait _probe(game,PROBES[probe],args[0].path_join(probe+"-sunny"))
\t\tprint("Captured ",probe," sunny")
\tgame.free()
\tquit()

"""
        + source[source.index("func _probe") :]
    )
    source = replace(
        source,
        "func _probe(game, station: float) -> Image:",
        "func _probe(game, station: float, stem: String) -> void:",
    )
    source = replace(
        source,
        "return _panorama(faces,axes)",
        """for i in faces.size():
\t\tif faces[i].get_size()!=Vector2i(FACE,FACE) or faces[i].save_png(stem+"-%d.png"%i)!=OK:
\t\t\tpush_error("Invalid face size or destination")
\t\t\tquit(2)
\t\t\treturn""",
    )
    # Render the eight separate ship and quay slabs at twice their runtime resolution.
    for a, b in [
        ("1024,256", "2048,512"),
        ("1024,2048", "2048,4096"),
        ("0,256*i", "0,512*i"),
    ]:
        source = replace(source, a, b)
    # Use the same prepared waterline as the production baker when capturing paint probes.
    source = replace(
        source,
        "var atlas := waterline.duplicate() as Image",
        "var atlas := waterline.duplicate() as Image\n\t\tatlas.resize(1024,2048,Image.INTERPOLATE_BILINEAR)",
    )
    (work / "collect.gd").write_text(source)
    for script in ("compare.gd", "geometry.gd"):
        shutil.copyfile(ROOT / "tools/colab" / script, work / script)
    # MR and R normally export directly to GLB. Keep an editable staging copy.
    garage = work / "tools/garage"
    builder = (ROOT / "tools/garage/build.py").read_text()
    builder = replace(
        builder,
        "    if car not in (MR, HATCH):\n        bpy.ops.wm.save_as_mainfile",
        "    bpy.ops.wm.save_as_mainfile",
    )
    builder = (
        builder[: builder.index("    if car is Z:\n        from s30_mirror")]
        + builder[builder.index('\nif __name__ == "__main__"') :]
    )
    (garage / "extras.py").write_text(builder)
    cpu = (ROOT / "tools/harbor/portal_light.py").read_text()
    cpu = replace(cpu, "beam, energy, 12))", "beam, energy, 14))")
    (work / "portal-hq.py").write_text(
        replace(cpu, "for _ in range(2):", "for _ in range(4):")
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    collect(parser.parse_args().work)
