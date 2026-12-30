extends "res://scripts/p16d_desktop.gd"

const Dynamics=preload("res://scripts/p18_dynamics.gd")
var dynamics:=Dynamics.new()
var secondary:=2
var last_on:=2
var bound:=false

func _init() -> void:
    super()
    feedback=preload("res://scripts/p18_drag.gd").new()
    menu.free()
    menu=preload("res://scripts/p18_menu.gd").new()
    preferences=preload("res://scripts/p18_preferences.gd").new()
    if dev: preferences.path="user://desktop_p18_test.cfg"

func _ready() -> void:
    super()
    if not desktop_ready: return
    dynamics.bind(self)
    feedback.set("replacement",dynamics.replacement)
    bound=true
    if secondary: last_on=secondary
    update_title()
    print("P18 ready joints=",dynamics.links.size()," motion=",secondary," profile=",preferences.path)

func update_title() -> void:
    if not active: return
    var title:="DeepSeekPet P18"+(" · 测试 ×%d · 发尾%s"%[SPEEDS[speed],Dynamics.LEVELS[secondary]] if dev else "")
    var state:="暂停" if idle_paused else behavior_name()
    if nav.swimming() and traverse.part==Part.OFF: state=nav.label()
    var caption:="%s  /  %s  %s  %s  %s"%[title,"B" if b_tail.visible else "A",LABELS[expression],nav.LABELS[nav.mode],state]
    if window.title!=caption: window.title=caption

func _choose_setting(key: String,index: int) -> void:
    if key!="secondary":
        super(key,index)
        return
    if index<0 or index>=Dynamics.LEVELS.size(): return
    secondary=index
    if index: last_on=index
    _changed()
    update_title()
    menu.sync(self)

func _defaults() -> void:
    secondary=2
    last_on=2
    dynamics.interrupt()
    super()

func _input(event: InputEvent) -> void:
    if dev and desktop_ready and not closing and not selecting and not menu.visible and event is InputEventKey and \
            event.alt_pressed and event.pressed and not event.echo and event.keycode==KEY_D:
        _choose_setting("secondary",0 if secondary else last_on)
        return
    super(event)

func _resize(requested: int) -> void:
    dynamics.interrupt()
    super(requested)

func _impact(normal: Vector2,speed_px: float) -> void:
    super(normal,speed_px)
    if bound: dynamics.collide(normal,speed_px,body.scale)

func advance_idle(dt: float) -> void:
    if idle_paused or selecting or garment_key==KEY_K:
        dynamics.interrupt()
        return
    if not bound:
        super(dt)
        return
    var seconds:=frame_time if frame_time>0. else dt
    # Unwind in the reverse of the application order. P17 taps, P16D climbing,
    # P16 swimming and P15 key poses are all complete when the solver samples.
    var was_applied:=dynamics.applied
    dynamics.undo(rig)
    dynamics.prepare(secondary,minf(seconds,.1))
    feedback.set("replacement",dynamics.replacement)
    super(dt)
    dynamics.advance(self,seconds)
    if not dirty and (was_applied or dynamics.applied) and _moved(_outline_points()):
        _invalidate()
