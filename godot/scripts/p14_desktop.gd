extends "res://scripts/p13_desktop.gd"

const Physics := preload("res://scripts/p14_motion.gd")
const PointerTrack := preload("res://scripts/p14_pointer.gd")
const Response := preload("res://scripts/p14_feedback.gd")
const PhysicsMenu := preload("res://scripts/p14_menu.gd")
const PhysicsSettings := preload("res://scripts/p14_preferences.gd")

var body := Physics.new()
var pointer := PointerTrack.new()
var feedback := Response.new()
var screens: Array[Rect2i] = []
var monitor := -1
var dpi := 1.
var display_check := 0.
var silhouette := Rect2i()
var soles := {}
var sole_y := 0
var restored_origin: Variant = null
var align_pending := true
var pending_save := false
var dragging := false
var normal_up := false
var frame_time := 0.
var replay_usec := -1

func _init() -> void:
    super()
    menu.free()
    menu = PhysicsMenu.new()
    preferences = PhysicsSettings.new()
    if dev: preferences.path = "user://desktop_p14_test.cfg"

func _ready() -> void:
    super()
    if not desktop_ready: return
    for side in ["_L","_R"]:
        var index: int = joints["Foot"+side]
        landmarks.append(index)
        var shoe: MeshInstance3D = pieces["Sole"+side]
        var vertices: PackedVector3Array = shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        soles[index] = rig.get_bone_global_rest(index).affine_inverse()*vertices
    body.impact.connect(_impact)
    body.stepped.connect(_step)
    body.position = Vector2(window.position if restored_origin==null else restored_origin)
    _displays()
    _invalidate()
    print("P14 ready. ",screens," monitor=",monitor," dpi=",dpi," mode=",body.mode,
        " strength=",body.strength," settings=",preferences.path)
    if dev and "--p14-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p14_review.gd").new())

func behavior_name() -> String:
    if dragging: return "拖动"
    if feedback.landing>0.: return "落地"
    if body.running: return "滑行" if body.mode==Physics.Mode.FLOAT else "下落"
    return super()

func update_title() -> void:
    if not active: return
    var label := "DeepSeekPet P14" + (" · 测试 ×%d"%SPEEDS[speed] if dev else "")
    var status := "暂停" if idle_paused else behavior_name()
    var caption := "%s  /  %s  %s  %s"%[label,"B" if b_tail.visible else "A",LABELS[expression],status]
    if window.title!=caption: window.title=caption

# Select the monitor under the pointer while dragging. Lock that monitor on
# release so a bouncing or partly transparent window cannot change its floor.
func _displays() -> void:
    display_check = 1.
    var rects: Array[Rect2i] = []
    for i in DisplayServer.get_screen_count():
        rects.append(Rect2i(DisplayServer.screen_get_position(i),DisplayServer.screen_get_size(i)))
    if rects.is_empty():
        if DisplayServer.get_name()=="headless":
            screens.assign([Rect2i(0,0,1280,720)])
            monitor=0
            body.area=screens[0]
        return
    var changed := screens!=rects or monitor<0
    screens = rects
    var target := monitor
    if changed:
        var point := Vector2i(body.position)+window.size/2
        if dragging: point=cursor_origin+last_delta
        target = Physics.select_screen(point,screens)
    _monitor(target,changed)

func _monitor(index: int, changed := false) -> void:
    var work := DisplayServer.screen_get_usable_rect(index)
    if not work.has_area(): work=screens[index]
    var density := DisplayServer.screen_get_dpi(index)/96.
    density = clampf(density,.75,3.) if density>0. else 1.
    if not changed and monitor==index and body.area==work and dpi==density: return
    monitor=index
    dpi=density
    body.area=work
    _bounds()
    if gesture==MOUSE_BUTTON_NONE:
        _fit_size()
        align_pending=true
        _invalidate()

