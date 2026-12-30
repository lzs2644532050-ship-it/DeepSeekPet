extends "res://scripts/p10_preferences.gd"

const Brain := preload("res://scripts/p13_brain.gd")
const TIMES := [30,60,120,180,300,600,900,1800]

func _init() -> void:
    path = "user://desktop_p13.cfg"

func restore(pet: Node) -> void:
    # Import the last P12 desktop once. Never write to P12's shared file.
    if not FileAccess.file_exists(path):
        var destination := path
        path = FILE
        super(pet)
        path = destination
        return
    super(pet)
    if not message.is_empty(): return
    var cfg := ConfigFile.new()
    if cfg.load(path)!=OK: return
    pet.brain.enabled = _value(cfg,"autonomy",true)
    pet.brain.auto_sleep = _value(cfg,"auto_sleep",true)
    var level: int = _value(cfg,"activity_level",1)
    pet.brain.level = (level if level in [0,1,2] else 1) as Brain.Level
    var seconds: int = _value(cfg,"sleep_seconds",180)
    pet.sleep_after = float(seconds if seconds in TIMES else 180)

func save(pet: Node) -> Error:
    var cfg := ConfigFile.new()
    var values := {
        "version":SCHEMA, "position":pet.window.position, "edge":pet.window.size.x,
        "pin":pet.window.always_on_top, "follow":pet.follow_pointer,
        "expression":pet.expression, "tail_b":pet.b_tail.visible,
        "rotation":Vector2(pet.pivot.rotation.x,pet.pivot.rotation.y),
        "autonomy":pet.brain.enabled, "activity_level":int(pet.brain.level),
        "auto_sleep":pet.brain.auto_sleep, "sleep_seconds":int(pet.sleep_after)
    }
    for key in values: cfg.set_value("pet",key,values[key])
    var result := cfg.save(path+".tmp")
    if result == OK:
        result = DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),
            ProjectSettings.globalize_path(path))
    message = "" if result==OK else "设置未保存，请检查本地存储"
    if result != OK: push_warning(message+" "+error_string(result))
    return result
