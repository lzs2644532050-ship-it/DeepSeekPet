extends "res://scripts/p10_desktop.gd"

# A quiet pet still animates. Keep the slowest moving rate above the
# 66 ms step limit in P9A, and restore 60 Hz for input and short actions.
const INTERACTIVE := 60
const IDLE := 30
const ASLEEP := 20
const PAUSED := 12
const MAX_DRIFT_PX := .45

var fast_until := 0
var landmarks: Array[int] = []
var sampled := PackedVector2Array()

func _ready() -> void:
    super()
    if not desktop_ready: return
    for bone in ["HeadMain","Chest","Palm_L","Palm_R","Tips_L","Tips_R",
            "RearTips","Pom_L","Pom_R","TailA3","TailB3"]:
        var index := rig.find_bone(bone)
        if index < 0:
            push_warning("P11 missing "+bone+", using P10 contour updates")
            landmarks.clear()
            break
        landmarks.append(index)
    update_title()

func update_title() -> void:
    if not active: return
    var status: String = "暂停" if idle_paused else Activity.NAMES[action.kind]
    var title := "DeepSeekPet P11" if OS.has_feature("editor") else "DeepSeekPet"
    var caption := "%s  /  %s  %s  %s" % [title,"B" if b_tail.visible else "A", LABELS[expression], status]
    if window.title != caption: window.title = caption

func _center() -> void:
    if "--p9-edge-review" not in OS.get_cmdline_user_args(): super()

func _boost() -> void:
    fast_until = Time.get_ticks_msec()+220
    if Engine.max_fps!=INTERACTIVE: Engine.max_fps=INTERACTIVE

func _input(event: InputEvent) -> void:
    if desktop_ready and (event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventKey):
        _boost()
    super(event)

func _process(dt: float) -> void:
    var eyes := tracking
    super(dt)
    if not desktop_ready or closing: return
    if tracking.distance_squared_to(eyes)>.0001: _boost()
    var limit := _frame_limit()
    if Engine.max_fps!=limit: Engine.max_fps=limit

func _frame_limit() -> int:
    if gesture!=MOUSE_BUTTON_NONE or menu.visible or Time.get_ticks_msec()<fast_until:
        return INTERACTIVE
    if idle_paused or garment_key==KEY_K: return PAUSED
    if action.kind==Activity.Kind.SLEEP and action.elapsed>2.: return ASLEEP
    if action.moving() or (eye_state==0 and blink_time>-.075): return INTERACTIVE
    return IDLE

func _outline_points() -> PackedVector2Array:
    # Screen-space positions in pixels, relative to the viewport centre.
    # The orthographic camera, model rotation and current scale all apply.
    var result := PackedVector2Array()
    var space := camera.global_transform.affine_inverse()*rig.global_transform
    var scale_px := float(window.size.y)/camera.size
    for index in landmarks:
        var pose := space * rig.get_bone_global_pose(index)
        result.append(Vector2(pose.origin.x,pose.origin.y)*scale_px)
        if index==head:
            for offset in [Vector3(0.,1.58,0.),Vector3(-1.,.70,0.),Vector3(1.,.70,0.)]:
                var tip: Vector3 = pose*offset
                result.append(Vector2(tip.x,tip.y)*scale_px)
        else:
            var tip := pose*(Vector3.UP*.26)
            result.append(Vector2(tip.x,tip.y)*scale_px)
    return result

func _moved(points: PackedVector2Array) -> bool:
    if points.size()!=sampled.size(): return true
    for i in points.size():
        if sampled[i].distance_squared_to(points[i])>=MAX_DRIFT_PX*MAX_DRIFT_PX:
            return true
    return false

func advance_idle(dt: float) -> void:
    # Only coalesce invalidations created by animation. Resize, rotation,
    # tail switches and all other explicit requests must survive this step.
    var requested := dirty
    var was_moving := action.moving()
    super(dt)
    if requested or not dirty or landmarks.is_empty() or mask==null or detail: return
    if gesture!=MOUSE_BUTTON_NONE or mask.get_size()!=window.size: return
    # Screen decorations move independently of the bones. P9 already caps
    # their resting sleep cadence. Always capture their disappearance too.
    if signs.visible or action.kind==Activity.Kind.PAT or (was_moving and not action.moving()): return
    dirty=_moved(_outline_points())

func _cache_alpha() -> void:
    if not dirty: return
    super()
    if not dirty and not landmarks.is_empty():
        sampled=_outline_points()
