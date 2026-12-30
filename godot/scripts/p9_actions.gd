extends "res://scripts/p9a_idle.gd"

const Activity := preload("res://scripts/p9_activity.gd")
const Signs := preload("res://scripts/p9_signs.gd")
var lid_surface := preload("res://scripts/p9_eyelids.gd").new()
const TAP_SLOP := 6.
const TAP_MS := 550

@export_range(15., 1800., 1.) var sleep_after := 180.
var action := Activity.new()
var signs: Signs
var rng := RandomNumberGenerator.new()
var quiet := 0.
var next_action := 0.
var last_random := -1
var preview := 0
var head := -1
var channels := {}
var tap := false
var press_ms := 0
var stroke_x := 0.
var returning := false
var stroke_ms := 0
var cooldown := 0.

func _ready() -> void:
    signs = Signs.new()
    super()
    if not active: return
    head = rig.find_bone("HeadMain")
    lid_surface.bind(self)
    refresh()
    RenderingServer.frame_pre_draw.connect(_align_eyes)
    # Cache rest-local axes from the approved P8 poses. Share one tail
    # channel so that two interrupted poses cannot sum their tail rotations.
    for slot in 3:
        var table: Dictionary = pose_table[POSES[slot+1]]
        for bone in table:
            var tail: bool = bone.begins_with("Tail")
            if tail and slot != 0: continue
            var idx := rig.find_bone(bone)
            var axis: Array = table[bone][0]
            var v := Vector3(axis[0], axis[2], -axis[1])
            # Ease the sleeve past the small scarf tassel at mid-reach.
            # Keep the P8 inspection pose and the imported metadata intact.
            if bone == "UpperArm_L" and slot == 0: v.x = -.35
            var local := (rig.get_bone_global_rest(idx).basis.inverse()*v).normalized()
            var angle: float = clampf(table[bone][1], -limits[bone], limits[bone])
            if idx not in channels: channels[idx] = []
            channels[idx].append([3 if tail else slot, local, deg_to_rad(angle)])
    add_child(signs)
    signs.visible = false
    _schedule()
    window.size_changed.connect(_update_signs)
    window.focus_exited.connect(_cancel_touch)
    update_title()
    print("P9 ready. A: preview, S: sleep/wake, U: pat, P: pause, R: reset.")
    if "--p9-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p9_review.gd").new())

func refresh() -> void:
    super()
    lid_surface.show_original(not styled or show_albedo)

func _align_eyes() -> void:
    if active and head >= 0:
        lid_surface.sync_pose(rig.get_bone_global_pose(head))

func update_title() -> void:
    if not active: return
    var state: String = "暂停" if idle_paused else Activity.NAMES[action.kind]
    var style := "MAP" if show_albedo else ("TOON" if styled else "P6")
    var title := "DeepSeekPet P9  /  %s  %s  %s  %s  %s" % ["B" if b_tail.visible else "A", style, LABELS[expression], POSES[pose_index], state]
    if window.title != title: window.title = title

func _schedule() -> void:
    next_action = rng.randf_range(9., 17.)

func _start(next: Activity.Kind) -> void:
    if next == Activity.Kind.PAT:
        if cooldown > 0.: return
        cooldown = 1.35
    action.begin(next)
    _schedule()
    update_title()

func _user_active() -> void:
    quiet = 0.
    if action.kind == Activity.Kind.SLEEP:
        _start(Activity.Kind.IDLE)

func _schedule_idle(dt: float) -> void:
    if detail or pose_index != 0 or gesture != MOUSE_BUTTON_NONE or action.kind == Activity.Kind.SLEEP:
        return
    quiet += dt
    if quiet >= sleep_after:
        _start(Activity.Kind.SLEEP)
    elif action.kind == Activity.Kind.IDLE:
        next_action -= dt
        if next_action <= 0.:
            var choice := rng.randi_range(1, 3 if last_random < 0 else 2)
            if last_random > 0 and choice >= last_random:
                choice += 1
            last_random = choice
            _start(choice as Activity.Kind)

func advance_idle(dt: float) -> void:
    if idle_paused or garment_key == KEY_K: return
    cooldown = maxf(0., cooldown-dt)
    _schedule_idle(dt)
    var moving := action.moving()
    var previous := action.kind
    var old_pose := action.pose
    var old_look := action.look
    var old_mood := Vector2(action.rest, action.joy)
    if moving: action.tick(dt)
    if previous != action.kind: update_title()
    # Finish an in-progress blink instead of snapping open on the first pat frame.
    if blink_time < 0. and action.kind in [Activity.Kind.SLEEP, Activity.Kind.PAT]:
        blink_time = -Motion.FIRST
    super(dt*lerpf(1., .63, action.rest))
    if old_pose != action.pose:
        for idx in channels:
            var orientation := rig.get_bone_rest(idx).basis.get_rotation_quaternion()
            for channel in channels[idx]:
                orientation *= Quaternion(channel[1], channel[2]*action.pose[channel[0]])
            rig.set_bone_pose_rotation(idx, orientation)
    if moving:
        # P9A sets the absolute breathing offsets before this settling motion.
        var drop := .014*action.rest + .008*action.joy
        rig.set_bone_pose_position(bones[0], rig.get_bone_pose_position(bones[0]) - Vector3.UP*drop)
        if old_look != action.look or old_mood != Vector2(action.rest, action.joy):
            apply_face()
        # Settled sleep shares P9A's mask cadence. Faster contours refresh
        # on every step, including the last frame as the signs disappear.
        if action.kind != Activity.Kind.SLEEP or old_pose != action.pose:
            _invalidate()
        _update_signs()

