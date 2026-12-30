extends "res://scripts/p3_review.gd"

# Only used in explicit --p6-review runs. Reuse the frame and input safeguards
# of P3, with clothing cameras and the isolated skirt turntable.
func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p6-review") + 1
    if DisplayServer.get_name()=="headless" or idx>=args.size() or not args[idx].is_valid_identifier():
        push_error("Use a fresh P6 run name and Windows renderer")
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P6/" + args[idx])
    if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Choose a fresh P6 review folder")
        get_tree().quit(2)
        return
    await get_tree().create_timer(.6).timeout
    var win := get_window()
    check(win.transparent and win.transparent_bg and win.borderless,"Window flags")
    check(win.msaa_3d==Viewport.MSAA_4X,"MSAA")
    check(model.a_tail.visible and not model.b_tail.visible and not model.detail and model.eye_state==0,"Defaults")
    var all := model.find_children("*","MeshInstance3D",true,false)
    print("P6 GLB ",all.size()," meshes, ",model.eyelids.size()," lid meshes")
    check(model.eyelids.size()==14 and model.painted_parts==96 and model.garment_parts==111,"Missing lids, hair or garments")
    check(all.size()==250 and model.sheet_count==5,"Mesh and atlas counts")
    await key(KEY_M)
    check(model.show_albedo,"Albedo mode")
    for mat in model.gains:
        check(not mat.vertex_color_use_as_albedo and mat.albedo_color==Color.WHITE,"Disable preview shading")
    await key(KEY_M)
    check(not model.show_albedo,"Restore preview shading")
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
    # Check all transitions out of skirt-only mode, including the inherited keys.
    for hotkey in [KEY_H,KEY_C,KEY_F,KEY_R,KEY_G,KEY_K]:
        await key(KEY_K)
        check(model.skirt.is_visible_in_tree() and not model.a_tail.is_visible_in_tree(),"Only skirt")
        await key(hotkey)
        check(model.a_tail.is_visible_in_tree(),"Show character again")
    for pose in ["A","B","coat","boots","skirt","hand","crest","curls","open","half","shut"]:
        match pose:
            "B": await key(KEY_SPACE)
            "coat":
                await key(KEY_SPACE)
                await key(KEY_D)
            "boots": await key(KEY_J)
            "skirt": await key(KEY_K)
            "hand": await key(KEY_G)
            "crest": await key(KEY_H)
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
            print("P6 ",pose," meshes=",active," triangles=",triangles)
            check(active==all.size()-3,"Active mesh count")
        elif pose=="hand":
            size_y=Vector2(.55,373.*model.UNIT-1.5625)
        elif pose in ["crest","curls"]:
            size_y=Vector2(2.5,.60 if pose=="crest" else -.13)
        elif pose in ["coat","boots","skirt"]:
            size_y={"coat":Vector2(1.91,-.718),"boots":Vector2(1.15,-1.17),"skirt":Vector2(1.40,-.74)}[pose]
        for part in all:
            var expected := part.get_parent().name=="InnerSkirt" if pose=="skirt" else part.get_parent().name!=("BodyTail_A" if pose=="B" else "BodyTail_B")
            check(part.is_visible_in_tree()==expected,"Visibility "+part.name+" in "+pose)
        check(size_y.is_equal_approx(Vector2(model.camera.size,model.camera.position.y)),"Camera "+pose)
        for angle in range(0,360,15):
            if not draft or angle%45==0:
                await capture(pose,angle)
    await key(KEY_R)
    check(model.eye_state==0 and not model.detail and model.a_tail.visible and
        model.pivot.rotation.is_zero_approx() and is_equal_approx(model.camera.size,4.),"Reset")
    check(count==(88 if draft else 264),"Capture count")
    print("P6_REVIEW_FAILED" if failed else "P6_REVIEW_OK"," frames=",count)
    get_tree().quit(1 if failed else 0)
