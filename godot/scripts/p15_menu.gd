extends "res://scripts/p14_menu.gd"

func _ready() -> void:
    super()
    var stack:=buttons.pat.get_parent().get_parent() as VBoxContainer
    stack.add_theme_constant_override("separation",4)
    var line:=row(stack)
    button(line,"step_prev","‹").tooltip_text="上一个姿态动作"
    button(line,"step_play","").custom_minimum_size.x=129
    button(line,"step_next","›").tooltip_text="下一个姿态动作"
    button(line,"step_seat","坐下").custom_minimum_size.x=68
    stack.move_child(line,buttons.pat.get_parent().get_index()+1)

func sync(pet: Node) -> void:
    super(pet)
    var i:int=pet.choice
    buttons.step_play.text="播放 · "+pet.Pose.LABELS[i]
    buttons.step_play.tooltip_text=pet.Pose.NAMES[i]+"   Shift+"+str((i+1)%10)
    buttons.step_play.disabled=pet.idle_paused
    buttons.step_seat.disabled=pet.idle_paused
    buttons.step_seat.text="起身" if pet.seated() else "坐下"
    if pet.sleeping_sit(): buttons.sleep.text="叫醒"
    if pet.current_clip>=0 and not pet.idle_paused:
        state_line.text=pet.behavior_name()+"  ·  "+pet.LABELS[pet.expression]
