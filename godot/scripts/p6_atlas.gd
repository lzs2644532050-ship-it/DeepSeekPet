extends "res://scripts/p5_winter.gd"

const UNIT := 3.125 / 1396.
var hand_view := false
var show_albedo := false
var gains := {}
var sheet_count := 0

func _ready() -> void:
    super()
    var sheets := {}
    for part in character.find_children("*","MeshInstance3D",true,false):
        var mat := part.get_active_material(0) as StandardMaterial3D
        if not mat or not mat.albedo_texture or not mat.vertex_color_use_as_albedo:
            push_error("Missing P6 map or preview lighting on " + part.name)
            get_tree().quit(2)
            return
        if mat in gains:
            continue
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        sheets[mat.albedo_texture.get_rid()] = true
        # Undo the linear-space headroom reserved for highlights in SoftLight.
        if mat.resource_name.begins_with("P4_") or mat.resource_name.begins_with("P5_"):
            var c := mat.albedo_color.srgb_to_linear()
            mat.albedo_color = Color(c.r*1.24,c.g*1.24,c.b*1.24).linear_to_srgb()
        elif mat.resource_name.begins_with("P2_"):
            mat.albedo_color = Color(1.20,1.19,1.18)
        gains[mat] = mat.albedo_color
    sheet_count = sheets.size()
    print("P6 ready. G: hands, M: maps only. Textures: ",sheet_count," materials: ",gains.size())
    if "--p6-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p6_review.gd").new())

func set_tail(resting: bool) -> void:
    super(resting)
    window.title = "DeepSeekPet P6  /  " + ("B" if resting else "A")

func show_view(target: View) -> void:
    hand_view = false
    camera.position.x = 0.
    super(target)

func set_albedo(enabled: bool) -> void:
    show_albedo = enabled
    for mat in gains:
        mat.vertex_color_use_as_albedo = not enabled
        mat.albedo_color = Color.WHITE if enabled else gains[mat]
    _invalidate()

func follow_hand() -> void:
    # Frame the nearer wrist without moving the mesh or changing its pose.
    var angle := fposmod(-pivot.rotation.y,TAU)
    var sign_x := 1. if angle < PI+.00001 or angle > TAU-.00001 else -1.
    var focus := pivot.basis * Vector3(sign_x*302.*UNIT,373.*UNIT-1.5625,53.*UNIT)
    camera.position = Vector3(focus.x,focus.y,9.)

func _process(delta: float) -> void:
    super(delta)
    if hand_view and dirty:
        follow_hand()

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_G:
                var enabled := not hand_view
                show_view(View.FULL)
                if enabled:
                    hand_view = true
                    detail = true
                    camera.size = .55
                    follow_hand()
                    _invalidate()
                return
            KEY_M:
                set_albedo(not show_albedo)
                return
            KEY_R:
                set_albedo(false)
    super(event)
