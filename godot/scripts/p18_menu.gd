extends "res://scripts/p16d_menu.gd"

func settings_page(stack: VBoxContainer) -> void:
    super(stack)
    var group:Control=options.strength.get_parent().get_parent()
    dropdown(group,"secondary","头发与尾巴",preload("res://scripts/p18_dynamics.gd").LEVELS)
    options.secondary.tooltip_text="调整头发、毛球和鲸尾的惯性。关闭时沿用原动作，不影响松手物理和点击互动。"

func sync(pet: Node) -> void:
    super(pet)
    options.secondary.select(pet.secondary)
