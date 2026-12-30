extends "res://scripts/p16d_review.gd"

const Trial=preload("res://scripts/p18_trial.gd")

func _ready() -> void:
    mode_d=args_d[2]
    output=ProjectSettings.globalize_path("res://../evidence/P18/"+args_d[1])
    if mode_d!="restore" and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK):
        get_tree().quit(2)
        return
    win=get_window()
    popup=model.menu
    n=model.traverse
    probe_id=model.picker
    r=model.reactions
    await get_tree().create_timer(.8).timeout
    model.set_process(false)
    model.replay_usec=1000000
    print("P18 ",mode_d," area ",model.body.area," dpi ",model.dpi," MSAA ",win.msaa_3d)
    if mode_d=="restore":
        check(n.auto_window and n.auto_climb and n.mode==D.Mode.FREE and model.special and model.secondary==3,"Reload P18 settings")
    else:
        check(not n.auto_window and not n.auto_climb and model.expression==6 and model.special and model.b_tail.visible and model.secondary==2,"Migrate P16D")
        model.set_tail(false)
        model.set_expression(0)
        model._turn_view(0.)
        n.roam.zone=0
        n.roam.replay=Vector2(-100.,-100.)
        if mode_d!="preview": n.set_mode(model,D.Mode.FREE)
        await settle()
        match mode_d:
            "initial": await controls()
            "preview": await preview()
            "perf": await performance()
    finish_fixture()
    print("P18_VIEW_FAILED" if failed else "P18_VIEW_OK"," gap=",max_gap," frames=",visuals," shifts=",n.follow_count," lost=",n.falls," scans=",n.windows.scans," samples=",n.windows.queries)
    model.shutdown()

func controls() -> void:
    await open_menu()
    await tab(2)
    await shot("settings",popup)
    for value in [0,1,2,3]:
        await pick("secondary",value,"levels" if value==2 else "")
        check(model.secondary==value and popup.options.secondary.selected==value,"Strength "+str(value))
        tick_for(.3)
        check(absf(model.dynamics.gain-model.Dynamics.GAIN[value])<.001,"Smooth strength")
        check(model.body.strength==1 and model.special,"Independent settings")
    await super_press("close")
    if failed: return
    set_here(Vector2(1300.,1080.))
    await settle()
    model.audit=true
    down_at=Vector2(320,320)
    button_event(true,down_at)
    var angle:=0.
    var writes:int=model.preferences.writes
    for f in 70:
        var dir:=1 if f<19 or f>=53 else -1
        drag_by(Vector2i(dir*12,0))
        model._process(1./60.)
        var link=model.dynamics.links[1]
        angle=maxf(angle,absf(link.angle.z))
        await sample_frame()
        if f in [17,46]: await shot("drag"+str(f),win)
    check(model.dragging and angle>.20 and model.preferences.writes==writes,"Moving drag without writes")
    check(not model.armed and r.times==0,"Dragging disarms taps")
    win.focus_exited.emit()
    check(not model.dragging and not model.body.running,"Lost focus")
    model.audit=false
    tick_for(1.65)
    print("P18 settings, motion, focus release OK. Drag response ",angle)
    if not failed: await super()

func preview() -> void:
    var trial:=Trial.new()
    # Only the A/B video uses a frozen starting support. Otherwise the
    # changing rendered silhouette can alter the P14 flight path between
    # takes. The interactive and performance tests keep live contours.
    check(model.mask!=null and model.silhouette.has_area(),"Measured neutral contour")
    RenderingServer.frame_post_draw.disconnect(model._cache_alpha)
    print("Paired capture uses a shared neutral contour ",model.silhouette)
    var meta:=[]
    var edge:int=win.size.x
    var ids:=[1,3,9,13,17]
    for k in Trial.CASES.size():
        var pairs:=[]
        for level in [0,2]:
            trial.begin(model,k,level)
            await settle()
            var frames:=[]
            for f in Trial.LENGTH[k]:
                trial.advance(f)
                if f%3: continue
                await RenderingServer.frame_post_draw
                var im:=win.get_texture().get_image()
                var bounds:=im.get_used_rect()
                check(bounds.has_area() and Rect2i(Vector2i.ONE,win.size-Vector2i.ONE*2).encloses(bounds),"Clip "+str(bounds))
                var name:="%s_%d_%03d.webp"%[Trial.CASES[k],level,frames.size()]
                check(im.save_webp(output.path_join(name),true,.94)==OK,"Capture "+name)
                var sample:=[name,model.body.position.x,model.body.position.y,model.pivot.rotation_degrees.y]
                for j in ids:
                    var l=model.dynamics.links[j]
                    var deg:=0.
                    if model.dynamics.applied:
                        var q:Quaternion=l.original.inverse()*l.posed
                        deg=rad_to_deg(2.*atan2(Vector3(q.x,q.y,q.z).length(),absf(q.w)))
                    sample.append(deg)
                frames.append(sample)
                visuals+=1
                if failed: return
            pairs.append(frames)
        var drift:=0.
        for j in pairs[0].size():
            var a=pairs[0][j]
            var b=pairs[1][j]
            drift=maxf(drift,Vector3(a[1]-b[1],a[2]-b[2],a[3]-b[3]).length())
        print("Paired ",Trial.CASES[k]," frames ",pairs[0].size()," max root difference ",drift)
        check(drift<.1,"Comparable input")
        meta.append({"id":Trial.CASES[k],"b":Trial.RESTING[k],"frames":pairs})
    var data:=FileAccess.open(output.path_join("frames.js"),FileAccess.WRITE)
    data.store_string("const capture="+JSON.stringify({"fps":20,"edge":edge,"clips":meta})+";\n")
    data.close()
