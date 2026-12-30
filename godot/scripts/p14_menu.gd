extends "res://scripts/p13_menu.gd"

func _ready() -> void:
    super()
    var stack := buttons.pat.get_parent().get_parent() as VBoxContainer
    stack.add_theme_constant_override("separation",6)
    _choices(stack,"物理模式","mode",["自由悬浮","重力"])
    _choices(stack,"物理强度","strength",["轻柔","标准","强劲"])
    buttons.mode0.tooltip_text = "松手后滑行一小段，逐渐停下"
    buttons.mode1.tooltip_text = "拖动松手后落到当前屏幕工作区底部"

func _choices(stack: VBoxContainer, title_text: String, prefix: String, options: Array) -> void:
    var line := row(stack)
    var caption := label(title_text,14,INK)
    caption.custom_minimum_size.x = 94.
    line.add_child(caption)
    for i in options.size(): button(line,prefix+str(i),options[i])
    stack.move_child(line,buttons.follow.get_parent().get_index())

func choose(b: Button, chosen: bool) -> void:
    super(b,chosen)
    b.add_theme_stylebox_override("hover",box(Color("526bc8") if chosen else Color("d9e6ff")))
    b.add_theme_color_override("font_hover_color",Color.WHITE if chosen else INK)

func sync(pet: Node) -> void:
    super(pet)
    for i in 2: choose(buttons["mode"+str(i)],pet.body.mode==i)
    for i in 3: choose(buttons["strength"+str(i)],pet.body.strength==i)
