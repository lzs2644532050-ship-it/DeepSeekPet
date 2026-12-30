extends "res://scripts/p3_review.gd"

# Runs only on an explicit review command and its isolated settings file.
# Event replay is local to the two Godot viewports. No OS input is injected.
var popup: PopupPanel
var win: Window

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p10-review")+1
    var stage := "P11" if "--p11-regression" in args else "P10"
    output=ProjectSettings.globalize_path("res://../evidence/"+stage+"/"+args[idx])
    var restored: bool=args[idx+1]=="restore"
    if DisplayServer.get_name()=="headless" or (not restored and DirAccess.dir_exists_absolute(output)):
        get_tree().quit(2)
        return
    if not restored and DirAccess.make_dir_recursive_absolute(output)!=OK:
        get_tree().quit(2)
        return
    popup=model.menu
    win=get_window()
    await get_tree().create_timer(.6).timeout
    check(win.transparent and win.transparent_bg and win.borderless,"Window")
    model.set_process(false)
    if restored:
        await check_restored()
    else:
        await controls()
    if failed:
        print("P10_REVIEW_FAILED")
        get_tree().quit(1)
        return
    print("P10_RESTORE_OK" if restored else "P10_REVIEW_OK"," PNGs=",count)
    if restored:
        await open_menu()
        print("Exit by menu")
        await press("quit")
    else:
        print("Exit by Esc")
        await key(KEY_ESCAPE)
    if not model.closing:
        push_error("Exit not triggered")
        get_tree().quit(1)

func shot(id: String, view: Window) -> void:
    await settle()
    var image:=view.get_texture().get_image()
    check(image!=null and image.get_used_rect().has_area(),id+" visible")
    check(image.save_png(output.path_join(id+".png"))==OK,id)
    count+=1

func click(view: Window, pos: Vector2, which: MouseButton) -> void:
    var move := InputEventMouseMotion.new()
    move.position=pos
    move.window_id=view.get_window_id()
    view.push_input(move,true)
    for down in [true,false]:
        var ev := InputEventMouseButton.new()
        ev.button_index=which
        ev.pressed=down
        ev.position=pos
        ev.window_id=view.get_window_id()
        view.push_input(ev,true)
    await settle()

func open_menu() -> void:
    await click(win,Vector2(win.size)*.5,MOUSE_BUTTON_RIGHT)
    check(popup.visible and not popup.is_embedded(),"Native popup opens")
    check(DisplayServer.screen_get_usable_rect(popup.current_screen).encloses(Rect2i(popup.position,popup.size)),"Menu position")

func press(id: String) -> void:
    var b: Button=popup.buttons[id]
    check(b.is_visible_in_tree() and not b.disabled,"Enabled "+id)
    await click(popup,b.get_global_rect().get_center(),MOUSE_BUTTON_LEFT)

func query_window(id: String) -> void:
    if "--native-sync" not in OS.get_cmdline_user_args(): return
    var target := popup if id=="menu" else win
    var file:=FileAccess.open(output.path_join(id+".ready"),FileAccess.WRITE)
    file.store_line("%d %d %d %d"%[target.position.x,target.position.y,target.size.x,target.size.y])
    file.close()
    var path := output.path_join(id+".ack")
    var before := Time.get_ticks_msec()
    while not FileAccess.file_exists(path) and Time.get_ticks_msec()-before<6000:
        await get_tree().create_timer(.03).timeout
    check(FileAccess.file_exists(path),"Native sync "+id)

func gestures() -> void:
    var origin := win.position
    model.audit=true
    for which in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
        var button:=InputEventMouseButton.new()
        button.position=Vector2(320,191)
        button.button_index=which
        button.pressed=true
        win.push_input(button,true)
        var motion:=InputEventMouseMotion.new()
        motion.position=Vector2(344,203)
        motion.relative=Vector2(24,12)
        win.push_input(motion,true)
        button.pressed=false
        win.push_input(button,true)
        await settle()
        if which==MOUSE_BUTTON_LEFT:
            check(win.position==origin+Vector2i(24,12) and model.action.kind==0,"Drag without pet")
        else:
            check(absf(model.pivot.rotation.y-.216)<.001,"Rotate")
    model.audit=false
    await key(KEY_R)
    await click(win,Vector2(320,320),MOUSE_BUTTON_WHEEL_UP)
    check(win.size.x==704,"Wheel zoom")
    model.track_pointer(win.position+Vector2i(785,310),1.)
    check(model.tracking.x>.94,"Scaled tracking")
    await click(win,Vector2(352,352),MOUSE_BUTTON_WHEEL_DOWN)
    await key(KEY_R)
    print("P10 drag / middle / wheel / scaled gaze passed=",not failed)

