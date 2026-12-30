extends "res://scripts/p3_review.gd"

# Only used in explicit --p4-review runs. Reuse the frame and input safeguards
# of P3, with two extra cameras for the hood and curls.
func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p4-review") + 1
    if DisplayServer.get_name()=="headless" or idx>=args.size() or not args[idx].is_valid_identifier():
        push_error("Use a fresh P4 run name and Windows renderer")
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P4/" + args[idx])
    if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Choose a fresh P4 review folder")
        get_tree().quit(2)
        return
    await get_tree().create_timer(.6).timeout
    var win := get_window()
    check(win.transparent and win.transparent_bg and win.borderless,"Window flags")
    check(win.msaa_3d==Viewport.MSAA_4X,"MSAA")
    check(model.a_tail.visible and not model.b_tail.visible and not model.detail and model.eye_state==0,"Defaults")
    var all := model.find_children("*","MeshInstance3D",true,false)
    print("P4 GLB ",all.size()," meshes, ",model.eyelids.size()," lid meshes")
    check(model.eyelids.size()==14 and model.painted_parts>80,"Missing lids or P4 meshes")
    for part in all:
        if part.get_parent().name=="FaceFeatures" or part.name=="CheekVolume":
            var mat := part.get_active_material(0) as StandardMaterial3D
            check(mat != null and mat.vertex_color_use_as_albedo, "Face colors " + part.name)
    await key(KEY_2)
    await key(KEY_RIGHT)
    check(is_equal_approx(model.pivot.rotation_degrees.y,-60.),"Shortcut and 15 degree step")
    await key(KEY_LEFT)
    check(is_equal_approx(model.pivot.rotation_degrees.y,-45.),"Step back")
    var draft := "--quick" in args
    for pose in ["A","B","crest","curls","open","half","shut"]:
        match pose:
            "B": await key(KEY_SPACE)
            "crest":
                await key(KEY_SPACE)
                await key(KEY_H)
            "curls": await key(KEY_C)
            "open": await key(KEY_F)
            "half","shut": await key(KEY_B)
        check(model.b_tail.visible==(pose=="B") and model.a_tail.visible!=(pose=="B"),"Tail " + pose)
        var eyes := maxi(0,model.EYES.find(pose))
        check(model.eye_state==eyes,"Pose "+pose)
        for part in model.eyelids:
            for i in range(2):
                check(is_equal_approx(part.get_blend_shape_value(i),float(i==eyes-1)),"Blink weights")
        var size_y := Vector2(1.52,.274)
        if pose in ["A","B"]:
            size_y=Vector2(4.,0.)
            var active := 0
            var triangles := 0
            for part in all:
                if part.is_visible_in_tree():
                    active+=1
                    triangles+=part.mesh.get_faces().size()/3
            print("P4 ",pose," meshes=",active," triangles=",triangles)
            check(active==all.size()-3,"Active mesh count")
        elif pose in ["crest","curls"]:
            size_y=Vector2(2.5,.60 if pose=="crest" else -.13)
        check(size_y.is_equal_approx(Vector2(model.camera.size,model.camera.position.y)),"Camera "+pose)
        for angle in range(0,360,15):
            if not draft or angle%45==0:
                await capture(pose,angle)
    await key(KEY_R)
    check(model.eye_state==0 and not model.detail and model.a_tail.visible and
        model.pivot.rotation.is_zero_approx() and is_equal_approx(model.camera.size,4.),"Reset")
    check(count==(56 if draft else 168),"Capture count")
    print("P4_REVIEW_FAILED" if failed else "P4_REVIEW_OK"," frames=",count)
    get_tree().quit(1 if failed else 0)
