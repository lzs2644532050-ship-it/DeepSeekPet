extends "res://scripts/p13_review.gd"

# Only the isolated dev process receives synthetic Godot events. Win32 checks
# the actual window rectangles and hit ownership without moving the OS cursor.
var collisions: Array[Vector2] = []
var down_at := Vector2(320,320)
var last_pos := Vector2i.ZERO
var final_pos := Vector2i.ZERO

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p14-review")+1
    if DisplayServer.get_name()=="headless" or idx+1>=args.size() or not args[idx].is_valid_identifier():
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P14/"+args[idx])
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
    print("P14 desktop area ",model.body.area," window ",win.position," mask ",model.silhouette," sole ",model.sole_y)
    if restored: await restored_p14()
    else: await controls_p14()
    if failed:
        print("P14_REVIEW_FAILED")
        get_tree().quit(1)
        return
    print("P14_RESTORE_OK" if restored else "P14_REVIEW_OK"," PNGs=",count)
    if restored:
        await open_menu()
        await press("quit")
    else:
        await key(KEY_ESCAPE)
    if not model.closing: get_tree().quit(1)

func grab() -> void:
    model.audit=true
    model.replay_usec+=20000
    down_at=Vector2(win.size)*.5
    button_event(true,down_at)
    check(model.gesture==MOUSE_BUTTON_LEFT and not model.body.running and model.body.velocity==Vector2.ZERO,"Grab priority")

func drag_by(amount: Vector2i, usec := 16667) -> void:
    model.replay_usec+=usec
    var event:=InputEventMouseMotion.new()
    event.button_mask=MOUSE_BUTTON_MASK_LEFT
    event.position=down_at
    event.relative=Vector2(amount)
    win.push_input(event,true)

func let_go() -> void:
    button_event(false,down_at)
    model.audit=false
    check(model.gesture==MOUSE_BUTTON_NONE and not model.dragging,"Released")

func at_rest() -> void:
    advance(2.)
    await settle()
    check(not model._busy() and not model.align_pending and model.feedback.saved.is_empty(),"All clocks settled")
    check(model.body.velocity==Vector2.ZERO and model.posture==&"","No residue")

func contact_distance() -> int:
    return model.body.area.end.y-win.position.y-maxi(model.silhouette.end.y,model.sole_y)

func validate_floor() -> void:
    check(model.body.grounded and contact_distance()==0,"Floor "+str(contact_distance()))
    check(win.position.y+win.size.y>model.body.area.end.y+10,"Transparent margin below floor")
    check(absi(model.silhouette.end.y-model.sole_y)<5,"Visible shoes and mesh sole")

func dragging_p14() -> void:
    await key(KEY_R)
    await settle()
    model.brain.enabled=false
    model.follow_pointer=false
    var init_at := win.position
    check(model.reserve_posture(&"walk"),"P13 locomotion hook")
    grab()
    check(model.posture==&"","Revoke walk")
    drag_by(Vector2i(4,-1))
    check(not model.dragging and win.position==init_at,"Click slop")
    for i in 10:
        drag_by(Vector2i(8,0))
        model.advance_idle(1./60.)
    check(model.feedback.puzzled>.52 and model.feedback.surprised<.05,"Puzzled")
    var before := win.position
    drag_by(Vector2i(14000,3))
    check(win.position==before and model.pointer.suspect,"Warp rejected")
    drag_by(Vector2i(-13993,-3))
    for i in 11:
        drag_by(Vector2i(32,0))
        model.advance_idle(1./60.)
    var pose: Quaternion=model.rig.get_bone_pose_rotation(model.joints.Spine)
    check(model.feedback.surprised>.8 and model.feedback.lean.x>.9 and model.feedback.tail.x<model.feedback.lean.x,"Fast feedback and lag")
    check(model.feedback.saved.size()>=25,"Articulated pose")
    let_go()
    check(pose==model.rig.get_bone_pose_rotation(model.joints.Spine),"No release snap")
    var released := win.position
    check(model.body.running and model.body.velocity.x>350. and model._frame_limit()==60,"Inertia")
    await shot("surprise",win)
    await key(KEY_P)
    var stopped: Vector2=model.body.position
    advance(.5)
    check(model.idle_paused and model.body.position==stopped,"Pause flight")
    await key(KEY_P)
    await at_rest()
    var travel := win.position.x-released.x
    check(travel>20 and travel<110 and win.position.y==released.y,"Float distance "+str(travel))
    check(pose!=model.rig.get_bone_pose_rotation(model.joints.Spine),"Restored spine")
    print("Float throw ",released," -> ",win.position," glide=",travel," px, puzzle / surprise / pause / resume")
    await key(KEY_F4)
    grab()
    for i in 9:
        drag_by(Vector2i(-41,3))
        model.advance_idle(1./60.)
    var mouth: MeshInstance3D=model.pieces.Smile
    check(mouth.get_blend_shape_value(mouth.find_blend_shape_by_name("Shy"))==1. and
        mouth.get_blend_shape_value(mouth.find_blend_shape_by_name("Surprise"))==0.,"Manual expression priority")
    var cancelled := win.position
    win.focus_exited.emit()
    model.audit=false
    check(model.gesture==MOUSE_BUTTON_NONE and not model.body.running and model.pointer.times.is_empty() and not model.tap,"Focus cancellation")
    await at_rest()
    check(win.position==cancelled,"No throw on focus loss")
    await key(KEY_F1)
    grab()
    for n in 6: drag_by(Vector2i(13,1))
    drag_by(Vector2i.ZERO,68000)
    let_go()
    check(not model.body.running,"Hold cancels throw")
    var writes: int=model.preferences.writes
    for i in 40:
        var sign_x := 1 if i%2==0 else -1
        var prev: Quaternion=model.rig.get_bone_pose_rotation(model.joints.Spine)
        grab()
        check(prev==model.rig.get_bone_pose_rotation(model.joints.Spine),"No regrab pop")
        for n in 4:
            drag_by(Vector2i(11*sign_x,0),10500)
            model.advance_idle(.0105)
        let_go()
        check(model.body.velocity.x*sign_x>0,"New velocity")
        model._process(.020)
    check(model.preferences.writes==writes,"No writes across 40 throws")
    await at_rest()
    print("Focus loss, user expression, pointer jump and stop, 40 rapid reversals OK")

