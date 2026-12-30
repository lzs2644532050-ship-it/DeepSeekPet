extends "res://scripts/p10_menu.gd"

# Reuse P10's native popup, placement, whale mark and basic controls.
# Build the P16 pages directly, without constructing hidden legacy grids.
const Nav=preload("res://scripts/p16_activity.gd")
const Settings=preload("res://scripts/p13_preferences.gd")
const TABS:=["互动","活动","设置","测试"]
const MIST:=Color("eef3ff")
const OUTLINE:=Color("dce5f6")
const SWITCHES:={"follow":"视线跟随","pin":"窗口置顶","autonomy":"自主行为","auto_sleep":"自动睡眠","debug":"显示诊断"}
signal selected(key: String,index: int)
var pages:Array[VBoxContainer]=[]
var options:={}
var help:Label
var stats:Label
var saved:Label
var scroll:ScrollContainer
var refresh:=0.
var current:=0
var active_tab:StyleBoxFlat
var idle_tab:StyleBoxFlat
var normal_switch:StyleBoxFlat
var on_switch:StyleBoxFlat
var check_mark:Texture2D
var empty_mark:Texture2D
var meters:={}

func surface(fill: Color,pad: int,radius:=10) -> StyleBoxFlat:
    var style:=box(fill,radius)
    style.set_content_margin_all(pad)
    return style

func card(parent: Control,heading: String) -> VBoxContainer:
    var frame:=PanelContainer.new()
    var style:=surface(Color.WHITE,12,12)
    style.set_border_width_all(1)
    style.border_color=OUTLINE
    frame.add_theme_stylebox_override("panel",style)
    parent.add_child(frame)
    var stack:=VBoxContainer.new()
    stack.add_theme_constant_override("separation",7)
    frame.add_child(stack)
    stack.add_child(label(heading,13,BLUE))
    return stack

func title_row(stack: Control,heading: String) -> HBoxContainer:
    var line:=row(stack)
    var field:=label(heading,14,INK)
    field.custom_minimum_size.x=78
    line.add_child(field)
    return line

func primary(parent: Control,id: String,caption: String) -> Button:
    var b:=button(parent,id,caption)
    b.add_theme_stylebox_override("normal",box(BLUE))
    b.add_theme_stylebox_override("hover",box(Color("536ed2")))
    b.add_theme_stylebox_override("pressed",box(Color("344796")))
    for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
        b.add_theme_color_override(key,Color.WHITE)
    b.size_flags_horizontal=Control.SIZE_SHRINK_END
    b.custom_minimum_size.x=62
    return b

func dropdown(stack: Control,key: String,caption: String,entries: Array) -> HBoxContainer:
    var line:=title_row(stack,caption)
    var field:=OptionButton.new()
    field.name=key
    field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    field.custom_minimum_size.y=34
    field.fit_to_longest_item=false
    field.clip_text=true
    field.add_theme_font_size_override("font_size",14)
    field.add_theme_constant_override("arrow_margin",10)
    field.add_theme_constant_override("modulate_arrow",1)
    for state in ["normal","pressed","hover","disabled"]:
        var style:=surface(MIST if state=="normal" else Color("f2f4f9") if state=="disabled" else Color("dce7ff"),5,8)
        style.content_margin_left=11
        field.add_theme_stylebox_override(state,style)
    for name_key in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
        field.add_theme_color_override(name_key,INK)
    field.add_theme_color_override("font_disabled_color",Color("8392b0"))
    var focus:=box(Color.TRANSPARENT,8)
    focus.set_border_width_all(2)
    focus.border_color=Color("92adf0")
    field.add_theme_stylebox_override("focus",focus)
    var list:=field.get_popup()
    var panel:=surface(Color.WHITE,5,8)
    panel.set_border_width_all(1)
    panel.border_color=Color("c5d5ee")
    list.add_theme_stylebox_override("panel",panel)
    list.add_theme_stylebox_override("hover",box(Color("dce7ff"),6))
    list.add_theme_color_override("font_color",INK)
    list.add_theme_color_override("font_hover_color",BLUE)
    list.add_theme_color_override("font_disabled_color",Color("96a4bf"))
    list.add_theme_font_size_override("font_size",14)
    list.add_theme_constant_override("v_separation",10)
    list.add_theme_constant_override("item_start_padding",5)
    list.add_theme_constant_override("gutter_compact",1)
    list.add_theme_icon_override("radio_checked",check_mark)
    list.add_theme_icon_override("radio_unchecked",empty_mark)
    for entry in entries: field.add_item(entry)
    field.item_selected.connect(func(i: int): selected.emit(key,i))
    options[key]=field
    line.add_child(field)
    return line