func _fit_size() -> void:
    var edge := mini(body.area.size.x,body.area.size.y)
    if edge>0 and edge<window.size.x:
        body.position+=Vector2.ONE*((window.size.x-edge)*.5)
        window.size=Vector2i.ONE*edge
        _bounds()
        _changed()

func _bounds() -> void:
    if not silhouette.has_area(): return
    var local := silhouette
    var floor_px := sole_y
    if mask!=null and mask.get_size()!=window.size:
        var ratio := float(window.size.y)/mask.get_height()
        local=Rect2i(Vector2i(Vector2(local.position)*ratio),Vector2i(Vector2(local.size)*ratio))
        floor_px=ceili(sole_y*ratio)
    body.configure(body.area,local,floor_px,window.size.y,dpi)

func _cache_alpha() -> void:
    if not dirty: return
    super()
    if dirty or soles.is_empty(): return
    silhouette = mask.get_used_rect()
    # Project the original skinned outsole vertices through their current
    # foot bones. Alpha also includes the ink outline and rotated extremities.
    var space := camera.global_transform.affine_inverse()*rig.global_transform
    var bottom := INF
    for index in soles:
        var points: PackedVector3Array = space*rig.get_bone_global_pose(index)*soles[index]
        for p in points: bottom=minf(bottom,p.y)
    sole_y=ceili((.5-bottom/camera.size)*window.size.y)
    _bounds()
    if gesture!=MOUSE_BUTTON_NONE: return
    if align_pending or body.running or feedback.busy():
        var before := window.position
        body.constrain()
        _place()
        if align_pending and window.position!=before: _changed()
        align_pending=false

func _place() -> void:
    var at := Vector2i(body.position.round())
    if at!=window.position: window.position=at

func _keep_reachable() -> void:
    # P10 calls this once before the first real mask, then on release.
    align_pending=true
    _invalidate()
    if not silhouette.has_area(): return
    _fit_size()
    body.constrain()
    _place()

func _time_usec() -> int:
    if dev and audit and replay_usec>=0: return replay_usec
    return Time.get_ticks_usec()

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing: return
    if event is InputEventKey and event.pressed and event.keycode==KEY_R and not menu.visible:
        _release()
    var before := gesture
    var orientation := pivot.rotation
    normal_up = event is InputEventMouseButton and not event.pressed and event.button_index==gesture
    super(event)
    normal_up=false
    if gesture==MOUSE_BUTTON_NONE and pivot.rotation!=orientation:
        align_pending=true
        _invalidate()
    if before==MOUSE_BUTTON_NONE and gesture!=MOUSE_BUTTON_NONE:
        # P13 already released any reserved autonomous posture.
        var on_floor := body.grounded
        body.stop(Vector2(window.position))
        body.grounded=on_floor
        pointer.clear()
        if gesture==MOUSE_BUTTON_LEFT:
            _displays()
            pointer.push(Vector2(cursor_origin),_time_usec(),dpi)
        update_title()

func _apply_gesture(offset: Vector2i) -> void:
    if gesture!=MOUSE_BUTTON_LEFT:
        super(offset)
        return
    var now := _time_usec()
    var global := cursor_origin+offset
    if not pointer.push(Vector2(global),now,dpi): return
    if not dragging and Vector2(offset).length()<=TAP_SLOP: return
    dragging=true
    tap=false
    last_delta=offset
    var index := Physics.select_screen(global,screens)
    if monitor!=index: _monitor(index)
    feedback.drive=(pointer.estimate(now)/(1300.*body.scale)).limit_length(1.)
    body.drag_to(drag_origin,offset,screens,index)
    _place()

func _release() -> void:
    if gesture==MOUSE_BUTTON_NONE: return
    var moved := dragging
    var throw_speed := pointer.estimate(_time_usec())
    if not normal_up: _cancel_touch()
    pointer.clear()
    feedback.drive=Vector2.ZERO
    dragging=false
    super()
    if moved:
        if last_delta==Vector2i.ZERO: _keep_reachable()
        if normal_up and not idle_paused:
            body.launch(body.position,throw_speed)
        else:
            body.stop(Vector2(window.position))
        _changed()
    update_title()

