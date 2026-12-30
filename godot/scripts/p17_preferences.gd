extends "res://scripts/p16_preferences.gd"

func _init() -> void:
    path="user://desktop_p17.cfg"

func restore(pet: Node) -> void:
    var destination:=path
    if not FileAccess.file_exists(path):
        path="user://desktop_p16_test.cfg" if pet.dev else "user://desktop_p16.cfg"
    super(pet)
    path=destination

func restore_area(cfg: ConfigFile,pet: Node) -> void:
    super(cfg,pet)
    pet.special=_value(cfg,"special",true)

func save_area(cfg: ConfigFile,pet: Node) -> void:
    super(cfg,pet)
    cfg.set_value("pet","special",pet.special)
