extends "res://scripts/p9_actions.gd"

const Prefs := preload("res://scripts/p10_preferences.gd")
const Menu := preload("res://scripts/p10_menu.gd")
var preferences := Prefs.new()
var menu := Menu.new()
var follow_pointer := true
var tracking := Vector2.ZERO
var save_in := -1.
var desktop_ready := false
var closing := false

func _ready() -> void:
    super()
    if not active: return
    get_tree().auto_accept_quit = false
    var args := OS.get_cmdline_user_args()
    var review := "--p10-review" in args
    if review:
        var index := args.find("--p10-review")+1
        if index+1>=args.size() or not args[index].is_valid_identifier():
            get_tree().quit(2)
            return
        preferences.path = "user://p10_inspection_"+args[index]+".cfg"
    add_child(menu)
    menu.command.connect(_menu_command)
    menu.popup_hide.connect(_cancel_touch)
    window.close_requested.connect(shutdown)
    preferences.restore(self)
    desktop_ready = true
    _keep_reachable()
    update_title()
    print("P10 ready. Right-click the character for settings. I: pointer gaze. R: defaults. Esc: exit.")
    if review:
        add_child(load("res://scripts/p10_review.gd").new())

func update_title() -> void:
    if not active: return
    var status: String = "暂停" if idle_paused else Activity.NAMES[action.kind]
    var caption := "DeepSeekPet P10  /  %s  %s  %s" % ["B" if b_tail.visible else "A", LABELS[expression], status]
    if window.title != caption: window.title = caption

func _process(dt: float) -> void:
    super(dt)
    if not desktop_ready or closing: return
    if not idle_paused and gesture==MOUSE_BUTTON_NONE:
        track_pointer(DisplayServer.mouse_get_position(),minf(dt,.066))
    if save_in >= 0.:
        save_in -= dt
        if save_in<=0.: _save()

func advance_idle(dt: float) -> void:
    # The popup owns input only. P9 keeps the animation clock and respects
    # explicit pause. Refresh the status when an action starts or finishes.
    var previous := action.kind
    super(dt)
    if menu.visible and action.kind != previous:
        menu.sync(self)

func track_pointer(screen_point: Vector2i, dt: float) -> void:
    var target := Vector2.ZERO
    if follow_pointer and look_index==0 and not detail and pose_index==0 and action.kind!=Activity.Kind.SLEEP:
        # Resolve both the cursor and the bridge of the nose in viewport
        # coordinates. The face turns with the rig, including middle drag.
        var joint := rig.get_bone_global_pose(head)
        var point := rig.to_global(joint*Vector3(0.,.24,.42))
        var delta := Vector2(screen_point-window.position)-camera.unproject_position(point)
        var axes := camera.global_basis.inverse()*rig.global_basis*joint.basis
        var screen_dir := Vector3(delta.x,-delta.y,0.)
        var local := Vector2(screen_dir.dot(axes.x),-screen_dir.dot(axes.y))
        var radius := maxf(1.,window.size.y*.40)
        var influence := smoothstep(.02,.94,axes.z.z)
        var magnitude := smoothstep(.018,1.25,local.length()/radius)
        target = local.normalized() * magnitude * influence
        target /= maxf(1.,absf(target.x)+absf(target.y))
    var value := tracking.lerp(target,1.-exp(-10.*dt))
    if value.distance_to(target)<.002: value=target
    if value == tracking: return
    tracking=value
    # Only the pupils move, leaving the silhouette untouched.
    var was_dirty := dirty
    apply_face()
    dirty=was_dirty

func apply_face() -> void:
    var manual := gaze
    if active and follow_pointer and look_index==0 and gaze==Vector2.ZERO and not detail and pose_index==0:
        var focus := 1. - smoothstep(0.,.20,action.look.length())
        gaze = action.look + tracking * focus
        gaze /= maxf(1.,absf(gaze.x)+absf(gaze.y))
    super()
    gaze=manual

func _save() -> void:
    save_in=-1.
    preferences.save(self)

func _changed() -> void:
    if desktop_ready: save_in=.35

func _keep_reachable() -> void:
    var rect := Prefs.fit(window.position,window.size.x,Prefs.work_areas())
    if window.size!=rect.size: window.size=rect.size
    if window.position!=rect.position: window.position=rect.position

func _release() -> void:
    var moved := gesture!=MOUSE_BUTTON_NONE and last_delta!=Vector2i.ZERO
    super()
    if desktop_ready and moved:
        _keep_reachable()
        _changed()

func _resize(requested: int) -> void:
    super(requested)
    _changed()

func _toggle_follow() -> void:
    follow_pointer=not follow_pointer
    tracking=Vector2.ZERO
    look_index=0
    set_gaze(Vector2.ZERO)
    _changed()

func _center() -> void:
    var area:=DisplayServer.screen_get_usable_rect(window.current_screen)
    window.position=area.position+(area.size-window.size)/2
    _changed()

func _defaults() -> void:
    follow_pointer=true
    tracking=Vector2.ZERO
    window.always_on_top=true
    _center()
    _changed()

func _shortcut(code: Key) -> void:
    var k := InputEventKey.new()
    k.keycode=code
    k.pressed=true
    super._input(k)

func _menu_command(id: String) -> void:
    if id in ["close","sleep","pat","pose","center","reset","quit"]:
        menu.hide()
    if id.begins_with("face"):
        _user_active()
        set_expression(id.trim_prefix("face").to_int())
    else:
        match id:
            "quit":
                shutdown()
                return
            "close": return
            "pin": window.always_on_top=not window.always_on_top
            "follow": _toggle_follow()
            "tail": set_tail(not b_tail.visible)
            "sleep": _shortcut(KEY_S)
            "pat": _shortcut(KEY_U)
            "pose": _shortcut(KEY_A)
            "pause": _shortcut(KEY_P)
            "smaller": _resize(window.size.x-64)
            "larger": _resize(window.size.x+64)
            "scale": _resize(DEFAULT_SIZE)
            "center": _center()
            "reset":
                _shortcut(KEY_R)
                _defaults()
    _changed()
    if menu.visible: menu.sync(self)

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing: return
    if menu.visible:
        if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
            menu.hide()
        return
    if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
        if gesture==MOUSE_BUTTON_NONE and _hit(Vector2i(event.position)):
            _cancel_touch()
            quiet=0.
            menu.show_at(self,window.position+Vector2i(event.position))
            window.set_input_as_handled()
        return
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_ESCAPE:
                shutdown()
                return
            KEY_I:
                _toggle_follow()
                return
        super(event)
        if event.keycode==KEY_R: _defaults()
        if event.keycode in [KEY_SPACE,KEY_T,KEY_E,KEY_Q,KEY_LEFT,KEY_RIGHT] or (event.keycode>=KEY_F1 and event.keycode<=KEY_F8) or (event.keycode>=KEY_1 and event.keycode<=KEY_8):
            _changed()
        return
    super(event)

func shutdown() -> void:
    if closing: return
    closing=true
    _save()
    print("P10 shutdown. Settings ", "saved" if preferences.message.is_empty() else "not saved")
    get_tree().quit()