func edges_p14() -> void:
    for wall in ["left","right","top","bottom"]:
        var n: Vector2 = {"left":Vector2.RIGHT,"right":Vector2.LEFT,"top":Vector2.DOWN,"bottom":Vector2.UP}[wall]
        var start: Vector2 = model.body.low.lerp(model.body.high,.5)
        if n.x!=0.: start.x=model.body.low.x+5 if n.x>0 else model.body.high.x-5
        if n.y!=0.: start.y=model.body.low.y+5 if n.y>0 else model.body.high.y-5
        collisions.clear()
        model.body.launch(start,-n*1900.)
        model.advance_idle(1./60.)
        check(n in collisions and model.body.velocity.dot(n)>0.,"Contact "+wall)
        await at_rest()
        # Place the relaxed silhouette flush for the actual Win32 queries.
        model.body.stop(start-n*22.)
        model._keep_reachable()
        await settle()
        var rect: Rect2i=model.silhouette
        rect.position+=win.position
        check(model.body.area.encloses(rect),"No clipping "+wall+" "+str(rect))
        check(model.body.position.dot(n)==minf(model.body.low.dot(n),model.body.high.dot(n)),"Flush "+wall)
        print("Edge ",wall," visible=",rect," origin=",win.position)
        await query_window(wall)
    await key(KEY_R)
    model.follow_pointer=false
    model.brain.enabled=false

func real_drop(hz: int) -> void:
    model._center()
    await settle()
    model._save()
    var baseline: int=model.preferences.writes
    grab()
    for i in 7: drag_by(Vector2i(-5,-21))
    drag_by(Vector2i.ZERO,70000)
    let_go()
    var initial := win.position
    check(model.body.running and model.body.velocity==Vector2.ZERO,"Gravity from rest")
    var peak := 0.
    var n := 0
    var start := Time.get_ticks_usec()
    var last := start
    var stats := PackedStringArray(["elapsed_us,x,y,velocity_x,velocity_y,bend,grounded,writes"])
    collisions.clear()
    var captured := false
    if hz==60: model.set_process(true)
    while model._busy() and n<hz*4:
        Engine.max_fps=hz
        await get_tree().process_frame
        var now := Time.get_ticks_usec()
        if hz!=60: model._process((now-last)*.000001)
        last=now
        await RenderingServer.frame_post_draw
        n+=1
        var amount: float=model.feedback.bend()
        peak=maxf(amount,peak)
        if amount>.72 and not captured:
            captured=true
            check(win.get_texture().get_image().save_png(output.path_join("bend"+str(hz)+".png"))==OK,"Knee frame")
            count+=1
        stats.append("%d,%d,%d,%.3f,%.3f,%.5f,%d,%d"%[now-start,win.position.x,win.position.y,
            model.body.velocity.x,model.body.velocity.y,amount,int(model.body.grounded),model.preferences.writes-baseline])
        check(model.preferences.writes==baseline,"No write during descent or recovery")
    model.set_process(false)
    var log := FileAccess.open(output.path_join("drop"+str(hz)+".csv"),FileAccess.WRITE)
    log.store_string("\n".join(stats)+"\n")
    log.close()
    check(not model._busy() and peak>.7 and Vector2.UP in collisions and model.body.rebounds<=2,"Gravity feedback")
    validate_floor()
    var parked:=win.position
    for i in 42: model._process(1./60.)
    check(win.position==parked and model.preferences.writes==baseline+1,"One debounced save at rest")
    var cfg:=ConfigFile.new()
    check(cfg.load(model.preferences.path)==OK and cfg.get_value("pet","position")==parked,"Final position")
    print("D3D12 drop cap ",hz," frames ",n," mean fps ",snappedf(n*1000000./(last-start),.1),
        " ",initial," -> ",parked," peak=",peak," rebounds=",model.body.rebounds," writes=0+1")
    if hz==30: last_pos=parked
    else: check(last_pos==parked,"Identical floor at 30 / 60")

