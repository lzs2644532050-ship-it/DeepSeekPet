extends "res://scripts/p10_review.gd"

# Explicit dev-only replay on an isolated profile. Use the same input helpers
# as P10 for native popup buttons, gestures, zoom and hit tests.
const Brain := preload("res://scripts/p13_brain.gd")
const Act := Brain.Act
const Rank := Brain.Priority

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p13-review")+1
    if DisplayServer.get_name()=="headless" or idx+1>=args.size() or not args[idx].is_valid_identifier():
        get_tree().quit(2)
        return
    output = ProjectSettings.globalize_path("res://../evidence/P13/"+args[idx])
    var restored := args[idx+1]=="restore"
    if not restored and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK):
        get_tree().quit(2)
        return
    popup = model.menu
    win = get_window()
    await get_tree().create_timer(.65).timeout
    check(win.transparent and win.transparent_bg and win.borderless and win.msaa_3d==Viewport.MSAA_4X,"Transparent MSAA")
    model.set_process(false)
    if restored:
        await restore_p13()
    else:
        await controls_p13()
    if failed:
        print("P13_REVIEW_FAILED")
        get_tree().quit(1)
        return
    print("P13_RESTORE_OK" if restored else "P13_REVIEW_OK"," PNGs=",count)
    if restored:
        await open_menu()
        await press("quit")
    else:
        await key(KEY_ESCAPE)
    if not model.closing: get_tree().quit(1)

func advance(seconds: float) -> void:
    for i in roundi(seconds*60.): model.advance_idle(1./60.)

func preview_key(n: int) -> void:
    var ev := InputEventKey.new()
    ev.keycode = (KEY_0 if n==9 else KEY_1+n) as Key
    ev.ctrl_pressed = true
    ev.pressed = true
    win.push_input(ev,true)
    ev.pressed = false
    win.push_input(ev,true)

func button_event(down: bool, where: Vector2) -> void:
    var ev := InputEventMouseButton.new()
    ev.button_index = MOUSE_BUTTON_LEFT
    ev.position = where
    ev.pressed = down
    win.push_input(ev,true)

func checks_p13() -> void:
    for n in 10:
        preview_key(n)
        check(model.motion.current()==Brain.PREVIEWS[n],"Ctrl preview "+str(n))
        advance(.57)
        check(model.owner_priority==Rank.INTERACTION and model._frame_limit()==60,"Active FPS")
    model.audit=true
    button_event(true,Vector2(320,320))
    check(model.gesture==MOUSE_BUTTON_LEFT and model.motion.current()==Act.IDLE,"Direct interruption")
    preview_key(4)
    check(model.motion.current()==Act.IDLE and not model.reserve_posture(&"land"),"No dispatch during drag")
    var move := InputEventMouseMotion.new()
    move.position=Vector2(339,323)
    move.relative=Vector2(19,3)
    win.push_input(move,true)
    advance(.75)
    button_event(false,move.position)
    model.audit=false
    check(model.gesture==MOUSE_BUTTON_NONE and not model.motion.moving(),"Drag settled")
    check(model._play(Act.SCARF,Rank.AUTO),"Autonomy")
    advance(.92)
    var wrist: Quaternion = model.rig.get_bone_pose_rotation(model.joints.Palm_R)
    check(model.reserve_posture(&"land"),"Required overrides autonomous")
    check(not model._play(Act.CURIOUS,Rank.AUTO),"Reserve")
    await key(KEY_U)
    check(model.motion.current()==Act.PAT and model.posture==&"" and not model.reserve_posture(&"land"),"Pat priority")
    check(wrist==model.rig.get_bone_pose_rotation(model.joints.Palm_R),"No immediate reset")
    advance(.3)
    await key(KEY_U)
    check(model.action.elapsed>=.29,"Pat cooldown")
    advance(2.)
    check(model.reserve_posture(&"walk"),"Walk interface")
    model.finish_posture()
    check(model.reserve_posture(&"sit"),"Sit interface")
    model.finish_posture()
    check(model.reserve_posture(&"rise"),"Rise interface")
    model.finish_posture()
    model.fast_until=0
    check(model._frame_limit()==30,"Idle FPS")
    for next in [Act.PAT,Act.SLEEP]:
        check(model._play(Act.YAWN,Rank.AUTO),"Start yawn")
        advance(1.4)
        check(model._play(next,Rank.INTERACTION),"Interrupt yawn")
        var closed: MeshInstance3D = model.pieces.UpperLid_L
        var index := closed.find_blend_shape_by_name("Shut")
        for n in (50 if next==Act.PAT else 90):
            advance(1./60.)
            check(closed.get_blend_shape_value(index)>.999,"No flash from yawn to "+str(next))
        var sign_time: float = model.signs.time
        model._fade_out()
        advance(1./60.)
        check(model.signs.visible and absf(model.signs.time-sign_time-1./60.)<.001,"Feedback continuity")
        advance(1.6)
    await key(KEY_P)
    model.fast_until=0
    var clock: float = model.brain.clock
    advance(2.)
    check(model._frame_limit()==12 and model.brain.clock==clock,"Paused clock and FPS")
    await key(KEY_P)
    await key(KEY_R)
    for id in [Act.TILT,Act.WAVE,Act.TURN]:
        await key(KEY_A)
        check(model.motion.current()==id,"P12 A cycle")
        advance(2.8)
    await key(KEY_F4)
    preview_key(6)
    advance(1.6)
    var mouth: MeshInstance3D = model.pieces.Smile
    check(model.expression==3 and mouth.get_blend_shape_value(mouth.find_blend_shape_by_name("Shy"))==1.,
        "User mouth priority")
    await key(KEY_F6)
    advance(.6)
    var lid: MeshInstance3D = model.pieces.UpperLid_L
    check(lid.get_blend_shape_value(lid.find_blend_shape_by_name("Shut"))==1.,"Closed laugh")
    await key(KEY_R)
    advance(1.)
    print("P13 10 previews; drag > interaction > required > auto > idle; cooldown, user expressions, A, 60/30/12 FPS")

