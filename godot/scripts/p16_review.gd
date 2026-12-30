extends "res://scripts/p15_review.gd"

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p16-review")+1
    if DisplayServer.get_name()=="headless" or idx+1>=args.size() or not args[idx].is_valid_identifier():
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P16/"+args[idx])
    var restored := args[idx+1]=="restore"
    if not restored and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK):
        get_tree().quit(2)
        return
    popup=model.menu
    win=get_window()
    await get_tree().create_timer(.65).timeout
    check(win.transparent and win.transparent_bg and win.borderless and win.msaa_3d==Viewport.MSAA_4X,"Transparent MSAA")
    model.set_process(false)
    model.replay_usec=1000000
    model.body.impact.connect(func(n: Vector2,_v: float): collisions.append(n))
    print("P16 desktop area ",model.body.area," window ",win.position," mask ",model.silhouette," sole ",model.sole_y)
    if "--menu-only" in args:
        await menu_checks()
        print("P16_REVIEW_FAILED" if failed else "P16_REVIEW_OK")
        model.shutdown()
        return
    if "--wake-only" in args:
        n=model.nav
        model.brain.enabled=false
        model.brain.auto_sleep=false
        n.roam.zone=0
        n.roam.replay=Vector2(10.,10.)
        n.set_mode(model,Nav.Mode.FREE)
        n.ground(model)
        tick_for(.4)
        model.quick(11)
        until_swim(n.swim.Part.LOOP)
        tick_for(.22)
        await wake_probe()
        print("P16_REVIEW_FAILED" if failed else "P16_REVIEW_OK")
        model.shutdown()
        return
    if restored: await restored_p16()
    else: await controls_p16()
    if failed:
        print("P16_REVIEW_FAILED")
        get_tree().quit(1)
        return
    print("P16_RESTORE_OK" if restored else "P16_REVIEW_OK"," PNGs=",count)
    if restored:
        await open_menu()
        await press("quit")
    else:
        await key(KEY_ESCAPE)
    if not model.closing: get_tree().quit(1)


const Nav=preload("res://scripts/p16_activity.gd")
const State=Nav.Phase
var n
var phase_gap:=0.

func tick_for(seconds: float,hz:=60) -> void:
    for i in roundi(seconds*hz):
        model._process(1./hz)

func until(state: int,timeout:=46.) -> bool:
    for i in ceili(timeout*60.):
        if n.stage==state: return true
        model._process(1./60.)
    check(false,"Timeout "+str(state)+" actual "+str(n.stage)+" clip "+str(model.current_clip))
    return false

func floor_check(tag: String) -> void:
    await settle()
    var gap:float=absf(n.surface.point(model).y-model.body.area.end.y)
    phase_gap=maxf(phase_gap,gap)
    check(gap<=2. and absi(contact_distance())<=3,tag+" gap "+str(gap)+" alpha "+str(contact_distance()))

# Click the real OptionButton and use keyboard focus in its native popup.
# All events stay inside this Godot instance.
func tab(index: int) -> void:
    if popup.current!=index: await super_press("tab"+str(index))
    check(popup.current==index and popup.pages[index].visible,"Tab "+str(index))

func super_press(id: String) -> void:
    var b:Button=popup.buttons[id]
    if not b.is_visible_in_tree() or b.disabled:
        check(false,"Not clickable "+id)
        return
    if popup.scroll.is_ancestor_of(b):
        popup.scroll.ensure_control_visible(b)
        await settle()
    await click(popup,b.get_global_rect().get_center(),MOUSE_BUTTON_LEFT)

