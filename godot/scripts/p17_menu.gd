extends "res://scripts/p16_menu.gd"

func settings_page(stack: VBoxContainer) -> void:
    super(stack)
    var line:Control=buttons.auto_sleep.get_parent()
    var b:=button(line,"special","特殊互动")
    b.alignment=HORIZONTAL_ALIGNMENT_LEFT
    b.add_theme_font_size_override("font_size",13)
    b.tooltip_text="点击喷水、侧鳍、鲸鱼挂件、毛球或尾巴。连点喷水或尾巴可触发表情。"

func sync(pet: Node) -> void:
    super(pet)
    toggle("special",pet.special,"特殊互动")
    if pet.splash and pet.splash.disabled:
        saved.text="特效窗口不可用，保留骨骼互动。"