func sleep_p13() -> void:
    model.sleep_after=30.
    model.brain.enabled=false
    model.brain.auto_sleep=false
    await key(KEY_F9)
    advance(3.2)
    check(model.quiet>30. and model.motion.current()==Act.IDLE,"10x and both off")
    model.brain.auto_sleep=true
    model.quiet=0.
    advance(2.98)
    check(model.motion.current()==Act.IDLE,"Before timeout")
    advance(.04)
    check(model.motion.current()==Act.SLEEP,"After timeout")
    advance(2.1)
    model.fast_until=0
    check(model._frame_limit()==20 and model.action.rest==1.,"Sleeping FPS and eyes")
    await shot("sleep",win)
    model.brain.enabled=true
    await key(KEY_F9)
    await key(KEY_F9)
    await key(KEY_S)
    check(model.speed==0 and model.action.rest==1.,"Wake without snap")
    advance(1.3)
    check(model.motion.current()==Act.STRETCH,"Wake stretch")
    advance(4.)
    await key(KEY_S)
    advance(2.2)
    model.audit=true
    await click(win,Vector2(320,190),MOUSE_BUTTON_LEFT)
    model.audit=false
    advance(.67)
    check(model.motion.current()==Act.PAT and model.action.joy==1. and model.action.rest==0.,"Pat wake")
    await shot("pet",win)
    advance(2.3)
    for dx in [45.,-50.]:
        var stroke:=InputEventMouseMotion.new()
        stroke.position=Vector2(320+dx,181)
        stroke.relative=Vector2(dx,0.)
        win.push_input(stroke,true)
        check((model.motion.current()==Act.PAT)==(dx<0.),"Stroke gesture")
    await key(KEY_R)
    advance(.85)
    print("P13 10x/60x clock, auto off, sleep deadline, sleep 20 FPS, wake stretch, tap wake, stroke")

