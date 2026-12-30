extends "res://scripts/p14_review.gd"

const Pose := preload("res://scripts/p15_pose.gd")
const Clip := Pose.Clip

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p15-review")+1
    if DisplayServer.get_name()=="headless" or idx+1>=args.size() or not args[idx].is_valid_identifier():
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P15/"+args[idx])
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
    print("P15 desktop area ",model.body.area," window ",win.position," mask ",model.silhouette," sole ",model.sole_y)
    if restored: await restored_p15()
    else: await controls_p15()
    if failed:
        print("P15_REVIEW_FAILED")
        get_tree().quit(1)
        return
    print("P15_RESTORE_OK" if restored else "P15_REVIEW_OK"," PNGs=",count)
    if restored:
        await open_menu()
        await press("quit")
    else:
        await key(KEY_ESCAPE)
    if not model.closing: get_tree().quit(1)

func middle(down: bool) -> void:
    var ev:=InputEventMouseButton.new()
    ev.button_index=MOUSE_BUTTON_MIDDLE
    ev.position=Vector2(win.size)*.5
    ev.pressed=down
    win.push_input(ev,true)

func rotate_drag(dx:int,dy:int) -> void:
    model.replay_usec+=16000
    var move:=InputEventMouseMotion.new()
    move.position=Vector2(win.size)*.5
    move.relative=Vector2(dx,dy)
    move.button_mask=MOUSE_BUTTON_MASK_MIDDLE
    win.push_input(move,true)

func stage_key(index: int) -> void:
    var ev:=InputEventKey.new()
    ev.keycode=(KEY_0 if index==9 else KEY_1+index) as Key
    ev.shift_pressed=true
    ev.pressed=true
    win.push_input(ev,true)
    ev.pressed=false
    win.push_input(ev,true)

func spin_test() -> void:
    model.audit=true
    middle(true)
    for i in 6: rotate_drag(0,26)
    middle(false)
    check(model.pivot.rotation==Vector3.ZERO and model.angular_velocity==0.,"Vertical ignored")
    var writes:int=model.preferences.writes
    middle(true)
    for i in 8: rotate_drag(12,-13)
    middle(false)
    model.audit=false
    var yaw:float=model.pivot.rotation.y
    check(absf(yaw-.864)<.001 and model.angular_velocity>0.,"Yaw launch")
    var rate:float=model.angular_velocity
    for i in 24:
        model._process(1./60.)
        check(model.pivot.rotation.x==0. and model.pivot.rotation.z==0. and
              model.angular_velocity<rate and model.preferences.writes==writes,"Damping, no pitch or writes")
        rate=model.angular_velocity
    await key(KEY_P)
    var frozen:Vector3=model.pivot.rotation
    advance(.5)
    check(model.pivot.rotation==frozen,"Pause spin")
    await key(KEY_P)
    advance(.8)
    await settle()
    check(model.angular_velocity==0. and model.pivot.rotation.y>yaw,"Coast")
    for i in 32: model._process(1./60.)
    check(model.preferences.writes==writes+1,"One save after spin")
    print("Yaw only. Vertical ignored. Direct ",yaw," final ",model.pivot.rotation.y," rad, writes=0+1")
    model.audit=true
    middle(true)
    for i in 5: rotate_drag(-10,50)
    middle(false)
    check(model.angular_velocity<0.,"Reverse")
    middle(true)
    check(model.angular_velocity==0.,"Regrab rotation")
    for i in 4: rotate_drag(14,-12)
    win.focus_exited.emit()
    model.audit=false
    check(model.angular_velocity==0. and model.gesture==MOUSE_BUTTON_NONE,"Focus cancel")
    await key(KEY_R)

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
    check(model.current_clip==-1 and absi(win.position.x-start.x+131)<=1,"Projected forward travel")
    var after:=win.position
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
    advance(1.14)
    check(absf(model.pivot.rotation.y)<.35,"Turn midpoint")
    advance(1.3)
    check(absf(model.pivot.rotation.y-PI/2.)<.001 and model.current_clip==-1,"Turn ends opposite")
    print("Walk ",start," -> ",after,", run interruption and planted 180 degree turn OK")
    await key(KEY_R)

