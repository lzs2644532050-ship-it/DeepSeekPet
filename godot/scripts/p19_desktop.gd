extends "res://scripts/p18_desktop.gd"

const VERSION:="1.1.0"
const WATER_IDLE:=24.
var water_idle:=0.

func _init() -> void:
    super()
    dynamics=preload("res://scripts/p19_dynamics.gd").new()
    preferences=preload("res://scripts/p19_preferences.gd").new()
    if dev: preferences.path="user://desktop_p19_test.cfg"

func update_title() -> void:
    if not active: return
    var title:="DeepSeekPet "+VERSION
    if dev: title+=" · 测试 ×%d · 发尾%s"%[SPEEDS[speed],Dynamics.LEVELS[secondary]]
    var state:="暂停" if idle_paused else behavior_name()
    if nav.swimming() and traverse.part==Part.OFF: state=nav.label()
    var caption:="%s  /  %s  %s  %s  %s"%[title,"B" if b_tail.visible else "A",LABELS[expression],nav.LABELS[nav.mode],state]
    if window.title!=caption: window.title=caption

func _process(dt: float) -> void:
    super(dt)
    if not desktop_ready or closing: return
    # Keep the non-activating overlay warm across repeat taps and sleeping
    # bubbles. Let it exit on prolonged inactivity, including while paused.
    if not splash or splash.visible or splash.pipe.is_empty():
        water_idle=0.
    else:
        water_idle+=dt
        if water_idle>=WATER_IDLE:
            splash.close()
            water_idle=0.
