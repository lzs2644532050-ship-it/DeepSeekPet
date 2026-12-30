extends "res://scripts/p18_preferences.gd"

# Keep the shipping profile separate from all inspection scenes and 1.0.0.
func _init() -> void:
    path="user://desktop_1_1.cfg"

func restore(pet: Node) -> void:
    var destination:=path
    if not FileAccess.file_exists(path):
        path="user://desktop_p18_test.cfg" if pet.dev else "user://desktop_p18.cfg"
    super(pet)
    path=destination