func pick(key_name: String,index: int,capture:="") -> void:
    var field:OptionButton=popup.options[key_name]
    check(field.is_visible_in_tree() and not field.disabled,"Option enabled "+key_name)
    popup.scroll.ensure_control_visible(field)
    await settle()
    await click(popup,field.get_global_rect().get_center(),MOUSE_BUTTON_LEFT)
    var list:=field.get_popup()
    if not list.visible:
        check(false,"Open dropdown "+key_name)
        return
    if not capture.is_empty():
        await shot(capture,list)
        var merged:=popup.get_texture().get_image()
        merged.blend_rect(list.get_texture().get_image(),Rect2i(Vector2i.ZERO,list.size),list.position-popup.position)
        check(merged.save_png(output.path_join(capture+"_menu.png"))==OK,"Combined menu")
    check(DisplayServer.screen_get_usable_rect(popup.current_screen).encloses(Rect2i(list.position,list.size)),"Dropdown bounds "+key_name)
    list.set_focused_item(index)
    for down in [true,false]:
        var ev:=InputEventKey.new()
        ev.window_id=list.get_window_id()
        ev.keycode=KEY_ENTER
        ev.pressed=down
        Input.parse_input_event(ev)
    await settle()
    print("Dropdown ",key_name," ",index," selected=",field.selected," parent visible=",popup.visible)
    check(not list.visible and field.selected==index and popup.visible,"Pick "+key_name+" "+str(index)+" got "+str(field.selected))
    if list.visible: list.hide()

# The inherited P15 replay still addresses the old controls by name.
func press(id: String) -> void:
    if id=="step_next":
        await pick("step",model.choice+1)
        return
    if id in ["mode1","strength2","larger","level2","face3","tail","later","reset"]:
        if id in ["larger","face3","tail"]: await tab(0)
        elif id=="level2": await tab(1)
        else: await tab(2)
        match id:
            "mode1": await pick("mode",1)
            "strength2": await pick("strength",2)
            "level2": await pick("level",2)
            "face3": await pick("face",3)
            "tail": await pick("tail",int(not model.b_tail.visible))
            "later": await pick("delay",4)
            _: await super_press(id)
        return
    await super_press(id)

func menu_checks() -> void:
    await key(KEY_R)
    tick_for(1.)
    n=model.nav
    await open_menu()
    if not model.dev:
        check(popup.pages.size()==3 and not popup.options.has("test") and not popup.buttons.has("debug"),"Standard menu")
    print("Menu size ",popup.size," viewport ",popup.scroll.size)
    await shot("interaction",popup)
    check(popup.options.face.item_count==8 and popup.options.step.item_count==10,"Grouped options")
    for i in [1,2,3,4,5,6,7,0]:
        await pick("face",i,"expressions" if i==1 else "")
        check(model.expression==i and popup.visible,"Expression "+str(i))
        if failed: return
    await pick("tail",1)
    await pick("tail",0)
    await press("follow")
    await press("follow")
    await tab(1)
    await pick("activity",2)
    await pick("range",0)
    await pick("level",0)
    check(n.mode==Nav.Mode.FREE and n.roam.zone==0 and model.brain.level==0,"Direct mode and range")
    await shot("exploration",popup)
    if popup.scroll.size.y>=414.:
        check(not popup.scroll.get_v_scroll_bar().visible,"All activity switches fit")
    await pick("activity",0)
    check(popup.options.range.disabled and popup.buttons.bubbles.disabled,"Fixed disables air settings")
    await tab(2)
    await pick("delay",7)
    check(model.sleep_after==1800.,"30 minute sleep")
    await pick("delay",0)
    check(model.sleep_after==30.,"30 second sleep")
    await shot("settings",popup)
    await press("auto_sleep")
    check(not model.brain.auto_sleep,"Manual sleep only")
    if model.dev:
        await tab(3)
        await pick("clip",4)
        await pick("test",5)
        await pick("speed",2)
        check(model.dev_clip==4 and n.test_index==5 and model.speed==2,"Test settings")
        await pick("speed",0)
        await shot("developer",popup)
    await tab(0)
    await press("close")
    model.brain.enabled=false
    for seated in [false,true]:
        if seated:
            await open_menu()
            await press("step_seat")
            tick_for(2.)
        await open_menu()
        await press("sleep")
        tick_for(4.)
        model.brain.sleepiness=80.
        model.brain.energy=40.
        tick_for(10.)
        check(absf(model.brain.sleepiness-71.9)<.001,"Rest without menu")
        await open_menu()
        check(popup.buttons.sleep.text=="叫醒","Manual nap wake label")
        check(popup.meters.sleepiness[0].text=="72","Live sleep meter")
        if seated: await shot("napping",popup)
        tick_for(10.)
        await get_tree().create_timer(.28).timeout
        check(absf(model.brain.sleepiness-63.8)<.001 and popup.meters.sleepiness[0].text=="64","Visible nap recovery")
        if seated: await shot("recovered",popup)
        if model.dev:
            await tab(3)
            check("困倦 64" in popup.stats.text,"Diagnostic matches meter")
        print("Sleep menu seated=",seated," tired 80 -> 71.9 -> ",model.brain.sleepiness," energy=",model.brain.energy)
        if seated and model.dev: await shot("nap",popup)
        await press("pause")
        tick_for(1.)
        check(absf(model.brain.sleepiness-63.8)<.001,"Pause in sleep")
        await press("pause")
        await tab(0)
        await press("sleep")
        tick_for(5.)
        check(not model.sleeping_sit() and model.motion.current()!=Act.SLEEP,"Menu wake")
    await key(KEY_R)
    tick_for(2.)
    print("Categorized menu, dropdowns, nap and pause checks completed")

