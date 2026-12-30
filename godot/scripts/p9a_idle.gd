extends "res://scripts/p8_rig.gd"

const Motion := preload("res://scripts/p9a_motion.gd")
const MASK_INTERVAL := 1.0 / 15.0
var idle_paused := false
var breath_time := 0.0
var blink_time := -Motion.FIRST
var interval_index := 0
var bones: Array[int] = []
var origins: Array[Vector3] = []
var mask_age := 0.0
var sampled_lift := 0.0

func _ready() -> void:
    super()
    if not active:
        return
    for label in Motion.BONES:
        var idx := rig.find_bone(label)
        if idx<0:
            push_error("Missing breathing joint "+label)
            get_tree().quit(2)
            return
        bones.append(idx)
        origins.append(rig.get_bone_rest(idx).origin)
    update_title()
    if "--p9a-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p9a_review.gd").new())

func update_title() -> void:
    var style := "MAP" if show_albedo else ("TOON" if styled else "P6")
    var status := "暂停" if idle_paused else "待机"
    var caption := "DeepSeekPet P9A  /  %s  %s  %s  %s  %s" % ["B" if b_tail.visible else "A",style,LABELS[expression],POSES[pose_index],status]
    if window.title!=caption:
        window.title=caption

func apply_breath(t: float) -> void:
    var delta := Motion.offsets(t)
    for i in bones.size():
        rig.set_bone_pose_position(bones[i],origins[i]+delta[i])
    # The feet and tail stay planted. A breath moves the upper contour a
    # few pixels. Cache after a fraction of a pixel or at the refresh cap.
    var lift := delta[0].y+delta[1].y+delta[2].y
    if mask_age>=MASK_INTERVAL or absf(lift-sampled_lift)*window.size.y/camera.size>.72:
        _invalidate()
        sampled_lift=lift
        mask_age=0.

func advance_idle(dt: float) -> void:
    if idle_paused or garment_key==KEY_K:
        return
    breath_time=fposmod(breath_time+dt,Motion.PERIOD)
    mask_age+=dt
    apply_breath(breath_time)
    if eye_state!=0 or expression==5:
        return
    blink_time+=dt
    if blink_time>=Motion.CLOSE+Motion.HOLD+Motion.OPEN:
        blink_time-=Motion.INTERVALS[interval_index]
        interval_index=(interval_index+1)%Motion.INTERVALS.size()
    var value := Motion.closure(blink_time)
    if not is_equal_approx(value,blink):
        set_blink(value)

func _process(delta: float) -> void:
    super(delta)
    if active and not bones.is_empty():
        # Don't jump across an entire blink when a desktop wakes from sleep.
        advance_idle(minf(delta,.066))

func set_pose(index: int) -> void:
    super(index)
    if not bones.is_empty():
        apply_breath(breath_time)

func set_eyes(index: int) -> void:
    blink_time=-Motion.FIRST
    super(index)

func set_expression(index: int) -> void:
    if expression==5 or index==5:
        blink_time=-Motion.FIRST
        blink=eye_state*.5
    super(index)

func _input(event: InputEvent) -> void:
    if active and event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_P:
                idle_paused=not idle_paused
                _invalidate()
                update_title()
                return
            KEY_R:
                idle_paused=false
                breath_time=0.
                mask_age=0.
                sampled_lift=0.
                interval_index=0
    super(event)