func switches(stack: Control,ids: Array) -> void:
    var line:HBoxContainer
    for i in ids.size():
        if i%2==0: line=row(stack)
        var id:String=ids[i]
        var b:=button(line,id,"")
        b.alignment=HORIZONTAL_ALIGNMENT_LEFT
        b.add_theme_font_size_override("font_size",13)

func home_page(stack: VBoxContainer) -> void:
    var quick:=card(stack,"常用互动")
    var line:=row(quick)
    button(line,"pat","摸摸头")
    button(line,"sleep","打个盹")
    button(line,"step_seat","坐下")
    button(line,"pose","小动作")
    primary(dropdown(quick,"step","姿态动作",Nav.Pose.LABELS),"step_play","播放")
    var look:=card(stack,"外观与显示")
    dropdown(look,"face","表情",NAMES)
    dropdown(look,"tail","鲸尾",["上翘尾","下垂尾"])
    var scale_line:=title_row(look,"桌宠大小")
    button(scale_line,"smaller","−")
    button(scale_line,"scale","100%").tooltip_text="恢复默认大小"
    button(scale_line,"larger","＋")
    switches(look,["follow","pin"])
    var info:=PanelContainer.new()
    info.add_theme_stylebox_override("panel",surface(Color.WHITE,12,12))
    stack.add_child(info)
    var meters_row:=row(info)
    meters_row.add_theme_constant_override("separation",22)
    meter(meters_row,"energy","精力",Color("2fa89d"))
    meter(meters_row,"sleepiness","困意",Color("7181d8"))

func meter(parent: Control,id: String,caption: String,tint: Color) -> void:
    var stack:=VBoxContainer.new()
    stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    stack.add_theme_constant_override("separation",6)
    parent.add_child(stack)
    var top:=row(stack)
    var text:=label(caption,13,QUIET)
    text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    top.add_child(text)
    var value:=label("",13,INK)
    top.add_child(value)
    var bar:=ProgressBar.new()
    bar.show_percentage=false
    bar.custom_minimum_size.y=6
    bar.add_theme_stylebox_override("background",surface(MIST,0,3))
    bar.add_theme_stylebox_override("fill",surface(tint,0,3))
    stack.add_child(bar)
    meters[id]=[value,bar]

func activity_page(stack: VBoxContainer) -> void:
    var move:=card(stack,"活动方式")
    move.add_theme_constant_override("separation",5)
    dropdown(move,"activity","活动模式",Nav.LABELS)
    dropdown(move,"level","活跃程度",["安静","正常","活泼"])
    options.level.tooltip_text="同步控制自主动作和移动频率"
    var area:=dropdown(move,"range","活动范围",Nav.Roam.AREAS)
    var pick:=button(area,"select_area","框选")
    pick.size_flags_horizontal=Control.SIZE_SHRINK_END
    pick.custom_minimum_size.x=62
    help=label("",12,QUIET)
    help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    help.custom_minimum_size.y=35
    move.add_child(help)
    var flags:=card(stack,"行为开关")
    flags.add_theme_constant_override("separation",5)
    switches(flags,["autonomy","sit","walk","run","mouse","fullscreen","swim","bubbles"])
    buttons.autonomy.tooltip_text="控制自主小动作和自主移动，自动睡眠可单独设置"

func settings_page(stack: VBoxContainer) -> void:
    var rest:=card(stack,"休息与拖放")
    switches(rest,["auto_sleep"])
    buttons.auto_sleep.tooltip_text="关闭后仍可手动打盹和叫醒"
    var durations:=[]
    for seconds in Settings.TIMES:
        durations.append("%d 秒"%seconds if seconds<60 else "%d 分钟"%(seconds/60))
    dropdown(rest,"delay","入睡等待",durations)
    dropdown(rest,"mode","松手物理",["自由悬浮","重力"])
    dropdown(rest,"strength","物理强度",["轻柔","标准","强劲"])
    var positions:=card(stack,"桌面位置")
    var line:=row(positions)
    button(line,"remember","设为默认位置")
    button(line,"home","返回指定位置")
    button(line,"ground","返回任务栏")
    saved=label("",12,QUIET)
    positions.add_child(saved)
    var reset:=row(stack)
    button(reset,"reset_nav","重置活动设置")
    button(reset,"reset","恢复全部默认")

