extends "res://scripts/p15_preferences.gd"

func _init() -> void:
    path="user://desktop_p16.cfg"

func restore(pet: Node) -> void:
    var destination := path
    if not FileAccess.file_exists(path):
        path="user://desktop_p15_test.cfg" if pet.dev else "user://desktop_p15.cfg"
    super(pet)
    path=destination
    if not FileAccess.file_exists(path): return
    var cfg:=ConfigFile.new()
    if cfg.load(path)!=OK or cfg.get_value("pet","version",0)!=SCHEMA: return
    var mode:int=_value(cfg,"activity_mode",0)
    if mode>=0 and mode<pet.nav.LABELS.size(): pet.nav.mode=mode
    for key in pet.nav.FLAGS:
        pet.nav.flags[key]=_value(cfg,"allow_"+key,pet.nav.flags[key])
    pet.nav.saved_home=_value(cfg,"saved_home",false)
    pet.nav.home=_value(cfg,"home",Vector2i.ZERO)
    restore_area(cfg,pet)

func restore_area(cfg: ConfigFile,pet: Node) -> void:
    var roam=pet.nav.roam
    var zone:int=_value(cfg,"area_kind",2)
    if zone>=0 and zone<roam.AREAS.size(): roam.zone=zone
    if not roam.set_custom(_value(cfg,"custom_area",Rect2())) and roam.zone==roam.CUSTOM:
        roam.zone=2

func save_area(cfg: ConfigFile,pet: Node) -> void:
    var roam=pet.nav.roam
    cfg.set_value("pet","area_kind",roam.zone)
    cfg.set_value("pet","custom_area",roam.custom)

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
    cfg.set_value("pet","activity_mode",int(pet.nav.mode))
    for key in pet.nav.FLAGS:
        cfg.set_value("pet","allow_"+key,pet.nav.flags[key])
    cfg.set_value("pet","saved_home",pet.nav.saved_home)
    cfg.set_value("pet","home",pet.nav.home)
    save_area(cfg,pet)
    var result := cfg.save(path+".tmp")
    if result==OK:
        result = DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),
            ProjectSettings.globalize_path(path))
    message = "" if result==OK else "设置未保存，请检查本地存储"
    if result==OK: writes+=1
    else: push_warning(message+" "+error_string(result))
    return result
