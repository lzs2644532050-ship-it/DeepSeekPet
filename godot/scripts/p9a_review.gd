extends "res://scripts/p3_review.gd"

const FPS := 30
const LENGTH := 132
const Motion := preload("res://scripts/p9a_motion.gd")
var native_sync := false

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p9a-review")+1
    if DisplayServer.get_name()=="headless" or idx>=args.size() or not args[idx].is_valid_identifier():
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P9A/"+args[idx])
    if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        get_tree().quit(2)
        return
    native_sync="--native-sync" in args
    await get_tree().create_timer(.6).timeout
    var win:=get_window()
    check(win.transparent and win.transparent_bg and win.borderless and win.msaa_3d==Viewport.MSAA_4X,"Window")
    # Live play first; then step the very same driver for reproducible PNGs.
    await key(KEY_R)
    var seen := 0.
    var peak := 0.
    var first := model.breath_time as float
    while model.breath_time<3. and model.breath_time>=first:
        await RenderingServer.frame_post_draw
        seen=maxf(seen,model.blink)
        peak=maxf(peak,model.sampled_lift)
    check(peak>.02 and seen>.89 and model.blink==0.,"Live cycle")
    print("Live peak ",peak," maximum closure ",seen)
    await key(KEY_P)
    var t := model.breath_time as float
    await settle()
    check(model.idle_paused and model.breath_time==t,"Pause")
    await key(KEY_P)
    check(not model.idle_paused and model.breath_time>t,"Resume")
    model.set_process(false)
    await key(KEY_R)
    await series("idle",0,LENGTH-1)
    await key(KEY_R)
    await key(KEY_F)
    await series("face",66,82)
    for i in 8:
        model.set_expression(i)
        model.set_gaze(Vector2.RIGHT)
        model.set_blink(1.)
        for lid in model.eyelids:
            check(lid.get_blend_shape_value(lid.find_blend_shape_by_name("Shut"))==1.,"Closed "+str(i))
        model.set_blink(0.)
        check(model.expression==i and model.gaze==Vector2.RIGHT,"Mood preserved")
    await key(KEY_R)
    await key(KEY_F6)
    for i in 90: model.advance_idle(1./FPS)
    for lid in model.eyelids:
        check(lid.get_blend_shape_value(lid.find_blend_shape_by_name("Shut"))==1.,"Laugh")
    await key(KEY_F1)
    for value in [.5,1.,0.]:
        await key(KEY_B)
        for i in 98: model.advance_idle(1./FPS)
        check(is_equal_approx(model.blink,value),"Manual "+str(value))
    await key(KEY_K)
    t=model.breath_time
    model.advance_idle(.04)
    check(t==model.breath_time,"Skirt")
    await key(KEY_R)
    await key(KEY_SPACE)
    await key(KEY_N)
    await key(KEY_2)
    await series("reach",52,52)
    check(model.pose_index==1 and model.b_tail.is_visible_in_tree(),"Body B")
    await key(KEY_R)
    await key(KEY_3)
    await series("side",52,52)
    await key(KEY_R)
    # Inspect scheduling with frame intervals that do not divide the cycle.
    for fps in [24,60,91]:
        var closures := 0
        var closed := false
        for i in range(24*fps):
            model.advance_idle(1./fps)
            if not closed and model.blink>.9: closures+=1
            closed=model.blink>.9
        check(closures==6,"Cadence "+str(fps)+" saw "+str(closures))
        await key(KEY_R)
    check(model.breath_time==0. and model.blink==0. and not model.idle_paused,"Reset")
    check(count==151,"PNG count")
    print("P9A_REVIEW_FAILED" if failed else "P9A_REVIEW_OK"," frames=",count)
    get_tree().quit(1 if failed else 0)

func series(label: String,start: int,end: int) -> void:
    var last_eye := -1.
    var baseline := PackedByteArray()
    for i in end+1:
        if i>0: model.advance_idle(1./FPS)
        if i<start: continue
        await RenderingServer.frame_post_draw
        await RenderingServer.frame_post_draw
        var frame := get_window().get_texture().get_image()
        var rect := frame.get_used_rect()
        var id := "%s_%03d"%[label,i]
        check(frame.get_size()==Vector2i(640,640),id+" dimensions")
        var expected := Motion.closure(float(i)/FPS-Motion.FIRST)
        check(absf(model.blink-expected)<.0001,id+" blink")
        if label=="idle":
            # Shadowing can change RGB. Check the exact alpha of both shoes.
            var shoes := frame.get_region(Rect2i(255,538,130,44))
            check(shoes.get_format()==Image.FORMAT_RGBA8,id+" RGBA")
            var pixels := shoes.get_data()
            if i==0: baseline=pixels
            for j in range(3,pixels.size(),4):
                if pixels[j]!=baseline[j]:
                    check(false,id+" boot silhouette")
                    break
            check(abs(model.mask.get_used_rect().position.y-rect.position.y)<=1,id+" mask")
        if last_eye!=model.blink or i%26==0:
            print(id," ",rect," eyelid ",model.blink)
        last_eye=model.blink
        check(frame.save_png(output.path_join("godot_"+id+".png"))==OK,id)
        count+=1
        if native_sync and label=="idle" and i in [0,52,73,131]:
            var ack:=output.path_join("win_"+id+".log")
            var before:=Time.get_ticks_msec()
            while not FileAccess.file_exists(ack) and Time.get_ticks_msec()-before<6500:
                await get_tree().create_timer(.03).timeout
            check(FileAccess.file_exists(ack),"Waiting for native "+id)
