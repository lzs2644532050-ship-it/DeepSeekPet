extends "res://scripts/p14_preferences.gd"

func _init() -> void:
    path="user://desktop_p15.cfg"

func restore(pet: Node) -> void:
    var destination := path
    if not FileAccess.file_exists(path):
        path="user://desktop_p14_test.cfg" if pet.dev else "user://desktop_p14.cfg"
    super(pet)
    path=destination
    pet.pivot.rotation=Vector3(0.,pet.pivot.rotation.y,0.)

func save(pet: Node) -> Error:
    var cfg := ConfigFile.new()
    var values := {
        "version":SCHEMA, "position":pet.window.position, "edge":pet.window.size.x,
        "pin":pet.window.always_on_top, "follow":pet.follow_pointer,
        "expression":pet.expression, "tail_b":pet.b_tail.visible,
        "rotation":Vector2(0.,pet.pivot.rotation.y),
        "autonomy":pet.brain.enabled, "activity_level":int(pet.brain.level),
        "auto_sleep":pet.brain.auto_sleep, "sleep_seconds":int(pet.sleep_after),
        "physics_mode":int(pet.body.mode), "physics_strength":int(pet.body.strength),
        "grounded":pet.body.grounded
    }
    for key in values: cfg.set_value("pet",key,values[key])
    var result := cfg.save(path+".tmp")
    if result==OK:
        result = DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),
            ProjectSettings.globalize_path(path))
    message = "" if result==OK else "设置未保存，请检查本地存储"
    if result==OK: writes+=1
    else: push_warning(message+" "+error_string(result))
    return result