func gravity_regrab() -> void:
    model._center()
    await settle()
    grab()
    for i in 5: drag_by(Vector2i(14,0))
    let_go()
    advance(.15)
    check(model.body.running and model.body.velocity.y>0.,"Falling")
    grab()
    var pos:=win.position
    drag_by(Vector2i(-24,9))
    advance(.15)
    check(win.position==pos+Vector2i(-24,9),"Interrupt gravity")
    win.focus_exited.emit()
    model.audit=false
    await at_rest()
    check(not model.body.grounded and win.position==pos+Vector2i(-24,9),"Focus loss does not launch gravity")
    grab()
    drag_by(Vector2i(0,15))
    let_go()
    for n in 100:
        model.advance_idle(1./60.)
        if model.feedback.bend()>.45: break
    check(model.posture==&"land" and model.feedback.bend()>.45,"Required landing priority")
    grab()
    check(model.posture==&"","Release required posture")
    drag_by(Vector2i(0,-70))
    drag_by(Vector2i.ZERO,70000)
    let_go()
    await at_rest()
    validate_floor()
    for code in [KEY_2,KEY_3,KEY_5,KEY_7,KEY_1]:
        await key(code)
        validate_floor()
        var rect: Rect2i=model.silhouette
        rect.position+=win.position
        check(model.body.area.encloses(rect),"Rotated floor "+str(code))
    print("Gravity interruption, focus cancellation, regrab mid-knee and floor at 45/90/180/270/0 degrees OK")

func controls_p14() -> void:
    check(model.expression==6 and model.b_tail.visible and not model.follow_pointer,"P12 fields")
    check(not model.brain.enabled and model.brain.level==2 and model.sleep_after==300.,"P13 migration")
    check(model.body.mode==0 and model.body.strength==1,"Physics defaults")
    await key(KEY_R)
    await shot("idle",win)
    await query_window("idle")
    await gestures()
    await checks_p13()
    await sleep_p13()
    await dragging_p14()
    await edges_p14()
    await open_menu()
    await press("mode1")
    for i in [0,1,2]:
        await press("strength"+str(i))
        check(model.body.strength==i,"Strength "+str(i))
    await press("mode0")
    check(model.body.mode==0,"Floating mode")
    await press("mode1")
    check(model.body.mode==1,"Gravity mode")
    await shot("menu",popup)
    await query_window("menu")
    await press("close")
    await real_drop(30)
    await real_drop(60)
    await shot("floor",win)
    await query_window("floor")
    await gravity_regrab()
    for edge in [224,1024,640]:
        model._resize(edge)
        await settle()
        validate_floor()
        print("Zoom ",win.size," bounds ",model.silhouette," sole ",model.sole_y," gap ",contact_distance())
    await open_menu()
    await press("larger")
    await press("level2")
    await press("later")
    await press("face3")
    await press("tail")
    await press("close")
    await settle()
    validate_floor()
    check(win.size.x==704 and model.b_tail.visible and model.expression==3,"Saved options")
    final_pos=win.position
    model._save()
    print("Exit at ",final_pos," gap ",contact_distance()," B / gravity / strong / shy")

func restored_p14() -> void:
    var cfg:=ConfigFile.new()
    check(cfg.load(model.preferences.path)==OK and win.position==cfg.get_value("pet","position"),"Restart overhang")
    check(model.body.mode==1 and model.body.strength==2 and win.size.x==704 and model.expression==3 and
        model.b_tail.visible and model.sleep_after==300. and model.brain.level==2 and not model.brain.enabled,"Restore")
    validate_floor()
    await shot("restored",win)
    await query_window("restored")
    await open_menu()
    await press("reset")
    await settle()
    check(not model.body.grounded and model.body.mode==0 and model.body.strength==1 and
        model.brain.enabled and model.brain.level==1 and win.size.x==640,"Reset")
    print("Restore / reset old and new settings OK")
