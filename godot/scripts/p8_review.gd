extends "res://scripts/p3_review.gd"

func capture(label: String, angle: int) -> void:
    model.show_angle(angle)
    await settle()
    var frame := get_window().get_texture().get_image()
    var rect := frame.get_used_rect()
    var name := "godot_%s_%03d" % [label,angle]
    check(frame.get_size() == Vector2i(640,640), "Size " + name)
    if not model.detail and model.pose_index==0:
        check(rect.size.y>=499 and rect.size.y<=504 and rect.position.x>0 and rect.end.x<640, "Bounds " + name)
        check(frame.get_pixel(0,0).a == 0 and frame.get_pixel(320,320).a > .9, "Alpha " + name)
    check(model.mask != null and model.mask.get_used_rect()==rect, "Mask " + name)
    check(frame.save_png(output.path_join(name+".png"))==OK,"Save " + name)
    count += 1
    print(name, " ", rect)
    var native_angles := [0,90] if model.detail else [0,90,180]
    if "--native-sync" in OS.get_cmdline_user_args() and angle in native_angles and label in ["A","B","coat","boots","skirt","hand","crest","curls","open","half","shut"]:
        var ack := output.path_join("win_%s_%03d.log" % [label,angle])
        var start := Time.get_ticks_msec()
        while not FileAccess.file_exists(ack) and Time.get_ticks_msec()-start<5000:
            await get_tree().create_timer(.04).timeout
        check(FileAccess.file_exists(ack), "Native timeout " + name)

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var idx := args.find("--p8-review") + 1
    if DisplayServer.get_name()=="headless" or idx>=args.size() or not args[idx].is_valid_identifier():
        push_error("Use a fresh P8 run name and Windows renderer")
        get_tree().quit(2)
        return
    output=ProjectSettings.globalize_path("res://../evidence/P8/" + args[idx])
    if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Choose a fresh P8 review folder")
        get_tree().quit(2)
        return
    await get_tree().create_timer(.6).timeout
    var win := get_window()
    check(win.transparent and win.transparent_bg and win.borderless,"Window flags")
    check(win.msaa_3d==Viewport.MSAA_4X,"MSAA")
    check(model.a_tail.visible and not model.b_tail.visible and not model.detail and model.eye_state==0,"Defaults")
    var all := model.find_children("*","MeshInstance3D",true,false)
    print("P8 GLB ",all.size()," meshes, ",model.eyelids.size()," lid meshes")
    check(model.eyelids.size()==14 and model.painted_parts==96 and model.garment_parts==111,"Missing lids, hair or garments")
    check(all.size()==253 and model.sheet_count==5,"Mesh and atlas counts")
    check(model.styled and model.lines_on and not model.reversed_key,"P8 defaults")
    check(model.bindings.size()==253 and model.surfaces.size()==33,"Shader assignments")
    check(is_equal_approx(model.outline_width,1.1),"Outline adjustment")
    check(model.rig.get_bone_count()==37 and model.face_parts.size()==39,"Skeleton and morph sets")
    for part in all:
        check(part.skin!=null and part.get_node(part.skeleton)==model.rig,"Unbound "+part.name)
        check(part.material_override is ShaderMaterial, "No shader on "+part.name)
    await key(KEY_M)
    check(model.show_albedo,"Albedo mode")
    for mat in model.gains:
        check(not mat.vertex_color_use_as_albedo and mat.albedo_color==Color.WHITE,"Disable preview shading")
    await key(KEY_M)
    check(not model.show_albedo,"Restore preview shading")
    for part in all:
        if part.get_parent().name=="FaceFeatures" or part.name=="CheekVolume":
            var mat := part.mesh.surface_get_material(0) as StandardMaterial3D
            check(mat != null and mat.vertex_color_use_as_albedo, "Face colors " + part.name)
    # Compare effects in the same viewport with identical framing.
    for hotkey in [KEY_V,KEY_O,KEY_L]:
        var prior := get_window().get_texture().get_image().get_data()
        await key(hotkey)
        check(prior != get_window().get_texture().get_image().get_data(),"No visible response for " + OS.get_keycode_string(hotkey))
        await key(hotkey)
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
            print("P8 ",pose," meshes=",active," triangles=",triangles)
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
            if (not draft and pose in ["A","B"]) or angle%45==0:
                await capture(pose,angle)
    await key(KEY_R)
    if not draft:
        await key(KEY_Q)
        check(model.expression==7,"Expression backwards")
        await key(KEY_E)
        check(model.expression==0,"Expression forwards")
        for i in 8:
            await key(KEY_F1+i)
            check(model.expression==i,"Mood selection")
            var mood: String = model.MOODS[i]
            check(model.pieces["Smile"].get_blend_shape_count()==7,"Mouth targets")
            if i>0:
                var mouth: MeshInstance3D = model.pieces["Smile"]
                check(mouth.get_blend_shape_value(mouth.find_blend_shape_by_name(mood))==1.,"Mouth "+mood)
            for a in range(0,360,45):
                await capture("body_"+mood,a)
            await key(KEY_F)
            for a in range(0,360,45):
                await capture(mood,a)
            await key(KEY_B)
            await key(KEY_B)
            for lid in model.eyelids:
                check(lid.get_blend_shape_value(lid.find_blend_shape_by_name("Shut"))==1.,"Shut "+mood)
            check(model.expression==i,"Blink lost expression")
            await key(KEY_B)
            await key(KEY_F)
        await key(KEY_R)
        await key(KEY_F)
        for pos in ["left","right","up","down"]:
            await key(KEY_Y)
            for a in range(0,360,45):
                await capture("look_"+pos,a)
        await key(KEY_R)
        for i in [1,2,3]:
            await key(KEY_N)
            check(model.pose_index==i,"Pose cycle")
            for tail in ["A","B"]:
                for a in range(0,360,45):
                    await capture(model.POSES[i]+"_"+tail,a)
                await key(KEY_SPACE)
        await key(KEY_R)
        check(model.pose_index==0 and model.expression==0 and model.gaze==Vector2.ZERO,"P8 reset")
    check(model.styled and model.lines_on and not model.reversed_key,"Restored style")
    check(model.eye_state==0 and not model.detail and model.a_tail.visible and
        model.pivot.rotation.is_zero_approx() and is_equal_approx(model.camera.size,4.),"Reset")
    check(count==(88 if draft else 328),"Capture count")
    print("P8_REVIEW_FAILED" if failed else "P8_REVIEW_OK"," frames=",count)
    get_tree().quit(1 if failed else 0)
