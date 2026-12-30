extends "res://scripts/p3_face.gd"

# Preserve the accepted P3 facial materials, lid poses and gesture mapping.
enum View { FULL, FACE, CREST, CURLS }
var view := View.FULL
var painted_parts := 0

func _ready() -> void:
    super()
    for group_name in ["WhaleHood", "HoodCharms", "Fringe", "BackHair"]:
        var group := character.find_child(group_name, true, false)
        if not group:
            push_error("Missing " + group_name)
            get_tree().quit(2)
            return
        for part in group.get_children():
            if part is not MeshInstance3D:
                continue
            var mat := part.get_active_material(0) as StandardMaterial3D
            if not mat or not mat.vertex_color_use_as_albedo:
                push_error("Missing P4 vertex color on " + part.name)
                get_tree().quit(2)
                return
            # Fixed object-space tints are for P4 review. Shared material by fabric.
            mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            mat.albedo_color = Color(1.17,1.16,1.16)
            if mat.resource_name in ["P4_Cloud", "P4_Spout", "P4_Snow"]:
                mat.albedo_color = Color(1.20,1.14,1.20)
            if mat.resource_name == "P4_Shine":
                mat.albedo_color = Color(2.,2.,2.)
            painted_parts += 1
    print("P4 ready. H: hood, C: curls, F: face, B: eyelids, Space: tails. Parts: ",painted_parts)
    if "--p4-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p4_review.gd").new())

func set_tail(resting: bool) -> void:
    super(resting)
    window.title = "DeepSeekPet P4  /  " + ("B" if resting else "A")

func show_view(target: View) -> void:
    view = target
    detail = view != View.FULL
    camera.size = [4.,1.52,2.5,2.5][view]
    camera.position.y = [0.,.274,.60,-.13][view]
    _invalidate()

func set_detail(enabled: bool) -> void:
    show_view(View.FACE if enabled else View.FULL)

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_H:
                show_view(View.FULL if view==View.CREST else View.CREST)
                return
            KEY_C:
                show_view(View.FULL if view==View.CURLS else View.CURLS)
                return
            KEY_F:
                show_view(View.FULL if view==View.FACE else View.FACE)
                return
    super(event)
