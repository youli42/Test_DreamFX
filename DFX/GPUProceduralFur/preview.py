"""Optional PIE launcher and screenshot harness. Gameplay lives in the map's controller."""
from pathlib import Path
import time
import traceback
import unreal as ue

if "-FurPreview" not in ue.SystemLibrary.get_command_line():
    raise RuntimeError("请使用 preview.ps1 启动。")

capture = "-FurCapture" in ue.SystemLibrary.get_command_line()
output = Path(ue.Paths.project_dir()).resolve() / "Saved"
editor = ue.get_editor_subsystem(ue.UnrealEditorSubsystem)
levels = ue.get_editor_subsystem(ue.LevelEditorSubsystem)
gameplay = ue.GameplayStatics
assert editor.get_editor_world().get_name() == "L_GPUProceduralFurDemo"
ue.EditorPythonScripting.set_keep_python_script_alive(True)
levels.editor_request_begin_play()
started = time.monotonic()
playing = False
frame = 0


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
            if frame < 3 and elapsed > (5,9,14)[frame]:
                path = (output / ("FoxIdle.png","FoxBrush.png","FoxSide.png")[frame]).as_posix()
                ue.SystemLibrary.execute_console_command(game, f'HighResShot 2 filename="{path}"')
                frame += 1
            if elapsed > 16:
                finish()
    except Exception:
        ue.log_error(traceback.format_exc())
        finish()


handle = ue.register_slate_post_tick_callback(tick)
