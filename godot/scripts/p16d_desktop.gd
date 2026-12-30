extends "res://scripts/p17_desktop.gd"

const Routes=preload("res://scripts/p16d_activity.gd")
const Part=Routes.Part
var traverse:=Routes.new()
var expedition:=0
var placing_foot:=false

func _init() -> void:
    super()
    body=preload("res://scripts/p16d_motion.gd").new()
    nav=traverse
    menu.free()
    menu=preload("res://scripts/p16d_menu.gd").new()
    preferences=preload("res://scripts/p16d_preferences.gd").new()
    if dev: preferences.path="user://desktop_p16d_test.cfg"

func _ready() -> void:
    super()
    if not desktop_ready: return
    print("P16D ready climb=",traverse.auto_climb," ledges=",traverse.auto_window," profile=",preferences.path)

func behavior_name() -> String:
    if traverse.part!=Part.OFF and not dragging: return traverse.label()
    return super()

func update_title() -> void:
    if not active: return
    var title:="DeepSeekPet P16D"+(" · 测试 ×%d"%SPEEDS[speed] if dev else "")
    var state:="暂停" if idle_paused else behavior_name()
    if nav.swimming() and traverse.part==Part.OFF: state=nav.label()
    var caption:="%s  /  %s  %s  %s  %s"%[title,"B" if b_tail.visible else "A",LABELS[expression],nav.LABELS[nav.mode],state]
    if window.title!=caption: window.title=caption

func reset_settings() -> void:
    traverse.cancel(self,0.)
    traverse.climb.undo(self)
    traverse=Routes.new()
    nav=traverse
    nav.initialize(self)
    expedition=0
    if debug_view: debug_view.hide()
    _changed()
    surface_refresh()
    update_title()

func _choose_setting(key: String,index: int) -> void:
    if key=="expedition":
        expedition=index
        traverse.status=""
        menu.sync(self)
        return
    super(key,index)

func _menu_command(id: String) -> void:
    if id=="go_edge":
        traverse.begin_job(self,expedition)
        if menu.visible: menu.sync(self)
        return
    if id in ["auto_climb","auto_window"]:
        traverse.set(id,not traverse.get(id))
        _changed()
        menu.sync(self)
        return
    if id in ["pat","sleep","step_seat"] and traverse.attached():
        menu.hide()
        if id=="pat": _start(Activity.Kind.PAT)
        elif id=="sleep": _sleep_switch()
        else: play_stage(Clip.UP if seated() else Clip.DOWN)
        return
    if id in ["home","recall","halt","center","reset","ground","select_area","reset_nav","sleep","step_play","step_seat"] or id.begins_with("activity"):
        traverse.stop_at_input(self)
    super(id)

func play_stage(id: int) -> void:
    if traverse.attached() and id>=Clip.DOWN and _can_touch() and gesture==MOUSE_BUTTON_NONE:
        traverse.preserve=true
        traverse.cancel(self)
        traverse.preserve=false
        manual_sleep=id in [Clip.DOZE,Clip.SLEEP]
        nav_clip(id)
        return
    super(id)

func _play(id: int,priority: int) -> bool:
    var keep:=traverse.preserve
    if id==Act.PAT and traverse.attached(): traverse.preserve=true
    var accepted:=super(id,priority)
    traverse.preserve=keep
    return accepted

func _opened() -> void:
    traverse.preserve=true
    super()
    traverse.preserve=false

func _closed() -> void:
    if traverse.part==Part.SCAN and traverse.anchor.is_empty(): traverse.cancel(self)
    traverse.preserve=true
    super()
    traverse.preserve=false

func _apply_gesture(offset: Vector2i) -> void:
    super(offset)
    if dragging: traverse.stop_at_input(self)

func _resize(requested: int) -> void:
    if desktop_ready: traverse.stop_at_input(self)
    super(requested)

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing or selecting: return
    if not menu.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_S and traverse.attached():
        if not idle_paused: _sleep_switch()
        return
    if dev and not menu.visible and event is InputEventKey and event.pressed and not event.echo and event.alt_pressed:
        var key: int=[KEY_J,KEY_K,KEY_W,KEY_E].find(event.keycode)
        if key>=0:
            traverse.begin_job(self,key)
            return
    super(event)

func _schedule_idle(dt: float) -> void:
    if traverse.part!=Part.OFF or traverse.drop_later:
        traverse.tick(self,minf(.25,frame_time if frame_time>0. else dt))
    else: super(dt)

func _defer_save() -> bool:
    return traverse.attached() or super()

func _cache_alpha() -> void:
    if traverse.part==Part.STAY and not align_pending and mask!=null and not reactions.running() and not motion.moving():
        if Time.get_ticks_usec()-last_mask_us<72000: return
    if traverse.part==Part.CLIMB and not align_pending and mask!=null and mask.get_size()==window.size:
        if Time.get_ticks_usec()-last_mask_us<41000: return
    super()

func _place() -> void:
    # A P15 stride on an application window is committed together with its
    # vertical contact and the window delta at the end of this frame.
    if not placing_foot: super()

func foot_offset(joint: int) -> float:
    var tr:=camera.global_transform.affine_inverse()*rig.global_transform*rig.get_bone_global_pose(joint)
    return tr.origin.x*window.size.x/camera.size

func advance_idle(dt: float) -> void:
    if idle_paused or selecting or garment_key==KEY_K: return
    var climb=traverse.climb
    var stance:=-1
    var offset:=0.
    placing_foot=traverse.part==Part.WALK and not menu.visible and gesture==MOUSE_BUTTON_NONE
    if placing_foot and steps.contact>=0:
        stance=joints["Foot"+Pose.SIDE[steps.contact]]
        offset=foot_offset(stance)
    climb.undo(self)
    super(dt)
    placing_foot=false
    # When an obstacle cuts a stride short P15 eases the leg back to rest.
    # Let the torso settle over the planted foot during that blend.
    if stance>=0 and traverse.part==Part.WALK and (braking>0. or current_clip<0):
        body.position.x+=offset-foot_offset(stance)
    if not desktop_ready: return
    var seconds:=minf(.25,frame_time if frame_time>0. else dt)
    if traverse.part!=Part.CLIMB and climb.weight>0.:
        climb.weight=move_toward(climb.weight,0.,seconds*4.5)
        if climb.weight==0.: _invalidate()
    if climb.weight>0.:
        climb.pose(self)
        _invalidate()
    # Keep a moving support independent of the P14 desktop floor. Only
    # the P15 gait advances x, while the current stance supplies y.
    if traverse.attached() and gesture==MOUSE_BUTTON_NONE and not menu.visible:
        body.grounded=false
        nav.surface.support(self)
        body.position.y=traverse.anchor.rect.position.y-nav.surface.contact_y
        body.constrain()
        _place()

func shutdown() -> void:
    traverse.windows.stop()
    super()
