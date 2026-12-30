extends Window

var field:=Label.new()
var wait:=0.

func _ready() -> void:
    title="P16 · 活动诊断"
    force_native=true
    borderless=true
    unresizable=true
    unfocusable=true
    mouse_passthrough=true
    always_on_top=true
    size=Vector2i(380,242)
    var bg:=ColorRect.new()
    bg.color=Color("17264a")
    add_child(bg)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    field.position=Vector2(14,10)
    field.add_theme_font_size_override("font_size",14)
    field.add_theme_color_override("font_color",Color("eef6ff"))
    add_child(field)

func _process(dt: float) -> void:
    wait-=dt
    if not visible or wait>0.: return
    wait=.20
    var p=get_parent()
    var n=p.nav
    var b=p.brain
    var s=n.surface
    position=p.body.area.position+Vector2i(18,18)
    field.text="P16   %s    %s    %s    %d FPS\n"%[n.LABELS[n.mode],p.behavior_name(),n.label(),Engine.get_frames_per_second()]
    field.text+="目标 %s   支点 %s\n"%[Vector2i(n.target),Vector2i(s.point(p))]
    field.text+="窗口 %s   速度 %s px/s\n"%[p.window.position,Vector2i(n.velocity)]
    field.text+="鞋底 %d / %d   地面 %d\n"%[s.feet[0]+p.window.position.y,s.feet[1]+p.window.position.y,s.floor_y]
    field.text+="区域 %s  %s\n"%[Vector2i(s.region.position),Vector2i(s.region.size)]
    field.text+="精力 %.0f  心情 %.0f  好奇 %.0f  无聊 %.0f  困 %.0f\n"%[b.energy,b.mood,b.curiosity,b.boredom,b.sleepiness]
    field.text+="冷却 %.1fs  下次 %.1fs  无操作 %.1fs\n"%[n.cooldown,n.wait,n.inactive]
    field.text+="行程 %d   小跑 %d   抵达 %d   模拟 ×%d"%[n.trips,n.runs,n.arrivals,p.SPEEDS[p.speed]]
    field.text+="\n鼠标冷却 %.1fs   候选 %d   探索 %d   游泳 %d"%[n.roam.mouse_cool,n.roam.considered,n.roam.visits,n.roam.airborne]
