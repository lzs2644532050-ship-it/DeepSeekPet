extends "res://scripts/probe.gd"

# P3 uses the same P1 gestures and fixed cameras as P2. These are static
# inspection poses. No procedural tracking or automatic blink timer.
const EYES := ["open", "half", "shut"]
@onready var camera: Camera3D = $Camera
@onready var character: Node3D = $Pivot/Character
@onready var a_tail: Node3D = character.find_child("BodyTail_A", true, false)
@onready var b_tail: Node3D = character.find_child("BodyTail_B", true, false)
var eyelids: Array[MeshInstance3D] = []
var eye_state := 0
var detail := false

func _ready() -> void:
    super()
    var features := character.find_child("FaceFeatures", true, false)
    if not features or not a_tail or not b_tail:
        push_error("Missing P3 face or tail groups")
        get_tree().quit(2)
        return
    var parts := features.find_children("*", "MeshInstance3D", true, false)
    parts.append(character.find_child("CheekVolume", true, false))
    for item in parts:
        var mesh := item as MeshInstance3D
        # A rigged face can also carry independent mouth, brow and gaze keys.
        if mesh.find_blend_shape_by_name("HalfBlink") >= 0 or mesh.find_blend_shape_by_name("Shut") >= 0:
            if mesh.find_blend_shape_by_name("HalfBlink") < 0 or mesh.find_blend_shape_by_name("Shut") < 0:
                push_error("Bad lid keys on " + mesh.name)
                get_tree().quit(2)
                return
            eyelids.append(mesh)
        var mat := mesh.get_active_material(0) as StandardMaterial3D
        if mat:
            mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            if mat.resource_name in ["P3_Skin", "P3_Lid"]:
                mat.albedo_color = Color(1.38, 1.16, 1.13)
            elif mat.resource_name == "P3_Glint":
                mat.albedo_color = Color(2., 2., 2.)
            elif mat.resource_name == "P3_Sclera":
                mat.albedo_color = Color(1.48, 1.48, 1.48)
            elif mat.resource_name == "P3_Iris":
                mat.albedo_color = Color(1.18, 1.18, 1.15)
            if mesh.name != "CheekVolume":
                mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if eyelids.size() != 14:
        push_error("Incomplete P3 eyelids")
        get_tree().quit(2)
        return
    set_tail(false)
    set_eyes(0)
    print("P3 ready. B: eyelids, F: face/full, Space: A/B, 1-8: fixed views, arrows: 15 degrees.")
    if "--p3-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p3_review.gd").new())

func set_tail(resting: bool) -> void:
    a_tail.visible = not resting
    b_tail.visible = resting
    window.title = "DeepSeekPet P3  /  " + ("B" if resting else "A")
    _invalidate()

func set_eyes(index: int) -> void:
    eye_state = index
    for part in eyelids:
        part.set_blend_shape_value(part.find_blend_shape_by_name("HalfBlink"), float(index == 1))
        part.set_blend_shape_value(part.find_blend_shape_by_name("Shut"), float(index == 2))
    _invalidate()

func set_detail(enabled: bool) -> void:
    detail = enabled
    camera.size = 1.52 if detail else 4.0
    camera.position.y = .274 if detail else 0.
    _invalidate()

func show_angle(degrees: float) -> void:
    pivot.rotation = Vector3(0, deg_to_rad(-degrees), 0)
    _invalidate()

func _input(event: InputEvent) -> void:
    super(event)
    if event is not InputEventKey or not event.pressed or event.echo:
        return
    if event.keycode >= KEY_1 and event.keycode <= KEY_8:
        show_angle(45 * (event.keycode - KEY_1))
    match event.keycode:
        KEY_SPACE: set_tail(not b_tail.visible)
        KEY_F: set_detail(not detail)
        KEY_B: set_eyes((eye_state + 1) % EYES.size())
        KEY_LEFT: show_angle(-pivot.rotation_degrees.y - 15)
        KEY_RIGHT: show_angle(-pivot.rotation_degrees.y + 15)
        KEY_R:
            set_eyes(0)
            set_detail(false)
            set_tail(false)
