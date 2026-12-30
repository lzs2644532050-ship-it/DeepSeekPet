extends "res://scripts/p4_whale.gd"

# A fixed garment camera and a product-only view of the normally hidden skirt.
const GARMENTS := ["WinterCoat", "CoatFasteners", "Scarf", "Boots", "InnerSkirt"]
const CAMERAS := {
    KEY_D: Vector2(1.91, -.718),
    KEY_J: Vector2(1.15, -1.17),
    KEY_K: Vector2(1.40, -.74),
}
var garment_key := 0
var garment_parts := 0
@onready var skirt: Node3D = character.find_child("InnerSkirt", true, false)

func _ready() -> void:
    super()
    for group_name in GARMENTS:
        var group := character.find_child(group_name, true, false)
        if not group:
            push_error("Missing " + group_name)
            get_tree().quit(2)
            return
        for part in group.get_children():
            if part is not MeshInstance3D:
                continue
            var mat := part.get_active_material(0) as StandardMaterial3D
            if not mat or not mat.vertex_color_use_as_albedo or not mat.resource_name.begins_with("P5_"):
                push_error("Missing winter fabric or vertex colors on " + part.name)
                get_tree().quit(2)
                return
            mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            mat.albedo_color = Color(1.14, 1.12, 1.13)
            match mat.resource_name:
                "P5_Skin": mat.albedo_color = Color(1.37, 1.16, 1.13)
                "P5_Cloud", "P5_Snow": mat.albedo_color = Color(1.20, 1.14, 1.20)
                "P5_Stitch", "P5_Shine": mat.albedo_color = Color(1.36, 1.30, 1.32)
            garment_parts += 1
    print("P5 ready. D: outfit, J: boots, K: skirt only. Parts: ", garment_parts)
    if "--p5-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p5_review.gd").new())

func set_tail(resting: bool) -> void:
    super(resting)
    window.title = "DeepSeekPet P5  /  " + ("B" if resting else "A")

func skirt_only(enabled: bool) -> void:
    # Hide whole siblings, leaving the individual tail selections untouched.
    for sibling in skirt.get_parent().get_children():
        if sibling is Node3D and sibling != skirt:
            sibling.visible = not enabled

func show_view(target: View) -> void:
    if garment_key == KEY_K:
        skirt_only(false)
    garment_key = 0
    super(target)

func garment(target: Key) -> void:
    var previous := garment_key
    show_view(View.FULL)
    if previous == target:
        return
    garment_key = target
    if target == KEY_K:
        skirt_only(true)
    var setting: Vector2 = CAMERAS[target]
    detail = true
    camera.size = setting.x
    camera.position.y = setting.y
    _invalidate()

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode in CAMERAS:
        garment(event.keycode)
        return
    super(event)
