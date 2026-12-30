extends PopupPanel

signal command(id: String)
const INK := Color("233662")
const QUIET := Color("536996")
const BLUE := Color("4259b6")
const PALE := Color("eaf0fd")
const NAMES := ["微笑","平静","惊讶","害羞","鼓腮","轻笑","认真","委屈"]
var buttons := {}
var state_line: Label

class Whale extends Control:
    func _draw() -> void:
        var ocean := Color("536dd3")
        var cloud := Color("fbfcff")
        draw_circle(Vector2(22,22),21.,Color("e0ebff"),true,-1.,true)
        draw_colored_polygon(PackedVector2Array([Vector2(29,24),Vector2(32,15),Vector2(36,21),Vector2(41,20),Vector2(37,26),Vector2(30,28)]),ocean)
        draw_set_transform(Vector2(20,24),0.,Vector2(1.18,.90))
        draw_circle(Vector2.ZERO,11.6,ocean,true,-1.,true)
        draw_set_transform(Vector2(20,29),0.,Vector2(1.44,.64))
        draw_circle(Vector2.ZERO,7.7,cloud,true,-1.,true)
        draw_set_transform(Vector2.ZERO)
        for x in [14.,24.]:
            draw_circle(Vector2(x,23),1.5,INK,true,-1.,true)
            draw_circle(Vector2(x+(.0 if x<20. else 1.),26),1.3,Color("ffb4c7"),true,-1.,true)
        draw_arc(Vector2(19,23),1.4,0.,PI,10,INK,1.2,true)
        for side in [-1.,1.]:
            draw_arc(Vector2(20+side*4,14),4.,PI,TAU,18,Color("91bcfc"),2.4,true)

func box(fill: Color, radius := 9) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = fill
    style.set_corner_radius_all(radius)
    style.set_content_margin_all(3.)
    return style

func label(text: String, font_size: int, ink: Color) -> Label:
    var field := Label.new()
    field.text = text
    field.add_theme_color_override("font_color",ink)
    field.add_theme_font_size_override("font_size",font_size)
    return field

func row(parent: Control) -> HBoxContainer:
    var line := HBoxContainer.new()
    line.add_theme_constant_override("separation",6)
    parent.add_child(line)
    return line

func button(parent: Control, id: String, text: String) -> Button:
    var b := Button.new()
    b.text = text
    b.flat = false
    b.custom_minimum_size.y = 34
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    b.add_theme_font_size_override("font_size",14)
    b.add_theme_stylebox_override("hover",box(Color("d9e6ff")))
    b.add_theme_stylebox_override("pressed",box(Color("c7d7fc")))
    b.add_theme_stylebox_override("disabled",box(Color("edf1f8")))
    b.add_theme_color_override("font_hover_color",INK)
    b.add_theme_color_override("font_pressed_color",INK)
    b.add_theme_color_override("font_disabled_color",Color("91a0bb"))
    var outline := box(Color.TRANSPARENT)
    outline.set_border_width_all(2)
    outline.border_color=Color("83a4f3")
    b.add_theme_stylebox_override("focus",outline)
    b.pressed.connect(func(): command.emit(id))
    buttons[id] = b
    choose(b,false)
    parent.add_child(b)
    return b

func choose(b: Button, chosen: bool) -> void:
    b.add_theme_stylebox_override("normal",box(BLUE if chosen else PALE))
    for key in ["font_color","font_focus_color"]:
        b.add_theme_color_override(key,Color.WHITE if chosen else INK)