func test_page(stack: VBoxContainer) -> void:
    var test:=card(stack,"开发测试")
    var clips:=[]
    for action in Nav.Brain.PREVIEWS: clips.append(Nav.Brain.NAMES[action])
    primary(dropdown(test,"clip","自主动作",clips),"play_clip","播放")
    primary(dropdown(test,"test","活动测试",Nav.TEST),"test_play","执行")
    dropdown(test,"speed","模拟计时",["正常 ×1","加速 ×10","加速 ×60"])
    test.add_child(label("计时倍率只影响决策与属性，动作保持原速。",12,QUIET))
    var monitor:=card(stack,"实时状态")
    stats=label("",13,INK)
    monitor.add_child(stats)
    switches(monitor,["debug"])
    monitor.add_child(label("F9 切换计时倍率    ·    F10 显示或隐藏诊断",12,QUIET))

func _ready() -> void:
    title="DeepSeekPet · 桌宠设置"
    force_native=true
    transparent=true
    transparent_bg=true
    borderless=true
    var panel:=surface(Color("f5f8ff"),14,17)
    panel.set_border_width_all(1)
    panel.border_color=Color("c7d6f1")
    add_theme_stylebox_override("panel",panel)
    active_tab=box(BLUE,7)
    idle_tab=box(Color.TRANSPARENT,7)
    normal_switch=surface(Color("eff3fb"),8,8)
    on_switch=surface(Color("e6edff"),8,8)
    var mark_image:=Image.create(16,16,false,Image.FORMAT_RGBA8)
    mark_image.fill(Color.TRANSPARENT)
    empty_mark=ImageTexture.create_from_image(mark_image)
    mark_image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><path d="M3 8 L6.5 11.5 L13 4.5" fill="none" stroke="#4259b6" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>')
    check_mark=ImageTexture.create_from_image(mark_image)
    var stack:=VBoxContainer.new()
    stack.custom_minimum_size.x=352
    stack.add_theme_constant_override("separation",10)
    add_child(stack)
    var header:=row(stack)
    var mark:=Whale.new()
    mark.custom_minimum_size=Vector2(47,44)
    header.add_child(mark)
    var info:=VBoxContainer.new()
    info.add_theme_constant_override("separation",0)
    info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    header.add_child(info)
    info.add_child(label("冬装小肥鱼",18,INK))
    state_line=label("",12,QUIET)
    state_line.clip_text=true
    info.add_child(state_line)
    for id in ["pause","close"]:
        var b:=button(header,id,"暂停" if id=="pause" else "×")
        b.size_flags_horizontal=Control.SIZE_SHRINK_END
        b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
        b.custom_minimum_size.x=58 if id=="pause" else 34
    buttons.close.add_theme_font_size_override("font_size",20)
    buttons.close.tooltip_text="关闭菜单"
    var strip:=PanelContainer.new()
    strip.add_theme_stylebox_override("panel",surface(Color("e6edfc"),4))
    stack.add_child(strip)
    var tabs:=row(strip)
    scroll=ScrollContainer.new()
    scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus=true
    stack.add_child(scroll)
    var content:=MarginContainer.new()
    content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    scroll.add_child(content)
    for i in (4 if get_parent().dev else 3):
        button(tabs,"tab"+str(i),TABS[i])
        var page:=VBoxContainer.new()
        page.add_theme_constant_override("separation",9)
        content.add_child(page)
        pages.append(page)
    home_page(pages[0])
    activity_page(pages[1])
    settings_page(pages[2])
    if get_parent().dev: test_page(pages[3])
    var footer:=row(stack)
    button(footer,"halt","立即停止")
    button(footer,"recall","一键召回").tooltip_text="回到当前屏幕中央"
    var leave:=button(footer,"quit","退出桌宠")
    leave.add_theme_color_override("font_color",Color("ad4061"))
    leave.add_theme_stylebox_override("normal",box(Color("fcebf2")))
    set_process(false)
    visibility_changed.connect(func(): set_process(visible))
    switch_page(0)

func switch_page(index: int) -> void:
    if index<0 or index>=pages.size(): return
    current=index
    for i in pages.size():
        var b:Button=buttons["tab"+str(i)]
        pages[i].visible=i==current
        b.add_theme_stylebox_override("normal",active_tab if i==current else idle_tab)
        b.add_theme_stylebox_override("hover",active_tab if i==current else box(Color("dbe6ff"),7))
        for key in ["font_color","font_hover_color","font_focus_color"]:
            b.add_theme_color_override(key,Color.WHITE if i==current else INK)
    scroll.scroll_vertical=0
    refresh=0.

