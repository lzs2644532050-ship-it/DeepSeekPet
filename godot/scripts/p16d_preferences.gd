extends "res://scripts/p17_preferences.gd"

func _init() -> void:
    path="user://desktop_p16d.cfg"

func restore(pet: Node) -> void:
    var destination:=path
    if not FileAccess.file_exists(path):
        path="user://desktop_p17_test.cfg" if pet.dev else "user://desktop_p17.cfg"
    super(pet)
    path=destination

func restore_area(cfg: ConfigFile,pet: Node) -> void:
    super(cfg,pet)
    pet.nav.auto_climb=_value(cfg,"auto_climb",false)
    pet.nav.auto_window=_value(cfg,"auto_window",false)

func save_area(cfg: ConfigFile,pet: Node) -> void:
    super(cfg,pet)
    cfg.set_value("pet","auto_climb",pet.nav.auto_climb)
    cfg.set_value("pet","auto_window",pet.nav.auto_window)