func seated_actions() -> void:
    await open_menu()
    await press("step_next")
    await press("step_next")
    await press("step_next")
    await shot("menu",popup)
    await query_window("menu")
    await press("step_play")
    check(model.current_clip==Clip.DOWN and not popup.visible,"Menu SitDown")
    advance(1.90)
    check(model.current_clip==Clip.SIT and model.steps.seat==1.,"Sitting")
    await shot("seat",win)
    await query_window("seat")
    await key(KEY_F4)
    advance(.1)
    check(model.expression==3 and model.pieces.Hem.get_blend_shape_value(0)>.99,"Face preserves cloth")
    await key(KEY_F1)
    await key(KEY_S)
    advance(.94)
    check(model.current_clip==Clip.DOZE and model.steps.closed>.85,"Doze")
    advance(2.35)
    check(model.current_clip==Clip.SLEEP and model._frame_limit()==20 and model.signs.visible,"SleepSit")
    await shot("asleep",win)
    await open_menu()
    check(popup.buttons.sleep.text=="叫醒","Sleep menu")
    await press("sleep")
    check(model.current_clip==Clip.WAKE,"WakeUp")
    advance(2.91)
    check(model.current_clip==Clip.STRETCH and model.steps.closed>.9,"Stretch")
    await shot("stretch",win)
    advance(2.)
    check(model.current_clip==Clip.SIT and model.steps.closed==0.,"Return to sitting")
    model.quiet=model.sleep_after-.01
    advance(3.20)
    check(model.current_clip==Clip.SLEEP,"Automatic seated sleep")
    model.audit=true
    await click(win,model._head_center(),MOUSE_BUTTON_LEFT)
    model.audit=false
    advance(.62)
    check(model.current_clip==Clip.SIT and model.motion.current()==Act.PAT and model.action.joy>.9,"Head tap while sleeping")
    advance(2.)
    await open_menu()
    await press("step_seat")
    check(model.current_clip==Clip.UP,"StandUp")
    advance(1.85)
    check(model.current_clip==-1 and model.pieces.Hem.get_blend_shape_value(0)==0.,"No clothing residue")
    # Exercise each entry directly, including the prerequisite transitions.
    for id in range(3,10):
        stage_key(id)
        var reached:=false
        for n in 580:
            if model.current_clip==id:
                reached=true
                break
            model.advance_idle(1./60.)
        check(reached,"Independent "+Pose.NAMES[id])
        advance(Pose.DURATIONS[id]+.20)
        if model.current_clip==Clip.STRETCH: advance(3.)
        if model.current_clip>=0:
            grab()
            drag_by(Vector2i(9,0))
            drag_by(Vector2i.ZERO,70000)
            let_go()
            await at_rest()
        check(model.current_clip==-1 and model.steps.saved.is_empty(),"Release "+Pose.NAMES[id])
    stage_key(Clip.STRETCH)
    advance(2.94)
    check(model.current_clip==Clip.STRETCH and model.steps.joy>.72,"Stretch peak")
    var arm:int=model.joints["UpperArm_L"]
    var raised:Quaternion=model.rig.get_bone_pose_rotation(arm)
    grab()
    drag_by(Vector2i(9,0))
    model.advance_idle(1./120.)
    check(rad_to_deg(raised.angle_to(model.rig.get_bone_pose_rotation(arm)))<2.,"Continuous arm on grab")
    drag_by(Vector2i.ZERO,70000)
    let_go()
    await at_rest()
    check(model.current_clip==-1 and model.steps.joy==0.,"Stretch recovery")
    print("All 10 clips, sitting, manual + automatic sleep, tap, wake, stretch, drag recovery OK")

func controls_p15() -> void:
    check(model.expression==6 and model.b_tail.visible and not model.follow_pointer and not model.brain.enabled,
        "P14 import")
    check(model.pivot.rotation.x==0. and model.pivot.rotation.z==0.,"Discard legacy pitch")
    await key(KEY_R)
    await shot("idle",win)
    await query_window("idle")
    await spin_test()
    await gestures()
    await checks_p13()
    await sleep_p13()
    await dragging_p14()
    await key(KEY_R)
    model.brain.enabled=false
    model.follow_pointer=false
    await locomotion()
    model.brain.enabled=false
    model.follow_pointer=false
    await seated_actions()
    await key(KEY_R)
    model.brain.enabled=false
    model.follow_pointer=false
    await open_menu()
    await press("mode1")
    await press("strength2")
    await press("close")
    await real_drop(30)
    await real_drop(60)
    await gravity_regrab()
    stage_key(Clip.DOWN)
    advance(2.4)
    await settle()
    validate_floor()
    stage_key(Clip.UP)
    advance(2.)
    await settle()
    validate_floor()
    await key(KEY_2)
    await open_menu()
    await press("larger")
    await press("face3")
    await press("tail")
    await press("level2")
    await press("later")
    await press("close")
    await settle()
    validate_floor()
    model._save()

func restored_p15() -> void:
    check(model.pivot.rotation.x==0. and absf(model.pivot.rotation.y+PI*.25)<.001,"Yaw restored")
    check(model.current_clip==-1 and model.angular_velocity==0.,"No transient state")
    await restored_p14()