func menu_motion() -> void:
    # Run the real process loop with the popup open. Shorten the waits for
    # one blink and one autonomous action without moving the system pointer.
    var start: float=model.breath_time
    model.blink_time=-.12
    model.next_action=.48
    var cursor:=DisplayServer.mouse_get_position()-win.position
    model.track_pointer(win.position+Vector2i(-400 if cursor.x>=320 else 1040,281),1.)
    var initial: Vector2=model.tracking
    var closure:=0.
    var elapsed:=0.
    model.set_process(true)
    while elapsed<1.15:
        await RenderingServer.frame_post_draw
        elapsed+=minf(get_process_delta_time(),.066)
        closure=maxf(closure,model.blink)
    check(popup.visible and model.breath_time>start+.6 and closure>.8,"Live breathing and blink in menu")
    check(model.tracking.distance_to(initial)>.1,"Live gaze in menu")
    check(model.action.kind in [1,2,3] and model.action.pose.length()>.1,"Automatic action in menu")
    check(popup.state_line.text.begins_with(model.Activity.NAMES[model.action.kind]),"Live menu status")
    print("Popup open: breath delta=",model.breath_time-start," peak blink=",closure," gaze delta=",model.tracking.distance_to(initial)," action=",model.action.kind)
    await shot("menu_motion",win)
    await press("pause")
    var frozen: float=model.breath_time
    var pose: Vector4=model.action.pose
    await press("close")
    await open_menu()
    check(model.idle_paused and frozen==model.breath_time and pose==model.action.pose,"Manual pause survives reopening")
    await press("pause")
    await settle()
    check(not model.idle_paused and model.breath_time>frozen and popup.visible,"Resume with menu open")
    model.set_process(false)
    for i in 72: model.advance_idle(1./24.)
    check(model.action.kind==0 and popup.state_line.text.begins_with("待机"),"Menu follows action ending")
    print("Popup manual pause, close, reopen, resume and idle status passed=",not failed)
    model.set_eyes(0)
    model.track_pointer(win.position+Vector2i(320,281),1.)

func controls() -> void:
    check(win.size==Vector2i(640,640) and model.follow_pointer and win.always_on_top,"Defaults")
    await key(KEY_R)
    model.track_pointer(win.position+Vector2i(320,281),1.)
    await shot("idle",win)
    await query_window("idle")
    await gestures()
    for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
        var p: Vector2i = win.position+Vector2i(320,281)+direction*435
        model.track_pointer(p,.016)
        check(model.tracking.length()<1.0,"Smoothing")
        for n in 45: model.track_pointer(p,1./60.)
        var index:= [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN].find(direction)
        var aim: String=["Left","Right","Up","Down"][index]
        var iris: MeshInstance3D=model.pieces.Iris_L
        var weight:=iris.get_blend_shape_value(iris.find_blend_shape_by_name("Look"+aim))
        print("Look ",aim," ",weight)
        check(weight>.92,"Gaze "+aim)
        await shot("look_"+aim,win)
    await click(win,Vector2(21,22),MOUSE_BUTTON_RIGHT)
    check(not popup.visible,"Ignore transparent corner")
    await open_menu()
    print("Menu ",popup.position," ",popup.size," embedded=",popup.is_embedded())
    await shot("menu",popup)
    await query_window("menu")
    await menu_motion()
    for i in 8:
        await press("face"+str(i))
        check(model.expression==i,"Expression "+str(i))
        if i in [3,5]: await shot("face"+str(i),win)
    await press("face0")
    await press("follow")
    check(not model.follow_pointer and model.tracking==Vector2.ZERO,"Toggle tracking")
    await press("tail")
    check(model.b_tail.visible,"Tail")
    await press("smaller")
    check(win.size.x==576,"Smaller")
    await press("larger")
    check(win.size.x==640,"Larger")
    await press("pause")
    check(model.idle_paused and popup.buttons.pat.disabled,"Pause")
    await press("pause")
    await press("sleep")
    for i in 48: model.advance_idle(1./24.)
    check(not popup.visible and model.action.rest==1.,"Sleep")
    await shot("sleep",win)
    model.audit=true
    await click(win,Vector2(320,190),MOUSE_BUTTON_LEFT)
    model.audit=false
    for i in 16: model.advance_idle(1./24.)
    check(model.action.joy==1. and model.action.rest==0.,"Wake by pat")
    await shot("pet",win)
    await open_menu()
    await press("reset")
    check(model.follow_pointer and not model.b_tail.visible and win.always_on_top and not model.idle_paused,"Reset")
    await key(KEY_Y)
    model.track_pointer(win.position+Vector2i(900,300),.1)
    check(model.look_index==1 and model.gaze==Vector2.LEFT and model.tracking==Vector2.ZERO,"Manual gaze")
    await key(KEY_R)
    await key(KEY_I)
    await key(KEY_SPACE)
    await key(KEY_F4)
    await key(KEY_2)
    await open_menu()
    await press("larger")
    await press("pin")
    if popup.visible: await press("close")
    check(not win.always_on_top and not model.follow_pointer,"Preferences")
    var area:=DisplayServer.screen_get_usable_rect(win.current_screen)
    win.position=area.position+Vector2i(65,82)
    model._save()
    check(model.preferences.message.is_empty(),"Saved")
    print("Settings saved ",win.position," ",win.size," ",model.expression," ",model.pivot.rotation)
    var screens: Array[Rect2i]=[Rect2i(0,0,1920,1000),Rect2i(-1280,0,1280,720)]
    var safe: Rect2i=model.Prefs.fit(Vector2i(-3500,-500),1240,screens)
    check(screens[1].encloses(safe) and safe.size==Vector2i(720,720),"Missing monitor and size clamp")

func check_restored() -> void:
    var area:=DisplayServer.screen_get_usable_rect(win.current_screen)
    print("Settings restored ",win.position," ",win.size," ",model.expression," ",model.pivot.rotation)
    check(win.size.x==704 and win.position==area.position+Vector2i(65,82),"Restored coordinates")
    check(not win.always_on_top and not model.follow_pointer and model.b_tail.visible,"Restored flags")
    check(model.expression==3 and absf(model.pivot.rotation.y+PI/4.)<.001,"Restored mood and rotation")
    await shot("restored",win)
    await query_window("restored")
    await open_menu()
    await shot("menu_restored",popup)
    await press("reset")
    await settle()
    check(win.size.x==640 and model.follow_pointer and win.always_on_top,"Restore defaults")
