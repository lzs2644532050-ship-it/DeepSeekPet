extends "res://scripts/p17_menu.gd"

const Routes=preload("res://scripts/p16d_activity.gd")
var tip:Label

func activity_page(stack: VBoxContainer) -> void:
    super(stack)
    var section:=card(stack,"屏幕与窗沿")
    stack.move_child(section.get_parent(),1)
    section.add_theme_constant_override("separation",5)
    primary(dropdown(section,"expedition","点播动作",Routes.TITLES),"go_edge","出发")
    switches(section,["auto_climb","auto_window"])
    buttons.auto_window.tooltip_text="只检测窗框位置和可见状态。靠近最近的可用窗沿，随窗口移动。"
    buttons.auto_climb.tooltip_text="自由活动时偶尔游向屏幕左右边缘，交替攀爬。"
    tip=label("",12,QUIET)
    tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    tip.custom_minimum_size.y=34
    section.add_child(tip)

func sync(pet: Node) -> void:
    super(pet)
    var n=pet.nav
    options.expedition.select(pet.expedition)
    var scanning:bool=n.part==Routes.Part.SCAN
    buttons.go_edge.disabled=pet.idle_paused or scanning
    options.expedition.disabled=scanning
    toggle("auto_climb",n.auto_climb,"自主攀爬")
    toggle("auto_window",n.auto_window,"自主上窗")
    var enabled:bool=n.mode==Nav.Mode.FREE and n.flags.swim and pet.brain.enabled
    buttons.auto_climb.disabled=not enabled
    buttons.auto_window.disabled=not enabled
    tip.text="点播可用整个工作区。自主活动遵守范围，窗沿上方要能容下角色。"
    if not enabled: tip.text="点播可用整个工作区。自主触发需自由活动、自主行为和空中游泳。"
    if n.status!="": tip.text=n.status
    if scanning: tip.text="正在寻找当前屏幕上可见的窗沿…"
    tip.add_theme_color_override("font_color",QUIET if n.status=="" else Color("a04643"))