func show_at(pet: Node,point: Vector2i) -> void:
    switch_page(0)
    var area:=DisplayServer.screen_get_usable_rect(pet.window.current_screen)
    scroll.custom_minimum_size.y=clampf(area.size.y-188.,90.,414.)
    super(pet,point)

func toggle(id: String,enabled: bool,text_value: String) -> void:
    var b:Button=buttons[id]
    b.text=("✓   " if enabled else "○   ")+text_value
    b.add_theme_stylebox_override("normal",on_switch if enabled else normal_switch)
    for key in ["font_color","font_focus_color"]:
        b.add_theme_color_override(key,BLUE if enabled else QUIET)

func sync(pet: Node) -> void:
    var n=pet.nav
    var state:String="已暂停" if pet.idle_paused else pet.behavior_name()
    state_line.text=state+"  ·  "+n.LABELS[n.mode]
    if not pet.preferences.message.is_empty(): state_line.text=pet.preferences.message
    buttons.sleep.text="叫醒" if pet.sleeping_sit() or pet.action.kind==pet.Activity.Kind.SLEEP else "打个盹"
    buttons.pause.text="继续" if pet.idle_paused else "暂停"
    buttons.step_seat.text="起身" if pet.seated() else "坐下"
    for id in ["pat","sleep","pose","step_seat","step_play"]: buttons[id].disabled=not pet._can_touch()
    buttons.scale.text="%d%%"%roundi(100.*pet.window.size.x/pet.DEFAULT_SIZE)
    buttons.smaller.disabled=pet.window.size.x<=pet.MIN_SIZE
    var room:=DisplayServer.screen_get_usable_rect(pet.window.current_screen).size
    buttons.larger.disabled=pet.window.size.x>=mini(pet.MAX_SIZE,mini(room.x,room.y))
    options.face.select(pet.expression)
    options.tail.select(int(pet.b_tail.visible))
    options.step.select(pet.choice)
    options.activity.select(n.mode)
    options.level.select(pet.brain.level)
    options.range.select(n.roam.zone)
    options.delay.select(Settings.TIMES.find(int(pet.sleep_after)))
    options.mode.select(pet.body.mode)
    options.strength.select(pet.body.strength)
    var free:bool=n.mode==Nav.Mode.FREE
    options.range.disabled=not free
    buttons.select_area.disabled=not free
    buttons.mouse.disabled=not free
    buttons.swim.disabled=not free
    buttons.bubbles.disabled=not free or not n.flags.swim
    help.text=pet.activity_hint()
    buttons.home.disabled=not n.saved_home
    saved.text=n.note if n.note!="" else ("默认位置  "+str(n.home) if n.saved_home else "还没有设置默认位置")
    toggle("follow",pet.follow_pointer,SWITCHES.follow)
    toggle("pin",pet.window.always_on_top,SWITCHES.pin)
    toggle("autonomy",pet.brain.enabled,SWITCHES.autonomy)
    toggle("auto_sleep",pet.brain.auto_sleep,SWITCHES.auto_sleep)
    for i in Nav.FLAGS.size():
        var id:String=Nav.FLAGS[i]
        toggle(id,n.flags[id],Nav.CAPTIONS[i])
    if stats:
        options.clip.select(pet.dev_clip)
        options.test.select(n.test_index)
        options.speed.select(pet.speed)
        buttons.play_clip.disabled=not pet._can_touch()
        buttons.test_play.disabled=pet.idle_paused or (n.test_index>=10 and not free)
        toggle("debug",n.show_debug,SWITCHES.debug)
    _stats(pet.brain)

func _process(dt: float) -> void:
    refresh-=dt
    if refresh<=0. and current in [0,3]:
        _stats(get_parent().brain)
        refresh=.20

func _stats(b) -> void:
    for id in meters:
        var value:=roundi(b.get(id))
        meters[id][0].text=str(value)
        meters[id][1].value=value
    if not stats: return
    stats.text="精力 %d     心情 %d     好奇 %d\n无聊 %d     困倦 %d"%[
        roundi(b.energy),roundi(b.mood),roundi(b.curiosity),roundi(b.boredom),roundi(b.sleepiness)]