func navigation() -> void:
    await key(KEY_R)
    model.brain.enabled=false
    model.brain.auto_sleep=false
    model.follow_pointer=false
    await settle()
    n=model.nav
    check(n.mode==0 and model.body.mode==0,"Default Fixed")
    await open_menu()
    await tab(1)
    await pick("activity",1)
    await pick("level",2)
    await press("walk")
    check(not n.flags.walk and model.brain.level==2,"Setting sync")
    await press("walk")
    await shot("activity",popup)
    await tab(0)
    await press("close")
    var start:=win.position
    tick_for(.22)
    check(win.position.y>start.y and win.position.y<model.body.high.y,"No teleport")
    tick_for(3.)
    await floor_check("Mode")
    for size in [224,1024,640]:
        model._resize(size)
        await settle()
        await floor_check("Resize "+str(size))
    var origin:=win.position
    n.request(model,"left")
    until(State.GO)
    tick_for(.75)
    check(win.position.x<origin.x,"Walk left")
    await shot("taskbar_walk",win)
    await floor_check("Walk")
    await key(KEY_P)
    var frozen:=win.position
    tick_for(.6)
    check(frozen==win.position,"Nav pause")
    await key(KEY_P)
    await open_menu()
    frozen=win.position
    tick_for(.7)
    check(frozen==win.position and not n.moving(),"Menu stops movement")
    await press("close")
    tick_for(2.5)
    check(frozen==win.position,"No expired route")
    n.request(model,"right")
    until(State.GO)
    tick_for(.61)
    model.audit=true
    middle(true)
    for i in 7: rotate_drag(9,20)
    middle(false)
    model.audit=false
    check(not n.active() and model.angular_velocity>0.,"Manual yaw")
    tick_for(1.)
    check(n.cooldown>0. and model.angular_velocity==0.,"Yaw cooldown")
    n.request(model,"run")
    until(State.GO)
    tick_for(.55)
    var writes:int=model.preferences.writes
    grab()
    drag_by(Vector2i(-12,-153))
    drag_by(Vector2i.ZERO,80000)
    let_go()
    tick_for(2.)
    check(not n.active() and win.position.y<model.body.high.y-130 and n.cooldown>0.,"P14 first, cooldown after settle")
    tick_for(11.)
    await floor_check("Return after throw")
    print("Taskbar interrupts, menu, yaw, manual drag and return OK, writes ",model.preferences.writes-writes)
    for test in [4,5]:
        model.quick(test)
        tick_for(.63 if test==4 else 3.34)
        if test==5:
            await shot("swing",win)
            await floor_check("Swing")
            model.play_stage(Clip.UP)
            tick_for(.55)
        grab()
        drag_by(Vector2i(14,-18))
        drag_by(Vector2i.ZERO,70000)
        let_go()
        tick_for(12.)
        check(model.current_clip==-1,"Interrupt sit or rise")
    model.quick(3)
    until(State.STOP)
    check(absf(model.pivot.rotation.y)<.001,"Front at edge")
    await floor_check("Edge")
    tick_for(3.)
    check(not n.active() and model.current_clip<0,"Stop at edge")
    print("Both sit transitions interrupted. Mode/step/seat/zoom gaps max ",phase_gap," px")
    model.brain.auto_sleep=true
    model.sleep_after=30.
    n.inactive=28.
    n.request(model,"rest")
    tick_for(10.6)
    check(model.current_clip==Clip.SLEEP,"Sleep despite autonomous seating")
    await shot("taskbar_sleep",win)
    model.audit=true
    await click(win,model._head_center(),MOUSE_BUTTON_LEFT)
    model.audit=false
    tick_for(.50)
    check(model.current_clip==Clip.SIT and model.action.joy>.8,"Tap wakes seated sleeper")
    model.play_stage(Clip.UP)
    tick_for(3.)
    await key(KEY_R)
    n=model.nav
    model.brain.enabled=false
    model.follow_pointer=false
    await open_menu()
    await tab(1)
    await press("fullscreen")
    await tab(3)
    await press("debug")
    await press("close")
    model.set_process(true)
    await get_tree().create_timer(1.45).timeout
    model.set_process(false)
    check(model.sensor.received and not model.sensor.error,"Windows fullscreen heartbeat")
    await shot("diagnostic",model.debug_view)
    model.toggle_debug()
    model._menu_command("fullscreen")
    model._process(.016)
    check(not n.full,"Fullscreen opt-out")
    print("Full screen sensor and debug overlay OK")

