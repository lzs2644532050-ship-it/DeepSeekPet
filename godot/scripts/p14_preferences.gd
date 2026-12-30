extends "res://scripts/p13_preferences.gd"

const Physics := preload("res://scripts/p14_motion.gd")
var writes := 0

func _init() -> void:
    path = "user://desktop_p14.cfg"

func restore(pet: Node) -> void:
    if not FileAccess.file_exists(path):
        var destination := path
        path = "user://desktop_p13_test.cfg" if pet.dev else "user://desktop_p13.cfg"
        super(pet) # includes P12 fallback
        path = destination
        return
    super(pet)
    if not message.is_empty(): return
    var cfg := ConfigFile.new()
    if cfg.load(path)!=OK: return
    var mode: int = _value(cfg,"physics_mode",0)
    var strength: int = _value(cfg,"physics_strength",1)
    pet.body.mode = (mode if mode in [0,1] else 0) as Physics.Mode
    pet.body.strength = (strength if strength in [0,1,2] else 1) as Physics.Strength
    # P10's rectangle clamp is useful until the first valid frame. Restore
    # the true origin (including transparent overhang) against that frame.
    var pos: Vector2i = _value(cfg,"position",pet.window.position)
    pet.restored_origin = pos.clamp(Vector2i(-100000,-100000),Vector2i(100000,100000))
    pet.body.grounded = _value(cfg,"grounded",false) and mode==Physics.Mode.GRAVITY

func save(pet: Node) -> Error:
    var cfg := ConfigFile.new()
    var values := {
        "version":SCHEMA, "position":pet.window.position, "edge":pet.window.size.x,
        "pin":pet.window.always_on_top, "follow":pet.follow_pointer,
        "expression":pet.expression, "tail_b":pet.b_tail.visible,
        "rotation":Vector2(pet.pivot.rotation.x,pet.pivot.rotation.y),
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
