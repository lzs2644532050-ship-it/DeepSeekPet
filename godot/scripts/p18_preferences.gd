extends "res://scripts/p16d_preferences.gd"

func _init() -> void:
    path="user://desktop_p18.cfg"

func restore(pet: Node) -> void:
    var destination:=path
    if not FileAccess.file_exists(path):
        path="user://desktop_p16d_test.cfg" if pet.dev else "user://desktop_p16d.cfg"
    super(pet)
    path=destination

func restore_area(cfg: ConfigFile,pet: Node) -> void:
    super(cfg,pet)
    var chosen:int=_value(cfg,"secondary_motion",2)
    pet.secondary=chosen if chosen>=0 and chosen<pet.Dynamics.LEVELS.size() else 2

func save_area(cfg: ConfigFile,pet: Node) -> void:
    super(cfg,pet)
    cfg.set_value("pet","secondary_motion",pet.secondary)