func controls_p16() -> void:
    await controls_p15()
    await menu_checks()
    await navigation()
    await extra_tests()
    await key(KEY_R)
    n=model.nav
    model.brain.enabled=false
    model.follow_pointer=false
    await open_menu()
    await press("mode1")
    await press("strength2")
    await press("larger")
    await press("level2")
    await press("later")
    await press("face3")
    await press("tail")
    await tab(1)
    await pick("activity",2)
    await pick("range",1)
    await press("mouse")
    await press("bubbles")
    await press("swim")
    n.roam.set_custom(Rect2(.16,.27,.60,.73))
    n.roam.zone=4
    await press("run")
    await press("close")
    await key(KEY_2)
    tick_for(6.)
    await settle()
    validate_floor()
    model._menu_command("remember")
    model._save()

func draw_box(a: Vector2,b: Vector2,accept: bool,name: String) -> void:
    await open_menu()
    await tab(1)
    await press("select_area")
    await settle()
    var selector=model.selector
    check(selector!=null and selector.visible and model.selecting,"Native selection")
    if selector==null: return
    print("Selector viewport ",selector.position," ",selector.size," desktop px ",selector.area)
    var margin:Vector2i=model.body.area.size-selector.size
    check(selector.position==model.body.area.position and margin.x>=0 and margin.y>=0 and margin.x<=2 and margin.y<=2,"Selection bounds")
    var click_event:=InputEventMouseButton.new()
    click_event.window_id=selector.get_window_id()
    click_event.pressed=true
    click_event.position=a
    click_event.button_index=MOUSE_BUTTON_LEFT
    selector.window_input.emit(click_event)
    var drag:=InputEventMouseMotion.new()
    drag.position=b
    selector.window_input.emit(drag)
    click_event.position=b
    click_event.pressed=false
    selector.window_input.emit(click_event)
    await shot(name,selector)
    check(selector.preview.cramped!=accept,"Small box warning")
    var frame:Image=selector.get_texture().get_image()
    var inside:=frame.get_pixelv(Vector2i((a+b)*.5)).a
    var outside:=frame.get_pixel(25,201).a
    print("Selection preview alpha inside ",inside," outside ",outside)
    check(inside>outside and inside<.8 and outside>.05 and outside<.5,"Translucent overlay and selection")
    var end:=InputEventKey.new()
    end.keycode=KEY_ENTER if accept else KEY_ESCAPE
    end.pressed=true
    selector.window_input.emit(end)
    await settle()
    check(not model.selecting and model.selector==null,"Overlay retired")