func _impact(normal: Vector2, speed_px: float) -> void:
    feedback.collide(normal,speed_px)
    if normal==Vector2.UP and posture!=&"land": reserve_posture(&"land")

func _step(dt: float) -> void:
    feedback.advance(dt,body.velocity/(1300.*body.scale),dragging)

func _busy() -> bool:
    return body.running or dragging or feedback.busy()

func _frame_limit() -> int:
    if not idle_paused and _busy(): return INTERACTIVE
    return super()

func _schedule_idle(dt: float) -> void:
    if not _busy(): super(dt)

func reserve_posture(id: StringName) -> bool:
    if id!=&"land" and _busy(): return false
    return super(id)

func apply_face() -> void:
    super()
    if active: feedback.face(self)

func advance_idle(dt: float) -> void:
    if idle_paused or garment_key==KEY_K: return
    var moving := _busy()
    var face := Vector2(feedback.puzzled,feedback.surprised)
    var status := behavior_name() if menu.visible else ""
    feedback.undo(self)
    super(dt)
    if not moving: return
    body.advance(frame_time if frame_time>0. else dt,true)
    if gesture==MOUSE_BUTTON_NONE: _place()
    feedback.apply(self)
    if face!=Vector2(feedback.puzzled,feedback.surprised):
        var requested := dirty
        apply_face()
        dirty=requested
    _update_signs()
    if not dirty and (landmarks.is_empty() or _moved(_outline_points())): _invalidate()
    if not _busy():
        if posture==&"land": finish_posture()
        align_pending=true
        _invalidate()
    update_title()
    if menu.visible and status!=behavior_name(): menu.sync(self)

func _process(dt: float) -> void:
    frame_time=dt # P9 limits blink deltas to 66 ms. Physics uses elapsed time.
    super(dt)
    frame_time=0.
    if not desktop_ready or closing: return
    display_check-=dt
    if display_check<=0.: _displays()
    if pending_save and not _defer_save(): _changed()

func _defer_save() -> bool:
    return gesture!=MOUSE_BUTTON_NONE or _busy() or align_pending

func _changed() -> void:
    if not desktop_ready: return
    pending_save=_defer_save()
    if pending_save: save_in=-1.
    else: super()

func _save() -> void:
    if not closing and _defer_save():
        pending_save=true
        save_in=-1.
        return
    pending_save=false
    super()

func _resize(requested: int) -> void:
    if monitor<0:
        super(requested)
        return
    var area := body.area
    var edge := clampi(requested,MIN_SIZE,mini(MAX_SIZE,mini(area.size.x,area.size.y)))
    var center := window.position+window.size/2
    var on_floor := body.grounded
    window.size=Vector2i.ONE*edge
    body.stop(Vector2(center-window.size/2))
    body.grounded=on_floor
    _bounds()
    _keep_reachable()
    _changed()

func _center() -> void:
    body.stop(Vector2(body.area.position+(body.area.size-window.size)/2))
    _keep_reachable()
    _changed()

func set_tail(resting: bool) -> void:
    super(resting)
    align_pending=true

func _defaults() -> void:
    body.mode=Physics.Mode.FLOAT
    body.strength=Physics.Strength.NORMAL
    super()

func _menu_command(id: String) -> void:
    match id:
        "mode0","mode1":
            var selected := id.right(1).to_int()
            if selected!=body.mode:
                body.stop(Vector2(window.position))
                body.mode=selected as Physics.Mode
        "strength0","strength1","strength2":
            body.strength=id.right(1).to_int() as Physics.Strength
        _:
            super(id)
            return
    _changed()
    menu.sync(self)
    update_title()

func shutdown() -> void:
    if closing: return
    if gesture!=MOUSE_BUTTON_NONE:
        normal_up=false
        _release()
    if body.running: body.stop(Vector2(window.position))
    _keep_reachable()
    super()