func live_popup() -> void:
    model.brain.wait_left=.3
    model.blink_time=-.05
    var start: float = model.breath_time
    var closure := 0.
    model.set_process(true)
    for i in 55:
        await RenderingServer.frame_post_draw
        closure=maxf(closure,model.blink)
    check(popup.visible and model.breath_time!=start and closure>.82,"Live blink in menu")
    check(model.owner_priority==Rank.AUTO and popup.state_line.text.begins_with(model.behavior_name()),"Menu live status")
    await shot("menu_motion",win)
    await press("pause")
    var frozen: float=model.breath_time
    var phase: float=model.action.elapsed
    await press("close")
    await open_menu()
    check(model.idle_paused and frozen==model.breath_time and phase==model.action.elapsed,"Persistent pause")
    await press("pause")
    await settle()
    check(not model.idle_paused and frozen!=model.breath_time,"Resume while menu open")
    model.set_process(false)
    advance(5.)
    check(popup.state_line.text.begins_with("待机"),"Menu action end")
    print("P13 menu live blink=",closure," pause / reopen / resume / state sync")

func controls_p13() -> void:
    check(model.expression==6 and model.b_tail.visible and not model.follow_pointer,"Import old schema")
    check(model.brain.enabled and model.brain.auto_sleep and model.sleep_after==180. and
        model.brain.level==1,"P13 defaults for old file")
    await key(KEY_R)
    await shot("idle",win)
    await query_window("idle")
    await gestures()
    for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
        model.track_pointer(win.position+Vector2i(320,281)+d*530,1.)
        check(model.tracking.dot(Vector2(d))>.92,"Pointer "+str(d))
    await checks_p13()
    await sleep_p13()
    await click(win,Vector2(20,21),MOUSE_BUTTON_RIGHT)
    check(not popup.visible,"Corner")
    await open_menu()
    await shot("menu",popup)
    await query_window("menu")
    await live_popup()
    await press("next_clip")
    await press("play_clip")
    check(model.motion.current()==Act.CURIOUS and popup.state_line.text.begins_with("好奇歪头"),"Dev preview")
    await press("prev_clip")
    for i in 3:
        await press("speed")
        check(model.speed==(i+1)%3,"Dev speed")
    advance(3.)
    check(not popup.stats.text.is_empty(),"Live needs")
    print("P13 closed lids, sign continuity, dev preview and speed passed=",not failed)
    for i in 8:
        await press("face"+str(i))
        check(model.expression==i,"Expression "+str(i))
    await press("pose")
    check(model.motion.current() in [1,2,3],"Manual pose")
    await open_menu()
    await press("sleep")
    advance(2.)
    await open_menu()
    check(popup.buttons.sleep.text=="叫醒","Wake label")
    await press("pat")
    advance(.7)
    check(model.motion.current()==Act.PAT,"Menu wake")
    await open_menu()
    await press("reset")
    advance(1.)
    await key(KEY_I)
    await key(KEY_SPACE)
    await key(KEY_F4)
    await key(KEY_2)
    await open_menu()
    await press("smaller")
    check(win.size.x==576,"Smaller")
    await press("scale")
    await press("larger")
    await press("level0")
    check(model.brain.level==0,"Quiet")
    await press("level1")
    await press("level2")
    await press("autonomy")
    await press("auto_sleep")
    await press("earlier")
    check(model.sleep_after==120.,"Shorter")
    await press("delay")
    await press("later")
    check(model.sleep_after==300. and model.brain.level==2 and not model.brain.enabled and not model.brain.auto_sleep,"Behavior settings")
    await press("pin")
    if popup.visible: await press("close")
    win.position=DisplayServer.screen_get_usable_rect(win.current_screen).position+Vector2i(65,82)
    await key(KEY_F9)
    model._save()
    check(model.preferences.message.is_empty() and win.size.x==704,"Save")
    print("P13 migrated old schema, eight expressions, four settings, saved 704px, B, shy, 45 degrees")

func restore_p13() -> void:
    check(not model.brain.enabled and not model.brain.auto_sleep and model.brain.level==2 and model.sleep_after==300.,"Restored P13 settings")
    check(model.speed==0 and not model.idle_paused and model.motion.current()==Act.IDLE,"Transient state not saved")
    await check_restored()
    check(model.brain.enabled and model.brain.auto_sleep and model.brain.level==1 and model.sleep_after==180.,"Reset behavior defaults")
    print("P13 restored old and new fields, reset OK")
