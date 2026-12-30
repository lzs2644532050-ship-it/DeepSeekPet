extends "res://scripts/p16_desktop.gd"

const Pick=preload("res://scripts/p17_pick.gd")
const Z=Pick.Zone
const Spray=preload("res://scripts/p17_splash.gd")
var picker:Pick
var reactions:=preload("res://scripts/p17_reactions.gd").new()
var splash:Spray
var special:=true
var armed:=false
var down_at:=Vector2.ZERO
var generation:=0
var last_zone:=Z.NONE
var last_result:=0
var dream_in:=0.
var dream_rng:=RandomNumberGenerator.new()

func _init() -> void:
    super()
    menu.free()
    menu=preload("res://scripts/p17_menu.gd").new()
    preferences=preload("res://scripts/p17_preferences.gd").new()
    if dev: preferences.path="user://desktop_p17_test.cfg"

func _ready() -> void:
    super()
    if not desktop_ready: return
    reactions.install(self)
    if dev: dream_rng.seed=171717
    else: dream_rng.randomize()
    if DisplayServer.get_name()!="headless":
        picker=Pick.new()
        picker.setup(self)
    update_title()
    print("P17 ready special=",special," rig=",rig.get_bone_count()," profile=",preferences.path)

func update_title() -> void:
    if not active: return
    var title:="DeepSeekPet P17"+(" · 测试 ×%d"%SPEEDS[speed] if dev else "")
    var status:="暂停" if idle_paused else (nav.label() if nav.swimming() else behavior_name())
    var caption:="%s  /  %s  %s  %s  %s"%[title,"B" if b_tail.visible else "A",LABELS[expression],nav.LABELS[nav.mode],status]
    if window.title!=caption: window.title=caption

func _defaults() -> void:
    disarm()
    special=true
    super()

func disarm() -> void:
    generation+=1
    armed=false
    dream_in=0.
    reactions.cancel()
    if splash: splash.stop()

func _menu_command(id: String) -> void:
    if id=="special":
        special=not special
        disarm()
        if not special and splash: splash.close()
        _changed()
        menu.sync(self)
        return
    super(id)

func _opened() -> void:
    generation+=1
    armed=false
    super()

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing or selecting: return
    var before:=gesture
    var attempt:bool=event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and before==MOUSE_BUTTON_NONE and not menu.visible
    if event is InputEventKey and event.pressed and not event.echo:
        generation+=1
        armed=false
    super(event)
    if before==MOUSE_BUTTON_NONE and gesture!=MOUSE_BUTTON_NONE:
        generation+=1
        if gesture==MOUSE_BUTTON_MIDDLE:
            reactions.cancel()
        elif attempt and special and picker and _can_touch():
            down_at=event.position
            armed=true
            tap=false # P9's head click is routed after depth selection. Hover stroking stays in P9.
    if event is InputEventMouseButton and not event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
        armed=false

func _apply_gesture(offset: Vector2i) -> void:
    if armed and Vector2(offset).length()>TAP_SLOP:
        disarm() # Once outside the slop, moving back cannot turn a drag into a tap.
    super(offset)

func _release() -> void:
    var click:=armed and normal_up and gesture==MOUSE_BUTTON_LEFT and not dragging and _can_touch() and Time.get_ticks_msec()-press_ms<=TAP_MS
    if not normal_up: generation+=1
    armed=false
    super()
    if click: resolve_click(down_at,generation)

func resolve_click(point: Vector2,ticket: int) -> void:
    if picker.pending: return
    var id:=await picker.pick(self,point)
    if ticket!=generation or closing or not special or not _can_touch() or gesture!=MOUSE_BUTTON_NONE or menu.visible: return
    react(id)

func react(id: int) -> void:
    last_zone=id
    last_result=reactions.accept(id) if special and _can_touch() else 0
    if not last_result: return
    if id in [Z.HEAD,Z.HOOD]:
        _start(Activity.Kind.PAT)
        return
    if sleeping_sit(): _sleep_switch()
    if id==Z.SPOUT: emit_water(id,Spray.DROP,last_result==2)
    if id==Z.CHARM: emit_water(id,Spray.PEARL)
    _boost()

func emit_water(id: int,kind: int,big:=false) -> void:
    if not picker: return
    if not splash:
        splash=Spray.new()
        add_child(splash)
    splash.send(self,reactions.source(self,id),kind,big)

func set_expression(index: int) -> void:
    reactions.face_name=""
    reactions.face_mix=0.
    super(index)

func apply_face() -> void:
    var saved:=gaze
    if look_index==0 and reactions.glance!=Vector2.ZERO: gaze=reactions.glance
    super()
    gaze=saved
    if active: reactions.blend_face(self)

func _schedule_idle(dt: float) -> void:
    if not nav.active() and reactions.running() and not sleeping_sit() and motion.current()!=Act.SLEEP:
        return
    super(dt)

func advance_idle(dt: float) -> void:
    if idle_paused or selecting or garment_key==KEY_K: return
    if not desktop_ready or reactions.armature.is_empty():
        super(dt)
        return
    var seconds:=minf(frame_time if frame_time>0. else dt,.25)
    var previous:=reactions.running()
    var had_face:=reactions.face_mix>0. or reactions.glance!=Vector2.ZERO
    if previous or not reactions.saved.is_empty(): reactions.undo(self)
    super(dt)
    reactions.tick(seconds)
    if previous:
        reactions.draw(self)
        if had_face or reactions.face_mix>0. or reactions.glance!=Vector2.ZERO: apply_face()
        _invalidate()
    if special and (current_clip==Clip.SLEEP or motion.current()==Act.SLEEP) and not menu.visible:
        if dream_in<=0.: dream_in=dream_rng.randf_range(4.5,9.)
        dream_in-=seconds
        if dream_in<=0.:
            emit_water(Z.SPOUT,Spray.DREAM)
            dream_in=dream_rng.randf_range(7.,14.)
    else: dream_in=0.
    if splash and splash.visible: splash.advance(self,seconds)

func _frame_limit() -> int:
    if not idle_paused and reactions.running(): return INTERACTIVE
    return super()

func _cache_alpha() -> void:
    if reactions.running() and not nav.moving() and not align_pending and gesture==MOUSE_BUTTON_NONE and mask!=null and mask.get_size()==window.size:
        var interval:=1./15. if reactions.elapsed.has(Z.SPOUT) else 1./24.
        if Time.get_ticks_usec()-last_mask_us<int(interval*1000000.)-500: return
    super()

func shutdown() -> void:
    disarm()
    if splash: splash.close()
    super()
