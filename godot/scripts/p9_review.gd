extends "res://scripts/p3_review.gd"
# Real transparent window, deterministic clock after the live test.
# All synthetic input stays inside Godot. No system mouse or keyboard control.
const Activity := preload("res://scripts/p9_activity.gd")
const FPS := 24
const FRAMES := 360
const PEAKS := {36:"tilt", 90:"wave", 165:"turn", 263:"sleep", 315:"pat"}
const NATIVE := [0, 36, 90, 165, 263, 315]
var native_sync := false
var brief := false
var samples := []
var transitions := []
var baseline := PackedByteArray()

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p9-review")+1
    if DisplayServer.get_name()=="headless" or idx>=args.size() or not args[idx].is_valid_identifier():
        get_tree().quit(2)
        return
    var stage := "P11" if "--p11-regression" in args else "P9"
    output=ProjectSettings.globalize_path("res://../evidence/"+stage+"/"+args[idx])
    if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        get_tree().quit(2)
        return
    native_sync="--native-sync" in args
    brief="--brief" in args
    await get_tree().create_timer(.6).timeout
    var win:=get_window()
    check(win.transparent and win.transparent_bg and win.borderless and win.msaa_3d==Viewport.MSAA_4X,"Window")
    await key(KEY_R)
    print("Head center ",model._head_center()," hit ",model._on_head(Vector2(320,191)))
    check(model._on_head(Vector2(320,191)) and not model._on_head(Vector2(320,380)),"Head region")
    await key(KEY_A)
    await get_tree().create_timer(.65).timeout
    check(model.action.pose.y>.65, "Live tilt")
    await key(KEY_P)
    var frozen: float=model.action.elapsed
    await settle()
    check(model.idle_paused and frozen==model.action.elapsed, "Live pause")
    await key(KEY_P)
    check(not model.idle_paused and model.action.elapsed>frozen,"Live resume")
    print("Live tilt and pause at ",frozen)
    model.set_process(false)
    await key(KEY_R)
    model.rng.seed=6431
    await story()
    await exercise()
    var data := {"fps":FPS,"bones":model.Motion.BONES,"samples":samples,"interruptions":transitions}
    var file:=FileAccess.open(output.path_join("samples.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(data))
    file.close()
    check(brief or count==FRAMES+20,"Frame count")
    print("P9_REVIEW_FAILED" if failed else "P9_REVIEW_OK", " frames=",count," samples=",samples.size()," transitions=",transitions.size())
    get_tree().quit(1 if failed else 0)

func sample() -> Dictionary:
    var a: RefCounted = model.action
    var offsets := []
    for j in model.bones.size():
        var v: Vector3 = model.rig.get_bone_pose_position(model.bones[j])-model.origins[j]
        offsets.append([v.x,v.y,v.z])
    # Record the final rotations in the common rest space, including any
    # action-specific correction, so Blender does not duplicate the curves.
    var rotations := {}
    for idx in model.channels:
        var rest_q: Quaternion = model.rig.get_bone_rest(idx).basis.get_rotation_quaternion()
        var global_q: Quaternion = model.rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
        var delta: Quaternion = global_q * rest_q.inverse() * model.rig.get_bone_pose_rotation(idx) * global_q.inverse()
        if Vector3(delta.x,delta.y,delta.z).length() > .0000005:
            rotations[model.rig.get_bone_name(idx)] = [delta.w,delta.x,-delta.z,delta.y]
    var closed: float = maxf(model.blink, a.rest+a.joy)
    for lid in model.eyelids:
        var shut: float = lid.get_blend_shape_value(lid.find_blend_shape_by_name("Shut"))
        var half: float = lid.get_blend_shape_value(lid.find_blend_shape_by_name("HalfBlink"))
        check(absf(shut-maxf(0.,2.*closed-1.))<.0001 and absf(half-1.+absf(2.*closed-1.))<.0001,"Lids")
    check(a.pose.x+a.pose.y+a.pose.z<=1.001 and a.pose.w<=1.001 and closed<=1.001,"Bounded blend")
    return {"move":offsets, "rotations":rotations, "pose":[a.pose.x,a.pose.y,a.pose.z,a.pose.w], "blink":closed,
        "look":[a.look.x,-a.look.y], "sleep":a.rest, "joy":a.joy}

func story() -> void:
    for i in FRAMES:
        if i>0: model.advance_idle(1./FPS)
        match i:
            12, 75, 138: await key(KEY_A)
            206: await key(KEY_S)
            299: await pointer(Vector2(320,193))
        samples.append(sample())
        if i in NATIVE:
            print("Frame ",i," ",model.window.title," ",model.action.pose," head ",model._head_center())
        if i==263:
            check(model.action.rest==1. and model.action.kind==Activity.Kind.SLEEP,"Asleep")
        if i==315:
            check(model.action.joy==1. and model.action.rest==0. and model.action.kind==Activity.Kind.PAT,"Wake pat")
        if not brief or i in NATIVE or i in [219,228,303,308,338,359]:
            await shot("story_%03d"%i, true)
        if i in NATIVE and native_sync:
            var ack:=output.path_join("win_story_%03d.log"%i)
            var before:=Time.get_ticks_msec()
            while not FileAccess.file_exists(ack) and Time.get_ticks_msec()-before<6500:
                await get_tree().create_timer(.03).timeout
            check(FileAccess.file_exists(ack),"Native sync "+str(i))
        if i in PEAKS:
            for tail in [false,true]:
                model.set_tail(tail)
                for angle in [90,180]:
                    model.show_angle(angle)
                    model._update_signs()
                    await shot("%s_%s_%03d"%[PEAKS[i],"B" if tail else "A",angle],false)
            model.set_tail(false)
            model.show_angle(0.)
            model._update_signs()
    check(model.action.kind==Activity.Kind.IDLE and not model.signs.visible,"Settled after pet")

func shot(id: String, front: bool) -> void:
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var frame:=get_window().get_texture().get_image()
    var rect:=frame.get_used_rect()
    check(frame.get_size()==Vector2i(640,640) and frame.get_format()==Image.FORMAT_RGBA8,id+" RGBA")
    check(rect.position.x>0 and rect.position.y>0 and rect.end.x<640 and rect.end.y<640 and rect.size.y>=472,id+" bounds")
    if "--p11-regression" in OS.get_cmdline_user_args() and front:
        var folder := output.path_join("cached")
        if count==0: DirAccess.make_dir_recursive_absolute(folder)
        var alpha: Image = model.mask.duplicate()
        # Preserve exactly the hit map behind this frame for pixel comparisons.
        alpha.convert(Image.FORMAT_RGBA8)
        check(alpha.save_png(folder.path_join(id+".png"))==OK,"Cached alpha "+id)
    var cached: Rect2i=model.mask.get_used_rect()
    check((cached.position-rect.position).length()<=2 and (cached.end-rect.end).length()<=2,id+" mask "+str(cached)+" vs "+str(rect))
    if front:
        var pixels:=frame.get_region(Rect2i(255,538,130,44)).get_data()
        if baseline.is_empty(): baseline=pixels
        for n in range(3,pixels.size(),4):
            if pixels[n]!=baseline[n]:
                check(false,id+" feet")
                break
    check(frame.save_png(output.path_join("godot_"+id+".png"))==OK,id)
    count+=1

func send(event: InputEvent) -> void:
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func motion(pos: Vector2, delta: Vector2) -> void:
    var move:=InputEventMouseMotion.new()
    move.position=pos
    move.relative=delta
    send(move)

func pointer(pos: Vector2, drag:=false) -> void:
    # Only the gesture offsets use the P1 audit branch for synthetic coordinates.
    model.audit=true
    for down in [true, false]:
        var ev:=InputEventMouseButton.new()
        ev.button_index=MOUSE_BUTTON_LEFT
        ev.pressed=down
        ev.position=pos
        send(ev)
        if down and drag:
            motion(pos+Vector2(14,0),Vector2(14,0))
            check(model.last_delta==Vector2i(14,0),"Drag moved")
            motion(pos,Vector2(-14,0))
    model.audit=false
    await settle()

func exercise() -> void:
    await key(KEY_R)
    await pointer(Vector2(320,391))
    await pointer(Vector2(18,10))
    await pointer(Vector2(320,188),true)
    check(model.action.kind==Activity.Kind.IDLE,"Coat, air and drag do not pat")
    motion(Vector2(357,181),Vector2(45,0))
    check(model.action.kind==Activity.Kind.IDLE,"Single pass")
    motion(Vector2(303,182),Vector2(-54,1))
    check(model.action.kind==Activity.Kind.PAT,"Stroke")
    for i in 8: model.advance_idle(1./FPS)
    await key(KEY_U)
    check(model.action.elapsed>.3,"Pat debounce")
    await key(KEY_R)
    for i in 58: model.advance_idle(1./FPS)
    check(model.blink>.95,"Mid blink")
    await key(KEY_U)
    model.advance_idle(1./FPS)
    check(model.blink>.9,"Blink continues during pet")
    await key(KEY_R)
    var seen := []
    for i in 9:
        model.next_action=.001
        model.advance_idle(.03)
        var choice: int=model.action.kind
        check(choice in [1,2,3] and (seen.is_empty() or choice!=seen.back()),"Random repeat")
        seen.append(choice)
        for n in 65: model.advance_idle(1./FPS)
    check(seen.has(1) and seen.has(2) and seen.has(3),"Random coverage")
    print("Scheduled ",seen)
    await key(KEY_R)
    model.quiet=model.sleep_after-.02
    model.advance_idle(.03)
    check(model.action.kind==Activity.Kind.SLEEP,"Timeout")
    for i in 48: model.advance_idle(1./FPS)
    await pointer(Vector2(320,391))
    for i in 20: model.advance_idle(1./FPS)
    check(model.action.kind==Activity.Kind.IDLE and model.action.rest==0. and model.quiet<1.,"Wake on coat")
    await key(KEY_R)
    for i in 125:
        match i:
            0, 9: await key(KEY_A)
            28: await key(KEY_U)
            42, 60: await key(KEY_S)
            80, 89: await key(KEY_A)
        var prev: Vector4 = model.action.pose
        model.advance_idle(1./FPS)
        check(prev.distance_to(model.action.pose)<.33,"Transition "+str(i))
        transitions.append(sample())
    await key(KEY_R)
    await key(KEY_B)
    await key(KEY_Y)
    await key(KEY_F4)
    await key(KEY_U)
    for i in 18: model.advance_idle(1./FPS)
    check(model.expression==3 and model.gaze==Vector2.LEFT and model.blink==.5,"Manual values")
    for lid in model.eyelids:
        check(lid.get_blend_shape_value(lid.find_blend_shape_by_name("HalfBlink"))==1.,"Manual lid")
    await key(KEY_K)
    var before: float=model.action.elapsed
    model.advance_idle(.05)
    check(model.action.elapsed==before and not model.signs.visible,"Skirt only")
    await key(KEY_R)
    await key(KEY_N)
    model.next_action=0.
    model.advance_idle(.05)
    check(model.pose_index==1 and model.action.kind==Activity.Kind.IDLE,"Static pose priority")
    await key(KEY_R)
    check(model.pose_index==0 and model.blink==0. and model.action.kind==Activity.Kind.IDLE and not model.signs.visible and not model.idle_paused,"Reset")
    print("Interruption samples ",transitions.size()," click, stroke, drag, timeout and overrides tested")