func extra_tests() -> void:
    model.brain.auto_sleep=false
    await open_menu()
    await tab(1)
    await pick("activity",2)
    check(n.mode==Nav.Mode.FREE and n.roam.zone==2 and n.flags.swim and n.flags.bubbles,"Initial Free")
    await pick("range",3)
    await pick("range",2)
    await press("mouse")
    check(not n.flags.mouse,"Mouse opt out")
    await press("mouse")
    await press("swim")
    check(not n.flags.swim and popup.buttons.bubbles.disabled,"Swim off")
    await press("swim")
    await press("bubbles")
    check(not n.flags.bubbles,"Bubbles off")
    await press("bubbles")
    await shot("free_page",popup)
    await press("close")
    n.roam.replay=Vector2(32.,32.)
    tick_for(7.)
    await floor_check("Free ground")
    await draw_box(Vector2(855.,543.),Vector2(895.,598.),false,"small")
    check(n.roam.zone==2,"Esc leaves settings")
    var size:=Vector2(model.body.area.size)
    await draw_box(size-Vector2(210.,1.),Vector2(208.,425.),true,"select")
    check(n.roam.zone==4 and n.roam.on_ground(n.surface),"Accepted reverse selection with floor")
    n.request(model,"new")
    until(State.GO)
    tick_for(.65)
    await shot("explore",win)
    until(State.STOP)
    tick_for(.7)
    check(n.roam.visits==1 and n.surface.point(model).x>=n.surface.low and n.surface.point(model).x<=n.surface.high,"Arrived in region")
    await key(KEY_R)
    n=model.nav
    model.brain.enabled=false
    model.brain.auto_sleep=false
    model.follow_pointer=false
    await settle()
    n.set_mode(model,Nav.Mode.FREE)
    n.roam.replay=Vector2(25.,25.)
    tick_for(7.)
    await floor_check("Before mouse")
    model._turn_view(0.)
    var from:Vector2=n.surface.point(model)
    n.roam.replay=from+Vector2(462.,-296.)
    n.request(model,"observe")
    tick_for(.66)
    check(n.stage==State.OBSERVE and absf(model.nav_eyes.x)>.2,"Eyes lead")
    await shot("observe",win)
    tick_for(5.6)
    check(not n.roam.tracking and n.roam.follow_age<6.,"Stop observing before turn")
    tick_for(1.75)
    check(absf(model.pivot.rotation.y)<.001,"Facing forward for greeting")
    var gap:float=n.roam.replay.x-n.surface.point(model).x
    check(n.roam.mouse_cool>=60. and absf(gap-376.)<1.5 and not n.active(),"Approach and cooldown")
    await shot("approach",win)
    print("Free region, reverse selection, Esc, approach dx=",gap," cooldown=",n.roam.mouse_cool)
    tick_for(4.)
    n.roam.replay=Vector2(20.,20.)
    n.roam.zone=0
    model.apply_zone()
    model.quick(11)
    until_swim(n.swim.Part.LOOP)
    tick_for(.22)
    check(model.current_clip<0 and not model.body.running and not model.body.grounded,"Air path without feet")
    await shot("swim",win)
    await wake_probe()
    await key(KEY_P)
    var paused:=win.position
    var cycle:float=n.swim.cycle
    tick_for(1.)
    check(paused==win.position and cycle==n.swim.cycle,"Swim pause holds pose and place")
    await key(KEY_P)
    await open_menu()
    var at:=win.position
    tick_for(.5)
    check(at==win.position and not n.active(),"Air menu interrupt")
    await press("close")
    tick_for(13.)
    await floor_check("Return after menu")
    check(not model.bubbles.visible,"Wake retired")
    for physical in 2:
        model._menu_command("mode"+str(physical))
        tick_for(3.)
        for id in [0,1,2,1,0,2]:
            n.set_mode(model,id)
            tick_for(.15)
            check(model.body.mode==physical and n.mode==id,"Independent modes")
        if physical==1: n.flags.bubbles=false
        model.quick(11)
        until_swim(n.swim.Part.LOOP)
        tick_for(.27)
        if physical==1: check(not model.bubbles.visible,"No wake while disabled")
        grab()
        drag_by(Vector2i(25,-21))
        drag_by(Vector2i.ZERO,84000)
        let_go()
        check(not n.active() and model.body.mode==physical,"Air drag priority")
        tick_for(19.)
        await floor_check("Air drag return")
        n.set_mode(model,Nav.Mode.TASKBAR)
        n.request(model,"new")
        until(State.GO)
        tick_for(.35)
        grab()
        drag_by(Vector2i(18,-184))
        drag_by(Vector2i.ZERO,86000)
        let_go()
        var frames:=0
        while model._busy() and frames<360:
            tick_for(1./60.)
            frames+=1
        tick_for(.033)
        check(n.cooldown>2.9 and n.cooldown<=8. and not n.active(),"Stable release protection")
        print("Physical ",physical," all 3 modes, air and gait grabbed, cooldown ",n.cooldown," settle frames ",frames)
        tick_for(12.)
        await floor_check("Physical release")
    n.set_mode(model,Nav.Mode.FREE)
    n.flags.bubbles=true
    model.quick(12)
    until_swim(n.swim.Part.HOVER)
    model.quick(13)
    until_swim(n.swim.Part.LAND)
    await floor_check("Active landing")
    var landed_at:=win.position
    until(State.IDLE,3.6) # Settle, then finish any yaw left by the early descent.
    check(absf(model.pivot.rotation.y)<.001 and win.position==landed_at,"Facing front at the landing point")
    await floor_check("After landing turn")
    check(not model._busy() and model.feedback.surprised==0. and not n.active(),"Swim landing has no thrown impact")
    print("Free stops/swaps/selection/swim/landing OK gap ",phase_gap)
    var saved:=win.position
    await open_menu()
    await tab(2)
    await press("remember")
    await press("recall")
    check(win.position==model.body.area.position+(model.body.area.size-win.size)/2,"Recall centre")
    await open_menu()
    await tab(2)
    await press("home")
    check(win.position==saved and n.home==saved,"Return to saved position")
    await open_menu()
    await tab(1)
    await press("recall")
    await open_menu()
    await tab(2)
    await press("ground")
    until_swim(n.swim.Part.DESCEND,1.)
    print("Return from centre, distance ",n.swim.origin.distance_to(n.swim.finish)," px descent ",n.swim.period," s")
    until_swim(n.swim.Part.LAND,n.swim.period+.1)
    until(State.IDLE,1.)
    await floor_check("Ground shortcut")
    n.request(model,"right")
    until(State.GO)
    tick_for(.5)
    await open_menu()
    await tab(1)
    await press("halt")
    var halted:=win.position
    tick_for(1.)
    check(win.position==halted and not n.active() and n.cooldown>=6.5,"Immediate halt")
    await open_menu()
    await tab(2)
    await press("reset_nav")
    n=model.nav
    check(n.mode==Nav.Mode.FIXED and n.roam.zone==2 and not n.saved_home and model.body.mode==1,"Activity only reset")
    await press("close")
    print("Ground shortcut, halt, saved location, recall and navigation reset OK")