func apply_face() -> void:
    if not active: return
    var base_lid := blink
    var base_look := gaze
    # B and Y explicitly lock the manual inspection values.
    if eye_state == 0:
        blink = maxf(blink, action.rest + action.joy)
    if look_index == 0 and gaze == Vector2.ZERO:
        gaze = action.look
    super()
    lid_surface.sync_face()
    blink = base_lid
    gaze = base_look
    if expression != 0 or (action.joy == 0. and action.rest == 0.): return
    # Mix only the default mood. User-selected expressions are never replaced.
    for part in face_parts:
        for i in part.get_blend_shape_count():
            match String(part.mesh.get_blend_shape_name(i)):
                "Smile": part.set_blend_shape_value(i, 1.-action.rest-action.joy)
                "Laugh": part.set_blend_shape_value(i, action.joy)
                "Calm": part.set_blend_shape_value(i, action.rest)

func update_overlay() -> void:
    super()
    if expression == 0 and action.joy > 0. and not show_albedo:
        blush.set_shader_parameter("strength", .53*action.joy)
        pieces["CheekVolume"].material_overlay = blush

func _head_center() -> Vector2:
    var transform3 := rig.get_bone_global_pose(head)
    return camera.unproject_position(rig.to_global(transform3 * Vector3(0., .60, 0.)))

func _update_signs() -> void:
    if detail or head < 0:
        signs.visible = false
        return
    var sleepy := action.rest
    if action.kind == Activity.Kind.PAT: sleepy *= 1. - smoothstep(0., .12, action.elapsed)
    signs.display(window.size.y, _head_center(), sleepy, action.joy, action.elapsed)

func _can_touch() -> bool:
    return not idle_paused and not detail and pose_index == 0

func _on_head(point: Vector2) -> bool:
    if not _can_touch() or not _hit(Vector2i(point)): return false
    var offset := (point - _head_center()) * camera.size / window.size.y
    return (offset / Vector2(.76, .59)).length_squared() <= 1.

func _cancel_touch() -> void:
    tap = false
    stroke_x = 0.
    returning = false

func _stroke(event: InputEventMouseMotion) -> void:
    var now := Time.get_ticks_msec()
    if now - stroke_ms > 420: _cancel_touch()
    stroke_ms = now
    if not _on_head(event.position) or event.button_mask != 0:
        _cancel_touch()
        return
    # A single pass across the desktop must not pet the character.
    var dx := event.relative.x * 640. / window.size.y
    if absf(dx) < .5: return
    if stroke_x * dx < 0.:
        returning = absf(stroke_x) >= 34.
        stroke_x = 0.
    stroke_x += dx
    if returning and absf(stroke_x) >= 30.:
        _cancel_touch()
        _user_active()
        _start(Activity.Kind.PAT)

func _resize(requested: int) -> void:
    # A normal R also clamps the window to the work area. Keep an opt-in
    # off-screen review in place when it requests the existing dimensions.
    if requested == window.size.y and "--p9-edge-review" in OS.get_cmdline_user_args():
        return
    super(requested)

func _apply_gesture(offset: Vector2i) -> void:
    if tap and gesture == MOUSE_BUTTON_LEFT:
        if Vector2(offset).length() <= TAP_SLOP: return
        tap = false
    super(offset)

func _reset_activity() -> void:
    _cancel_touch()
    action = Activity.new()
    signs.visible = false
    quiet = 0.
    cooldown = 0.
    preview = 0
    last_random = -1
    _schedule()

func set_pose(index: int) -> void:
    _reset_activity()
    super(index)
    apply_face()

func _input(event: InputEvent) -> void:
    if not active:
        super(event)
        return
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_S:
                if _can_touch():
                    quiet = 0.
                    _start(Activity.Kind.IDLE if action.kind == Activity.Kind.SLEEP else Activity.Kind.SLEEP)
                return
            KEY_A, KEY_U:
                if _can_touch():
                    _user_active()
                    if event.keycode == KEY_A:
                        preview = preview % 3 + 1
                        _start(preview as Activity.Kind)
                    else:
                        _start(Activity.Kind.PAT)
                return
            KEY_P:
                _cancel_touch()
            _:
                if not idle_paused: _user_active()
    if event is InputEventMouseMotion and gesture == MOUSE_BUTTON_NONE and _can_touch():
        _stroke(event)
    if event is InputEventMouseButton and event.pressed and gesture == MOUSE_BUTTON_NONE:
        _cancel_touch()
        if _hit(Vector2i(event.position)) and not idle_paused:
            _user_active()
            tap = event.button_index == MOUSE_BUTTON_LEFT and _on_head(event.position)
            press_ms = Time.get_ticks_msec()
    var release_head: bool = event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and gesture == MOUSE_BUTTON_LEFT
    super(event)
    if release_head:
        if tap and Time.get_ticks_msec()-press_ms <= TAP_MS and _on_head(event.position):
            _start(Activity.Kind.PAT)
        _cancel_touch()
    if event is InputEventKey or gesture == MOUSE_BUTTON_MIDDLE:
        _update_signs()
        update_title()
