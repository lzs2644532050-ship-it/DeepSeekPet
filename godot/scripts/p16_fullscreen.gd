extends RefCounted

# Read a nonblocking byte stream only when the feature is enabled.
var pipe: Dictionary={}
var remaining:=0.
var received:=false
var error:=false

func stop() -> void:
    if not pipe.is_empty():
        pipe.stdio.close()
        pipe.clear()
    received=false
    error=false
    remaining=0.

func sample(enabled: bool,dt: float,previous: bool) -> bool:
    if not enabled:
        if not pipe.is_empty() or error: stop()
        return false
    remaining-=dt
    if remaining>0. or error: return previous
    remaining=.33
    if pipe.is_empty():
        var path:=ProjectSettings.globalize_path("res://../tools/P16Foreground.exe").simplify_path()
        if FileAccess.file_exists(path):
            pipe=OS.execute_with_pipe(path,[str(OS.get_process_id())],false)
    if pipe.is_empty() or not OS.is_process_running(pipe.pid):
        error=true
        return true
    var bytes:PackedByteArray=pipe.stdio.get_buffer(32)
    if bytes.is_empty(): return previous if received else true
    received=true
    return bytes[-1]==49
