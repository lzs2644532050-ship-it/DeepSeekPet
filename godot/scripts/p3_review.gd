extends Node

# Loaded only by the opt-in P3 inspection run. Every saved PNG is a window
# viewport readback. No desktop capture or system input injection.
@onready var model = get_parent()
var failed := false
var output := ""
var count := 0

func check(ok: bool, reason: String) -> void:
    if not ok:
        failed = true
        push_error(reason)

func settle() -> void:
    for i in range(4):
        await RenderingServer.frame_post_draw

func key(code: Key) -> void:
    for down in [true,false]:
        var ev := InputEventKey.new()
        ev.keycode = code
        ev.pressed = down
        Input.parse_input_event(ev)
        Input.flush_buffered_events()
    await settle()

func capture(label: String, angle: int) -> void:
    model.show_angle(angle)
    await settle()
    var frame := get_window().get_texture().get_image()
    var rect := frame.get_used_rect()
    var name := "godot_%s_%03d" % [label,angle]
    check(frame.get_size() == Vector2i(640,640), "Size " + name)
    if not model.detail:
        check(rect.size.y in [499,500] and rect.position.x>0 and rect.end.x<640, "Bounds " + name)
        check(frame.get_pixel(0,0).a == 0 and frame.get_pixel(320,320).a > .9, "Alpha " + name)
    check(model.mask != null and model.mask.get_used_rect()==rect, "Mask " + name)
    check(frame.save_png(output.path_join(name+".png"))==OK,"Save " + name)
    count += 1
    print(name, " ", rect)
    var native_angles := [0,90] if model.detail else [0,90,180]
    if "--native-sync" in OS.get_cmdline_user_args() and angle in native_angles:
        var ack := output.path_join("win_%s_%03d.log" % [label,angle])
        var start := Time.get_ticks_msec()
        while not FileAccess.file_exists(ack) and Time.get_ticks_msec()-start<5000:
            await get_tree().create_timer(.04).timeout
        check(FileAccess.file_exists(ack), "Native timeout " + name)

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p3-review") + 1
    if DisplayServer.get_name()=="headless" or idx>=args.size() or not args[idx].is_valid_identifier():
        push_error("Use a fresh P3 run name and Windows renderer")
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P3/" + args[idx])
    if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Choose a fresh P3 review folder")
        get_tree().quit(2)
        return
    await get_tree().create_timer(.6).timeout
    var win := get_window()
    check(win.transparent and win.transparent_bg and win.borderless,"Window flags")
    check(win.msaa_3d==Viewport.MSAA_4X, "MSAA")
    check(model.a_tail.visible and not model.b_tail.visible and not model.detail and model.eye_state==0, "Defaults")
    var all := model.find_children("*","MeshInstance3D",true,false)
    print("P3 GLB ",all.size()," meshes, ",model.eyelids.size()," lid meshes")
    for item in all:
        var part := item as MeshInstance3D
        if part.get_parent().name=="FaceFeatures" or part.name=="CheekVolume":
            var mat := part.get_active_material(0) as StandardMaterial3D
            check(mat != null and mat.vertex_color_use_as_albedo, "Vertex colors " + part.name)
    await key(KEY_2)
    check(is_equal_approx(model.pivot.rotation_degrees.y,-45.),"Shortcut")
    await key(KEY_RIGHT)
    check(is_equal_approx(model.pivot.rotation_degrees.y,-60.),"Step")
    await key(KEY_LEFT)
    check(is_equal_approx(model.pivot.rotation_degrees.y,-45.),"Step back")
    var draft := "--quick" in args
    for tail in ["A","B"]:
        if tail=="B":
            await key(KEY_SPACE)
        check(model.a_tail.visible==(tail=="A") and model.b_tail.visible==(tail=="B"), "Tail " + tail)
        var active := 0
        var triangles := 0
        for part in all:
            if part.is_visible_in_tree():
                active+=1
                triangles+=part.mesh.get_faces().size()/3
        print("P3 ",tail," meshes=",active," triangles=",triangles)
        check(active==all.size()-3, "Unexpected mesh count")
        for angle in range(0,360,15):
            if not draft or (angle==0 or angle==90):
                await capture(tail,angle)
    await key(KEY_SPACE)
    await key(KEY_F)
    check(model.detail and is_equal_approx(model.camera.size,1.52), "Detail")
    for state in range(3):
        if state>0:
            await key(KEY_B)
        check(model.eye_state==state,"Lid hotkey")
        for part in model.eyelids:
            for i in range(2):
                check(is_equal_approx(part.get_blend_shape_value(i),float(i==state-1)), "Blink weights")
        for angle in range(0,360,15):
            if not draft or angle in [0,45,90,270,315]:
                await capture(model.EYES[state],angle)
    await key(KEY_R)
    check(model.eye_state==0 and not model.detail and model.a_tail.visible and
        model.pivot.rotation.is_zero_approx() and is_equal_approx(model.camera.size,4.), "Reset")
    check(count==(19 if draft else 120),"Capture count")
    print("P3_REVIEW_FAILED" if failed else "P3_REVIEW_OK", " frames=",count)
    get_tree().quit(1 if failed else 0)
