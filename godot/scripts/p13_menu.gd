extends "res://scripts/p10_menu.gd"

const Settings := preload("res://scripts/p13_preferences.gd")
const Brain := preload("res://scripts/p13_brain.gd")
var stats: Label
var refresh_in := 0.

func _ready() -> void:
    super()
    var stack := buttons.pat.get_parent().get_parent() as VBoxContainer
    var switches := row(stack)
    button(switches,"autonomy","自主行为").tooltip_text = "控制自主小动作，自动睡眠可单独设置"
    button(switches,"auto_sleep","自动睡眠").tooltip_text = "关闭后仍可手动睡眠和唤醒"
    var levels := row(stack)
    var caption := label("活跃程度",14,INK)
    caption.custom_minimum_size.x = 94.
    levels.add_child(caption)
    for i in 3:
        button(levels,"level"+str(i),["安静","正常","活泼"][i])
    var times := row(stack)
    var after := label("多久后入睡",14,INK)
    after.custom_minimum_size.x = 94.
    times.add_child(after)
    button(times,"earlier","−")
    button(times,"delay","3 分钟").tooltip_text = "按此恢复 3 分钟"
    button(times,"later","＋")
    var anchor: int = buttons.follow.get_parent().get_index()
    for part in [switches,levels,times]:
        stack.move_child(part,anchor)
        anchor += 1
    set_process(false)
    if get_parent().dev:
        stats = label("",12,QUIET)
        stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        stack.add_child(stats)
        var tools := row(stack)
        button(tools,"prev_clip","‹").tooltip_text = "上一个动作"
        button(tools,"play_clip","").custom_minimum_size.x = 142
        button(tools,"next_clip","›").tooltip_text = "下一个动作"
        button(tools,"speed","").tooltip_text = "F9 切换模拟速度，动作保持原速"
        buttons.speed.custom_minimum_size.x = 79
        visibility_changed.connect(func(): set_process(visible))

func _process(dt: float) -> void:
    refresh_in -= dt
    if refresh_in<=0.:
        _stats(get_parent().brain)
        refresh_in=.20

func _stats(b: Brain) -> void:
    stats.text="精力 %d   心情 %d   好奇 %d   无聊 %d   困倦 %d"%[
        roundi(b.energy),roundi(b.mood),roundi(b.curiosity),roundi(b.boredom),roundi(b.sleepiness)]

func sync(pet: Node) -> void:
    super(pet)
    if not pet.idle_paused and pet.preferences.message.is_empty():
        state_line.text = pet.behavior_name()+"  ·  "+pet.LABELS[pet.expression]
    for i in 3: choose(buttons["level"+str(i)],pet.brain.level==i)
    choose(buttons.autonomy,pet.brain.enabled)
    choose(buttons.auto_sleep,pet.brain.auto_sleep)
    buttons.autonomy.text = ("✓ " if pet.brain.enabled else "")+"自主行为"
    buttons.auto_sleep.text = ("✓ " if pet.brain.auto_sleep else "")+"自动睡眠"
    var seconds := int(pet.sleep_after)
    buttons.delay.text = "%d 分钟"%(seconds/60) if seconds>=60 else "%d 秒"%seconds
    buttons.earlier.disabled = seconds<=Settings.TIMES.front()
    buttons.later.disabled = seconds>=Settings.TIMES.back()
    if stats:
        _stats(pet.brain)
        buttons.speed.text="计时 ×%d"%pet.SPEEDS[pet.speed]
        buttons.play_clip.text="播放 · "+Brain.NAMES[Brain.PREVIEWS[pet.dev_clip]]
        buttons.play_clip.disabled=not pet._can_touch()
        buttons.play_clip.tooltip_text="Ctrl+%d"%((pet.dev_clip+1)%10)
