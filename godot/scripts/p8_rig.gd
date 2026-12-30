extends "res://scripts/p7_toon.gd"

# Same order as reference sheet 02 and Blender PetRig.Expression.
const MOODS := ["Smile","Calm","Surprise","Shy","Puff","Laugh","Serious","Worried"]
const LABELS := ["自然微笑","平静","惊讶","害羞","鼓腮","闭眼轻笑","认真","委屈"]
const GAZES := [Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]
const POSES := ["Rest","Reach","Tilt","Turn"]
const BLUSH := preload("res://shaders/p8_blush.gdshader")

var rig: Skeleton3D
var limits := {}
var pose_table := {}
var pieces := {}
var face_parts: Array[MeshInstance3D] = []
var expression := 0
var pose_index := 0
var look_index := 0
var gaze := Vector2.ZERO
var blink := 0.0
var blush := ShaderMaterial.new()
var active := false

func _ready() -> void:
    # Godot imports skinned meshes directly below Skeleton3D. Restore the
    # display groups there without changing any inverse bind transforms.
    rig = character.find_child("Skeleton3D",true,false) as Skeleton3D
    if not rig:
        push_error("P8 needs a skinned P8_rig.glb")
        get_tree().quit(2)
        return
    var meta: Dictionary = rig.get_parent().get_meta("extras")
    limits = JSON.parse_string(meta["limits"])
    pose_table = JSON.parse_string(meta["poses"])
    # K hides the tail root as one unit so it cannot reset the A/B selection.
    var tail_root := Node3D.new()
    tail_root.name = "BodyTailRoot"
    rig.add_child(tail_root)
    var groups := {}
    for part in rig.find_children("*","MeshInstance3D",true,false):
        var group: String = part.get_meta("extras")["stage_group"]
        if group not in groups:
            var holder := Node3D.new()
            holder.name = group
            var parent: Node3D = tail_root if group.begins_with("BodyTail_") else rig
            parent.add_child(holder)
            groups[group] = holder
        part.reparent(groups[group],false)
        part.skeleton = part.get_path_to(rig)
        pieces[String(part.name)] = part
        if part.get_blend_shape_count() > 0:
            face_parts.append(part)
    a_tail = groups["BodyTail_A"]
    b_tail = groups["BodyTail_B"]
    skirt = groups["InnerSkirt"]
    super()
    blush.shader = BLUSH
    # The accent meshes share the Face sheet but need their own colour gain.
    for label in ["Tear_L","Tear_R","Tongue"]:
        var accent := (bindings[pieces[label]] as ShaderMaterial).duplicate() as ShaderMaterial
        accent.set_shader_parameter("gain",Vector3(1.5,4.0,3.0) if label=="Tongue" else Vector3(.55,1.45,2.8))
        bindings[pieces[label]]=accent
    active = true
    refresh()
    set_expression(0)
    print("P8 ready. Bones ",rig.get_bone_count()," skin ",pieces.size()," morph meshes ",face_parts.size(),
          " outline ",outline_width," F1-F8: expressions, Y: gaze, N: poses, B: lids")
    if "--p8-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p8_review.gd").new())

func refresh() -> void:
    super()
    if active:
        update_overlay()
        update_title()

func update_title() -> void:
    var style := "MAP" if show_albedo else ("TOON" if styled else "P6")
    window.title = "DeepSeekPet P8  /  %s  %s  %s  %s" % ["B" if b_tail.visible else "A",style,LABELS[expression],POSES[pose_index]]

func update_overlay() -> void:
    var amount := [.0,.0,.12,.68,.33,.24,.0,.13][expression] as float
    blush.set_shader_parameter("strength",amount)
    pieces["CheekVolume"].material_overlay = blush if amount>0.0 and not show_albedo else null

func set_expression(index: int) -> void:
    expression = posmod(index,MOODS.size())
    apply_face()

func set_eyes(index: int) -> void:
    if not active:
        super(index)
        return
    eye_state = index
    set_blink(index*.5)

func set_blink(value: float) -> void:
    blink = clampf(value,0.0,1.0)
    apply_face()

func set_gaze(value: Vector2) -> void:
    # Inputs are screen directions in the character's front view.
    gaze = value / maxf(1.0,absf(value.x)+absf(value.y))
    apply_face()

func apply_face() -> void:
    if not active:
        return
    var lid := maxf(blink,[0.,.10,0.,.29,0.,1.,0.,0.][expression])
    var mood: String = MOODS[expression]
    var weights := {
        "HalfBlink":1.0-absf(2.0*lid-1.0), "Shut":maxf(0.,2.*lid-1.),
        "LookLeft":maxf(0.,-gaze.x)*(1.-lid), "LookRight":maxf(0.,gaze.x)*(1.-lid),
        "LookUp":maxf(0.,-gaze.y)*(1.-lid), "LookDown":maxf(0.,gaze.y)*(1.-lid)
    }
    for part in face_parts:
        var name8 := String(part.name)
        var amount := 1.0
        if name8.begins_with("Tear"):
            amount = 1.0 if blink<.5 else 0.0
        elif mood in ["Serious","Surprise","Worried"] and not name8.begins_with("Brow") and name8 not in ["Smile","Tongue"]:
            amount = 1.-lid
        for i in part.get_blend_shape_count():
            var key := String(part.mesh.get_blend_shape_name(i))
            var weight: float = weights.get(key,amount if key==mood else 0.)
            part.set_blend_shape_value(i,weight)
    update_overlay()
    update_title()
    _invalidate()

func turn_bone(bone: String, axis: Vector3, degrees: float) -> void:
    var i := rig.find_bone(bone)
    var limit: float = limits[bone]
    var local_axis := (rig.get_bone_global_rest(i).basis.inverse()*axis).normalized()
    var delta := Quaternion(local_axis,deg_to_rad(clampf(degrees,-limit,limit)))
    rig.set_bone_pose_rotation(i,rig.get_bone_rest(i).basis.get_rotation_quaternion()*delta)

func set_pose(index: int) -> void:
    pose_index = posmod(index,POSES.size())
    rig.reset_bone_poses()
    var changes: Dictionary = pose_table[POSES[pose_index]]
    for bone in changes:
        var axis: Array = changes[bone][0]
        # Blender (x,y,z) becomes Godot (x,z,-y).
        turn_bone(bone,Vector3(axis[0],axis[2],-axis[1]),changes[bone][1])
    update_title()
    _invalidate()

func _input(event: InputEvent) -> void:
    if active and event is InputEventKey and event.pressed and not event.echo:
        if event.keycode>=KEY_F1 and event.keycode<=KEY_F8:
            set_expression(event.keycode-KEY_F1)
            return
        match event.keycode:
            KEY_E, KEY_Q:
                set_expression(expression + (1 if event.keycode==KEY_E else -1))
                return
            KEY_Y:
                look_index = (look_index+1)%GAZES.size()
                set_gaze(GAZES[look_index])
                return
            KEY_N:
                set_pose(pose_index+1)
                return
            KEY_R:
                look_index = 0
                gaze = Vector2.ZERO
                expression = 0
                set_pose(0)
    super(event)