func restored_p16() -> void:
    check(not model.nav.flags.swim and not model.nav.flags.bubbles,"Swim settings restored")
    check(not model.nav.flags.mouse and model.nav.roam.zone==4 and model.nav.roam.custom.is_equal_approx(Rect2(.16,.27,.60,.73)),"Free area restore")
    check(model.nav.mode==2 and not model.nav.flags.run and model.nav.saved_home,"P16 restore")
    await restored_p15()

# Retain the P15 assertions against the slower P16 clock.
func locomotion() -> void:
    await key(KEY_3)
    var start:=win.position
    stage_key(Clip.WALK)
    check(model.current_clip==Clip.WALK,"Walk key")
    advance(.70)
    await shot("walk",win)
    await key(KEY_P)
    var freeze:=win.position
    advance(.8)
    check(win.position==freeze,"Pause walk")
    await key(KEY_P)
    advance(2.15)
    check(model.nav.stage==State.FRONT and absi(win.position.x-start.x+131)<=1,"Projected forward travel")
    var after:=win.position
    advance(2.2)
    check(model.current_clip==-1 and absf(model.pivot.rotation.y)<.001 and win.position==after,"Front after manual walk")
    await shot("walk_end",win)
    await key(KEY_3)
    stage_key(Clip.RUN)
    advance(.61)
    check(win.position.x<after.x-55,"Run")
    grab()
    var stop:=win.position
    advance(.33)
    check(model.current_clip==-1 and win.position==stop,"Grab stops foot travel")
    drag_by(Vector2i(34,-6))
    drag_by(Vector2i.ZERO,70000)
    let_go()
    await at_rest()
    check(win.position==stop+Vector2i(34,-6),"Drag takes ownership")
    stage_key(Clip.TURN)
    advance(1.375)
    check(absf(model.pivot.rotation.y)<.35,"Turn midpoint")
    advance(1.46)
    check(absf(model.pivot.rotation.y-PI/2.)<.001 and model.current_clip==-1,"Turn ends opposite")
    print("Walk ",start," -> ",after,", run interruption and planted 180 degree turn OK")
    await key(KEY_R)

