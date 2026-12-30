extends Window

# This native overlay exists only for a user-requested selection. No input
# hooks or desktop capture. The saved rectangle is relative to the work area.
signal finished(value: Rect2)
const Surface=preload("res://scripts/p16_surface.gd")
var panel:=Control.new()
var start:=Vector2.ZERO
var selection:=Rect2()
var drawing:=false
var done:=false
var preview:=Surface.new()
var yes:=Rect2()
var no:=Rect2()
var area:=Rect2i()

func open(pet: Node) -> void:
    title="DeepSeekPet · 选择自由活动区域"
    area=pet.body.area
    force_native=true
    borderless=true
    unresizable=true
    always_on_top=true
    transparent=true
    transparent_bg=true
    size=area.size
    position=area.position
    var custom:Rect2=pet.nav.roam.custom
    selection=Rect2(custom.position*Vector2(area.size),custom.size*Vector2(area.size))
    panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(panel)
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    yes=Rect2(size.x/2.-107.,82.,102.,36.)
    no=Rect2(size.x/2.+5.,82.,102.,36.)
    panel.draw.connect(paint)
    window_input.connect(handle)
    close_requested.connect(close.bind(false))
    show()
    size=area.size
    position=area.position
    panel.queue_redraw()

func close(accept: bool) -> void:
    if done: return
    if accept and not selection.has_area(): return
    done=true
    hide()
    var value:=Rect2(selection.position/Vector2(area.size),selection.size/Vector2(area.size))
    finished.emit(value if accept else Rect2())
    queue_free()

func pick(to: Vector2) -> void:
    selection=Rect2(start,to.clamp(Vector2.ZERO,Vector2(area.size))-start).abs()
    # A drawn edge near the floor should snap to the last usable pixel.
    if selection.end.y>area.size.y-14: selection.end.y=area.size.y
    panel.queue_redraw()

func handle(event: InputEvent) -> void:
    if done: return
    if event is InputEventKey and event.pressed:
        if event.keycode==KEY_ESCAPE: close(false)
        if event.keycode in [KEY_ENTER,KEY_KP_ENTER] and not drawing: close(true)
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        if event.pressed:
            if no.has_point(event.position):
                close(false)
                return
            if yes.has_point(event.position):
                close(true)
                return
            start=event.position.clamp(Vector2.ZERO,Vector2(area.size))
            drawing=true
            pick(start)
        elif drawing:
            drawing=false
            pick(event.position)
    elif drawing and event is InputEventMouseMotion: pick(event.position)

func caption(text: String,at: Vector2,w: float,ink:=Color.WHITE,font_size:=16) -> void:
    panel.draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_CENTER,w,font_size,ink)

func paint() -> void:
    panel.draw_rect(Rect2(Vector2.ZERO,Vector2(area.size)),Color("0c1b474c"))
    var text:="按住左键拖出矩形，靠近底边会自动贴齐"
    if selection.has_area():
        var box:=Rect2i(Vector2i(selection.position)+area.position,Vector2i(selection.size).max(Vector2i.ONE))
        preview.refresh(get_parent(),box)
        var rect:=preview.region
        rect.position-=Vector2(area.position)
        panel.draw_rect(rect,Color("81bfff44"))
        panel.draw_rect(rect,Color("aaddff"),false,3.)
        if preview.cramped: panel.draw_rect(selection,Color("ffdda4"),false,2.)
        text="%d × %d px"%[rect.size.x,rect.size.y]
        if preview.cramped: text+="　选区过小，蓝框已扩至可用范围"
        if preview.region.end.y<area.end.y-.5: text+="　未含地面，仅可游泳"
    var x:=size.x*.5
    var back:=StyleBoxFlat.new()
    back.bg_color=Color("172851f5")
    back.set_corner_radius_all(14)
    panel.draw_style_box(back,Rect2(x-314.,10.,628.,122.))
    caption("拖动框选活动区域    ·    Enter 确认    ·    Esc 取消",Vector2(x-306.,39.),612.,Color.WHITE,18)
    caption(text,Vector2(x-306.,66.),612.,Color("b8d8ff"))
    back.bg_color=Color("4968c3")
    panel.draw_style_box(back,yes)
    back.bg_color=Color("344574")
    panel.draw_style_box(back,no)
    caption("确认",yes.position+Vector2(0.,24.),yes.size.x)
    caption("取消",no.position+Vector2(0.,24.),no.size.x)
