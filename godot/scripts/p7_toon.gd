extends "res://scripts/p6_atlas.gd"

const SURFACE := preload("res://shaders/p7_toon.gdshader")
const EYE := preload("res://shaders/p7_eyes.gdshader")
const LINE := preload("res://shaders/p7_ink.gdshader")
@export_group("P7 lighting")
@export_range(0.0,1.0) var cool_shadow := .78
@export_color_no_alpha var shadow_colour := Color("c3c9f7")
@export_range(.01,.35) var transition := .14
@export_range(0.0,1.0) var face_shadow := .64
@export_range(0.5,1.8) var eye_brightness := 1.0
@export_range(0.0,2.0) var catchlight := 1.0
@export_range(0.0,2.0) var sheen := 1.0
@export_range(0.0,2.0) var outline_width := 1.0

var styled := true
var lines_on := true
var reversed_key := false
var surfaces := {}
var outlines := {}
var bindings := {}
@onready var key_light: DirectionalLight3D = $Key
@onready var key_home := key_light.rotation

func _ready() -> void:
    super()
    for part in character.find_children("*","MeshInstance3D",true,false):
        var original := part.get_active_material(0) as StandardMaterial3D
        if not surfaces.has(original):
            surfaces[original] = make_surface(original)
        bindings[part] = surfaces[original]
    refresh()
    print("P7 ready. V: P6/P7, O: outline, L: key, M: albedo. Materials ",surfaces.size()," lines ",outlines.size())
    if "--p7-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p7_review.gd").new())

func make_surface(source: StandardMaterial3D) -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    var label := source.resource_name.get_slice(".",0)
    var skin := label in ["P3_Skin","P3_Lid","P2_face"]
    var feature := label.begins_with("P3_") and not skin
    var strand := label=="P4_Silk"
    var snow := label in ["P5_Cloud","P5_Snow","P4_Cloud","P4_Snow","P4_Spout"]
    mat.shader = EYE if feature else SURFACE
    mat.resource_name = "P7_" + source.resource_name
    mat.set_shader_parameter("base_map",source.albedo_texture)
    var gain := source.albedo_color.srgb_to_linear()
    mat.set_shader_parameter("gain",Vector3(gain.r,gain.g,gain.b))
    if feature:
        if label in ["P3_Glint","P3_Iris","P3_Pupil","P3_Sclera"]:
            mat.set_shader_parameter("brightness",eye_brightness)
        mat.set_shader_parameter("glint",catchlight)
        mat.set_shader_parameter("iris",label=="P3_Iris")
        mat.set_shader_parameter("catchlight",label=="P3_Glint")
        return mat
    mat.set_shader_parameter("face",skin)
    mat.set_shader_parameter("hair",strand)
    mat.set_shader_parameter("face_shadow",face_shadow)
    mat.set_shader_parameter("shadow_amount",cool_shadow * (.71 if snow else 1.0))
    mat.set_shader_parameter("shadow_tint",shadow_colour)
    mat.set_shader_parameter("soft_edge",transition)
    mat.set_shader_parameter("retained_tone",1.0 if skin else (.50 if strand else .42))
    var peak := .006 if snow or skin or label=="P5_Skin" else .017
    if strand:
        peak=.038
    elif label in ["P5_Satin","P4_Twill","P2_fin","P2_hood"]:
        peak=.039
    mat.set_shader_parameter("highlight",peak*sheen)
    mat.set_shader_parameter("edge_glow",(.008 if skin else .032)*sheen)
    if label not in ["P3_Lid","P4_Shine","P5_Shine","P4_Rosy","P4_Jet"]:
        var ink := ShaderMaterial.new()
        ink.shader = LINE
        var width := .82 if snow or skin or label=="P5_Skin" else 1.12
        var colour := "81749f" if snow else ("805679" if skin or label=="P5_Skin" else "302762")
        ink.set_shader_parameter("ink",Color(colour))
        ink.set_shader_parameter("pixels",width*outline_width)
        outlines[mat] = ink
    return mat

func refresh() -> void:
    for mat in outlines:
        mat.next_pass = outlines[mat] if lines_on and outline_width>0.0 else null
    for part in bindings:
        part.material_override = bindings[part] if styled and not show_albedo else null
    var rot := key_home
    if reversed_key:
        rot.y = -rot.y
    key_light.rotation = rot
    key_light.visible = styled and not show_albedo
    window.title = "DeepSeekPet P7  /  " + ("B" if b_tail.visible else "A") + ("  MAP" if show_albedo else ("  TOON" if styled else "  P6"))
    _invalidate()

func set_tail(resting: bool) -> void:
    super(resting)
    if not bindings.is_empty():
        refresh()

func set_albedo(enabled: bool) -> void:
    super(enabled)
    refresh()

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_V:
                styled = not styled if not show_albedo else true
                set_albedo(false)
                return
            KEY_O,KEY_L:
                styled = true
                if event.keycode==KEY_O:
                    lines_on = not lines_on
                else:
                    reversed_key = not reversed_key
                set_albedo(false)
                return
            KEY_R:
                styled = true
                lines_on = true
                reversed_key = false
    super(event)
