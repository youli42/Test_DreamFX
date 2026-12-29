"""Optional PIE launcher and screenshot harness. Gameplay lives in the map's controller."""
from pathlib import Path
import time
import traceback
import unreal as ue

if "-FurPreview" not in ue.SystemLibrary.get_command_line():
    raise RuntimeError("请使用 preview.ps1 启动。")

capture = "-FurCapture" in ue.SystemLibrary.get_command_line()
native = "-FurNativeCapture" in ue.SystemLibrary.get_command_line()
output = Path(ue.Paths.project_dir()).resolve() / "Saved"
if native:
    output = output / "FoxNative"
    output.mkdir(exist_ok=True)
editor = ue.get_editor_subsystem(ue.UnrealEditorSubsystem)
levels = ue.get_editor_subsystem(ue.LevelEditorSubsystem)
gameplay = ue.GameplayStatics
assert editor.get_editor_world().get_name() == "L_GPUProceduralFurDemo"
ue.EditorPythonScripting.set_keep_python_script_alive(True)
levels.editor_request_begin_play()
started = time.monotonic()
playing = False
frame = 0
shots = [(1.8, "Blow"), (5, "Idle"), (6.1, "Hold"), (9, "Brush"), (10.6, "Wind"), (14, "Side"), (16, "Ear"), (18, "Face"),
         (22.3, "Amber"), (23.9, "Rose"), (26, "Ice"), (28, "Tangent"), (31, "Restored")]
coats = {"Amber": (1, 16384), "Rose": (2, 16384), "Ice": (3, 5469), "Tangent": (4, 5469)}


def finish():
    ue.unregister_slate_post_tick_callback(handle)
    if editor.get_game_world():
        levels.editor_request_end_play()
    ue.EditorPythonScripting.set_keep_python_script_alive(False)


def tick(dt):
    global playing, frame
    try:
        game = editor.get_game_world()
        player = gameplay.get_player_controller(game, 0) if game else None
        if not player:
            if playing or time.monotonic()-started > 90:
                finish()
            return
        if not playing:
            assert isinstance(player, ue.FoxDemoController), player.get_class().get_name()
            subject = gameplay.get_all_actors_with_tag(game, ue.Name("FoxSubject"))[0]
            assert subject.get_component_by_class(ue.NiagaraComponent).is_active()
            if capture:
                ue.SystemLibrary.execute_console_command(game, "DisableAllScreenMessages")
            playing = True
        if capture:
            elapsed = gameplay.get_time_seconds(game)
            if frame < len(shots) and elapsed > shots[frame][0]:
                name = shots[frame][1]
                subject = gameplay.get_all_actors_with_tag(game, ue.Name("FoxSubject"))[0]
                fx = subject.get_component_by_class(ue.NiagaraComponent)
                camera = gameplay.get_all_actors_with_tag(game, ue.Name("FoxCamera"))[0]
                offset = camera.get_actor_location() - subject.get_actor_location()
                palette = fx.get_variable_float("User.Palette")[0]
                count = fx.get_variable_int("User.GuideCount")[0]
                assert (palette, count) == coats.get(name, (0, 8192)), (name, palette, count)
                pressure = fx.get_variable_float("User.Pressure")[0]
                gust = fx.get_variable_float("User.Gust")[0]
                eyes = fx.get_variable_vec3("User.Expression")[0]
                ue.log(f"FoxDemo {name} palette={palette} guides={count} pressure={pressure} gust={gust} eyes={eyes}")
                assert (pressure > 0) == (name in ("Brush", "Hold")), name
                assert (gust > 0.5) == (name in ("Blow", "Wind")), name
                if name in ("Idle", "Face"):
                    assert gust == 0 and eyes.x == eyes.y == eyes.z == 0, "Interaction did not settle"
                if name == "Hold":
                    stroke = fx.get_variable_vec3("User.Stroke")[0]
                    assert stroke.x == stroke.y == stroke.z == 0, stroke
                if name == "Brush":
                    assert eyes.x > 0.8, eyes
                elif name in ("Blow", "Wind"):
                    assert eyes.z > 0.8, eyes
                elif name == "Side":
                    assert offset.x < -80, "Orbit did not move"
                elif name == "Ear":
                    assert offset.z > 35 and offset.y < 130, offset
                elif name == "Face":
                    assert abs(offset.z) < 15 and offset.y < 135, offset
                path = (output / f"Fox{name}.png").as_posix()
                # Preserve the live temporal history when reviewing fine hair coverage.
                command = "Shot -nosuffix" if native else "HighResShot 2"
                ue.SystemLibrary.execute_console_command(game, f'{command} filename="{path}"')
                frame += 1
            if elapsed > 33:
                finish()
    except Exception:
        ue.log_error(traceback.format_exc())
        finish()


handle = ue.register_slate_post_tick_callback(tick)