func _ready() -> void:
    title = "DeepSeekPet · 桌宠设置"
    force_native = true
    transparent = true
    transparent_bg = true
    borderless = true
    var panel := box(Color("f9fbff"),18)
    panel.set_content_margin_all(15.)
    panel.set_border_width_all(1)
    panel.border_color = Color("c7d6f1")
    add_theme_stylebox_override("panel",panel)
    var stack := VBoxContainer.new()
    stack.custom_minimum_size.x=302.
    stack.add_theme_constant_override("separation",9)
    add_child(stack)
    var header := row(stack)
    var mark := Whale.new()
    mark.custom_minimum_size=Vector2(47,44)
    header.add_child(mark)
    var headings := VBoxContainer.new()
    headings.add_theme_constant_override("separation",0)
    headings.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    headings.add_child(label("冬装小肥鱼",18,INK))
    state_line=label("",12,QUIET)
    headings.add_child(state_line)
    header.add_child(headings)
    var close := button(header,"close","×")
    close.size_flags_horizontal=Control.SIZE_SHRINK_END
    close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    close.custom_minimum_size.x=34
    close.tooltip_text="关闭菜单"
    close.add_theme_font_size_override("font_size",20)
    stack.add_child(label("表情",13,QUIET))
    for r in 2:
        var line := row(stack)
        for i in 4:
            var index := r*4+i
            button(line,"face"+str(index),NAMES[index]).tooltip_text="F"+str(index+1)
    stack.add_child(label("动作",13,QUIET))
    var actions := row(stack)
    button(actions,"pat","摸摸头")
    button(actions,"sleep","打个盹")
    button(actions,"pose","小动作")
    button(actions,"pause","暂停")
    var options := row(stack)
    button(options,"follow","视线跟随")
    button(options,"pin","窗口置顶")
    button(options,"tail","上翘尾")
    var scale_row := row(stack)
    var scale_text := label("桌宠大小",14,INK)
    scale_text.custom_minimum_size.x=94.
    scale_row.add_child(scale_text)
    button(scale_row,"smaller","−")
    button(scale_row,"scale","100%").tooltip_text="恢复默认大小"
    button(scale_row,"larger","＋")
    var footer := row(stack)
    button(footer,"center","回到中央")
    button(footer,"reset","恢复默认")
    var exit_button := button(footer,"quit","退出桌宠")
    exit_button.add_theme_color_override("font_color",Color("ab3c64"))
    exit_button.add_theme_stylebox_override("normal",box(Color("fcebf2")))

func sync(pet: Node) -> void:
    var asleep: bool = pet.action.kind == pet.Activity.Kind.SLEEP
    var status: String = "已暂停" if pet.idle_paused else pet.Activity.NAMES[pet.action.kind]
    if pet.detail or pet.pose_index!=0: status="检查视图"
    state_line.text = status+"  ·  "+pet.LABELS[pet.expression]
    if not pet.preferences.message.is_empty(): state_line.text=pet.preferences.message
    for i in NAMES.size():
        choose(buttons["face"+str(i)],pet.expression==i)
    buttons.sleep.text="叫醒" if asleep else "打个盹"
    buttons.pause.text="继续" if pet.idle_paused else "暂停"
    for id in ["sleep","pat","pose"]:
        buttons[id].disabled = not pet._can_touch()
    buttons.tail.text="下垂尾" if pet.b_tail.visible else "上翘尾"
    buttons.scale.text="%d%%"%roundi(100.*pet.window.size.x/pet.DEFAULT_SIZE)
    buttons.smaller.disabled=pet.window.size.x<=pet.MIN_SIZE
    var room:=DisplayServer.screen_get_usable_rect(pet.window.current_screen).size
    buttons.larger.disabled=pet.window.size.x>=mini(pet.MAX_SIZE,mini(room.x,room.y))
    choose(buttons.pin,pet.window.always_on_top)
    choose(buttons.follow,pet.follow_pointer)
    buttons.pin.text=("✓ " if pet.window.always_on_top else "")+"窗口置顶"
    buttons.follow.text=("✓ " if pet.follow_pointer else "")+"视线跟随"

func show_at(pet: Node, point: Vector2i) -> void:
    sync(pet)
    reset_size()
    var bounds := DisplayServer.screen_get_usable_rect(pet.window.current_screen)
    var extent := Vector2i(get_contents_minimum_size()).max(Vector2i(332,1))
    # Keep the eyes visible while choosing expressions. Prefer the free
    # space beside the silhouette and flip left near the screen edge.
    var shape: Rect2i = pet.mask.get_used_rect()
    shape.position += pet.window.position
    var start := Vector2i(shape.end.x+12,point.y-92)
    if start.x+extent.x>bounds.end.x:
        start.x=shape.position.x-extent.x-12
        if start.x<bounds.position.x:
            start.x=point.x+12 if point.x<bounds.get_center().x else point.x-extent.x-12
    popup(Rect2i(start.clamp(bounds.position,(bounds.end-extent).max(bounds.position)),extent))

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        set_input_as_handled()
        hide()
