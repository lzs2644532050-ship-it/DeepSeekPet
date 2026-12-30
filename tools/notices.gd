extends SceneTree

# Use the engine's own notices from the matching release.
func _init() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() != 1:
        quit(2)
        return
    var f := FileAccess.open(args[0],FileAccess.WRITE)
    if f == null:
        quit(3)
        return
    f.store_line("DeepSeekPet  /  Powered by Godot Engine " + str(Engine.get_version_info().string))
    f.store_line("https://godotengine.org/license/\n")
    f.store_line(Engine.get_license_text())
    f.store_line("\nTHIRD-PARTY COMPONENTS\n")
    for component in Engine.get_copyright_info():
        f.store_line(str(component.name))
        for part in component.parts:
            f.store_line("Files: " + ", ".join(part.files))
            for owner in part.copyright:
                f.store_line("Copyright " + owner)
            f.store_line("License: " + str(part.license) + "\n")
    f.store_line("\nLICENSE TEXTS\n")
    var licenses := Engine.get_license_info()
    for key in licenses:
        f.store_line(str(key) + "\n" + str(licenses[key]) + "\n")
    f.close()
    quit()