func until_swim(part: int,timeout:=20.) -> bool:
    for i in ceili(timeout*60.):
        if n.swimming() and n.swim.part==part: return true
        model._process(1./60.)
    check(false,"Swim state "+str(part)+" actual "+n.label())
    return false

func wake_probe() -> void:
    var fx=model.bubbles
    check(fx!=null and fx.visible and fx.mouse_passthrough and fx.unfocusable,"Wake layer")
    if fx==null: return
    await get_tree().create_timer(.38).timeout
    fx.sync_layer()
    await settle()
    var dot:=-1
    for trial in 210:
        for j in fx.CAP:
            var xy:Vector2i=Vector2i(fx.centres[j].round())
            if fx.lives[j]>.1 and fx.ages[j]>.18 and fx.ages[j]<fx.lives[j]*.48 and fx.radii[j]>8. and \
                xy.x>22 and xy.x<618 and not model.silhouette.grow(4).has_point(xy):
                dot=j
                break
        if dot>=0: break
        model._process(1./60.)
    check(dot>=0,"Visible external bubble")
    if dot<0: return
    await settle()
    var center:=Vector2i(fx.centres[dot].round())
    var at:Vector2i=fx.position+center
    var wake:Image=fx.get_texture().get_image()
    check(wake.get_pixelv(center).a>.15 and win.get_texture().get_image().get_pixelv(at-win.position).a<.01,"Bubble outside alpha")
    check(fx.position==win.position and fx.size==win.size,"Wake alignment")
    await shot("bubbles",fx)
    var combined:=win.get_texture().get_image()
    combined.blend_rect(wake,Rect2i(Vector2i.ZERO,wake.get_size()),Vector2i.ZERO)
    check(combined.save_png(output.path_join("swimming.png"))==OK,"Combined viewport")
    if not "--native-sync" in OS.get_cmdline_user_args(): return
    # A 42 px private colour swatch covers the sample. Read exactly its
    # centre pixel and HWND before and after showing the transparent wake.
    fx.hide()
    var tile:=Window.new()
    tile.hide()
    tile.force_native=true
    tile.borderless=true
    tile.unfocusable=true
    tile.always_on_top=true
    tile.size=Vector2i(42,42)
    tile.position=at-Vector2i(21,21)
    var bg:=ColorRect.new()
    bg.size=Vector2(42,42)
    bg.color=Color("211848")
    tile.add_child(bg)
    model.add_child(tile)
    tile.show()
    tile.position=at-Vector2i(21,21)
    for state in ["under","wake"]:
        if state=="wake":
            fx.size=Vector2i.ONE
            fx.position=win.position+win.size/2
            fx.show()
            fx.refresh_input()
            await get_tree().create_timer(.38).timeout
            fx.sync_layer()
            fx.canvas.queue_redraw()
        await settle()
        var handle:=DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE,tile.get_window_id())
        var file:=FileAccess.open(output.path_join(state+".ready"),FileAccess.WRITE)
        var layer:=DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE,fx.get_window_id()) if fx.visible else 0
        file.store_line("%d %d %d %d"%[at.x,at.y,handle,layer])
        file.close()
        var start:=Time.get_ticks_msec()
        var ack:=output.path_join(state+".ack")
        while not FileAccess.file_exists(ack) and Time.get_ticks_msec()-start<7000: await get_tree().process_frame
        check(FileAccess.file_exists(ack),state+" native result")
    tile.hide()
    tile.queue_free()
    print("External bubble at ",at," alpha=",wake.get_pixelv(center).a," native checks recorded")
