extends "res://scripts/p17_review.gd"
const D=preload("res://scripts/p16d_activity.gd")
const P=D.Part
const J=D.Job
var app:={}
var token:=""
var box:=Rect2i()
var first:=Rect2i()
var args_d:=OS.get_cmdline_user_args()
var rows: Array=[]
var clips: Array=[]
var tag:=""
var mode_d:=""
var max_gap:=0.
var visuals:=0

func _ready() -> void:
    mode_d=args_d[2]
    output=ProjectSettings.globalize_path("res://../evidence/P16D/"+args_d[1])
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
    print("P16D ",mode_d," area ",model.body.area," dpi ",model.dpi," MSAA ",win.msaa_3d)
    if mode_d=="restore":
        check(n.auto_window and n.auto_climb and n.mode==D.Mode.FREE and model.special,"Reload P16D settings")
    else:
        check(not n.auto_window and not n.auto_climb and model.expression==6 and model.special and model.b_tail.visible,"Migrate P17")
        model.set_tail(false)
        model.set_expression(0)
        model._turn_view(0.)
        n.roam.zone=0
        n.roam.replay=Vector2(-100.,-100.)
        n.set_mode(model,D.Mode.FREE)
        await settle()
        match mode_d:
            "initial": await controls()
            "preview": await preview()
            "perf": await performance()
    finish_fixture()
    print("P16D_VIEW_FAILED" if failed else "P16D_VIEW_OK"," gap=",max_gap," frames=",visuals," shifts=",n.follow_count," lost=",n.falls," scans=",n.windows.scans," samples=",n.windows.queries)
    model.shutdown()

func make_fixture() -> void:
    var work:Rect2i=model.body.area
    first=Rect2i(work.position+Vector2i(work.size.x/2-414,maxi(570,roundi(work.size.y*.56))),Vector2i(828,mini(362,roundi(work.size.y*.32))))
    box=first
    var exe:String=args_d[3]
    if exe.get_file()!="P16DTestWindow.exe" or not exe.get_base_dir().get_file().begins_with("PetP16D_"):
        check(false,"Fixture path")
        return
    app=OS.execute_with_pipe(exe,[str(box.position.x),str(box.position.y),str(box.size.x),str(box.size.y)],false)
    check(not app.is_empty(),"Test application started")
    if app.is_empty(): return
    var time:=Time.get_ticks_msec()
    while Time.get_ticks_msec()-time<3500:
        await get_tree().process_frame
        var reply:PackedByteArray=app.stdio.get_buffer(1024)
        if reply.size():
            var words:=reply.get_string_from_ascii().strip_edges().split(" ")
            token=words[0]+"."+str(app.pid)+"."
            print("Fixture ready bounds ",box," foreground=",words[5])
            check(words[5]=="0","Fixture nonactivating")
            return
    check(false,"Fixture handshake")

func signal_app(cmd: String) -> void:
    app.stdio.store_buffer((cmd+"\n").to_ascii_buffer())

func shift_app(delta: Vector2i) -> void:
    box.position=first.position+delta
    signal_app("M %d %d %d %d"%[box.position.x,box.position.y,box.size.x,box.size.y])

func finish_fixture() -> void:
    if not app.is_empty():
        signal_app("Q")
        app.stdio.close()
        app.clear()
    box=Rect2i()

func set_here(point: Vector2) -> void:
    model.surface_refresh()
    model.body.stop(point-n.surface.anchor)
    model.body.constrain()
    model._place()
    n.previous=model.body.position
    n.roam.replay=Vector2(-100.,-100.)
    n.cooldown=0.
    model._turn_view(0.)

func on_window() -> bool:
    return not n.anchor.is_empty() and n.anchor.key.begins_with(token)

func sample_frame() -> void:
    await RenderingServer.frame_post_draw
    visuals+=1
    if n.attached():
        var gap:=absf(win.position.y+n.surface.contact_y-n.anchor.rect.position.y)
        max_gap=maxf(max_gap,gap)
        check(gap<=2.,"Visible support gap "+str(gap))
    if mode_d!="preview" or tag=="": return
    var img:=win.get_texture().get_image()
    var extent:=img.get_used_rect()
    check(extent.has_area() and extent.position.y>0 and extent.end.y<win.size.y,"Capture bounds")
    if n.part==P.CLIMB:
        var actual:=Rect2i(extent.position+win.position,extent.size)
        check(model.body.area.grow(2).encloses(actual),"Wall clipping "+str(actual))
    var key:="%s_%03d.png"%[tag,rows.size()]
    check(img.save_png(output.path_join(key))==OK,"Frame")
    # Keep the commanded fixture point and the actual geometry last read
    # from DWM separately so the replay can display the observed surface.
    var observed:Rect2i=n.anchor.rect if on_window() and box.has_area() else box
    rows.append([key,win.position.x,win.position.y,observed.position.x,observed.position.y,observed.size.x,observed.size.y,n.label(),box.position.x,box.position.y])

func wait_part(id: int,seconds:=28.) -> void:
    var hz:=15 if mode_d=="preview" else 30
    for i in ceili(seconds*hz):
        if n.part==id and (id!=P.OFF or not n.active()): return
        if failed: return
        model._process(1./hz)
        await sample_frame()
    check(false,"Expected "+D.STATES[id]+" actual "+n.label()+" status "+n.status+" phase "+str(n.stage))

func visit(id: int) -> bool:
    check(n.begin_job(model,id),"Request "+str(id))
    await wait_part(P.SWIM,6.)
    if id>=J.WALK: check(on_window(),"Expected our test application. "+n.status)
    return not failed

func launch_from_menu(id: int) -> void:
    await open_menu()
    await tab(1)
    await pick("expedition",id,"targets")
    await super_press("go_edge")
    await wait_part(P.SWIM,6.)
    check(not popup.visible and n.job==id and on_window(),"Start from menu "+n.status)

func controls() -> void:
    await open_menu()
    await tab(1)
    await super_press("autonomy")
    await super_press("auto_climb")
    await super_press("auto_window")
    check(n.auto_climb and n.auto_window and model.brain.enabled,"Both switches")
    await shot("activity",popup)
    await super_press("close")
    model.brain.enabled=false
    await make_fixture()
    if failed: return
    set_here(Vector2(box.position.x+120,box.position.y+170))
    await settle()
    await launch_from_menu(J.WALK)
    if failed: return
    print("Matched native window ",n.anchor.rect," expected ",box)
    check(n.anchor.rect==box,"DWM bounds")
    await wait_part(P.WALK)
    if failed: return
    var pid:int=n.windows.pipe.pid
    var changes:=0
    var writes:int=model.preferences.writes
    for i in 106:
        if i in [16,35,54,72]:
            shift_app(Vector2i(2*i,-i))
            changes+=1
        model._process(1./30.)
        await sample_frame()
        if i==63: await shot("walking",win)
    check(n.follow_count==changes and n.anchor.rect==box,"Follow walking window")
    check(model.preferences.writes==writes,"No saves during travel")
    print("Walking shifts ",n.follow_count," support ",n.surface.point(model)," top ",box.position.y," saves ",model.preferences.writes-writes)
    # Shorten the path under a planted foot. The visible portion still
    # supports the pet but no longer contains the original destination.
    var old_goal:float=n.target.x
    box.size.x=ceili(n.surface.point(model).x-box.position.x+win.size.x*.121+24.)
    shift_app(box.position-first.position)
    await wait_part(P.STAY)
    if failed: return
    check(n.surface.point(model).x<old_goal-10. and n.anchor.rect.size==box.size,"Resize shortens route")
    print("Resized support before goal ",old_goal," stopped ",n.surface.point(model).x)
    check(absf(model.pivot.rotation.y)<.002,"Face front after ledge walk")
    await key(KEY_P)
    var frozen:=win.position
    var fixed:float=n.age
    shift_app(Vector2i(168,-66))
    tick_for(.80)
    check(win.position==frozen and n.age==fixed,"Freeze")
    await key(KEY_P)
    for i in 22:
        model._process(1./30.)
        await sample_frame()
    check(n.anchor.rect==box,"Recheck after pause")
    signal_app("Z")
    await wait_part(P.FALL,3.)
    if failed: return
    await wait_part(P.OFF,7.)
    await settle()
    check(model.body.grounded and absi(contact_distance())<=3 and model.body.mode==0,"Minimize fall")
    check(not OS.is_process_running(pid),"Observer exits")
    print("Minimize landed gap ",contact_distance()," watcher closed ",not OS.is_process_running(pid))
    finish_fixture()
    await make_fixture()
    set_here(Vector2(box.position.x+124,box.position.y+160))
    if not await visit(J.SIT): return
    await wait_part(P.STAY)
    if failed: return
    await shot("seat",win)
    check(model.current_clip==Clip.SIT,"Seated on ledge")
    shift_app(Vector2i(-124,79))
    for i in 20:
        model._process(1./30.)
        await sample_frame()
    check(n.anchor.rect==box and n.attached(),"Seated follows")
    await open_menu()
    var held:=win.position
    shift_app(Vector2i(-141,55))
    tick_for(.6)
    check(win.position==held,"Menu freeze")
    await super_press("close")
    for i in 20:
        model._process(1./30.)
        await sample_frame()
    check(n.attached() and n.anchor.rect==box,"Rechecked visible support")
    await open_menu()
    await super_press("sleep")
    tick_for(4.)
    check(model.current_clip==Clip.SLEEP and n.attached(),"Nap on window")
    model.brain.sleepiness=70.
    tick_for(3.)
    check(model.brain.sleepiness<69. and n.attached(),"Seated nap recovers")
    await shot("nap",win)
    await open_menu()
    await super_press("pat")
    tick_for(.33)
    check(model.current_clip==Clip.SIT and n.attached(),"Pat wakes without leaving the window")
    print("Window nap tiredness 70 -> ",model.brain.sleepiness," pat kept support")
    finish_fixture()
    await wait_part(P.FALL,3.)
    if failed: return
    for i in 8:
        model._process(1./60.)
        await sample_frame()
    await shot("fall",win)
    await wait_part(P.OFF,7.)
    await settle()
    print("Closed application landed, contact ",contact_distance()," trigger count ",n.falls)
    check(model.body.grounded and n.falls==2 and absi(contact_distance())<=3,"Close fall")
    if failed: return
    for j in [J.LEFT,J.RIGHT]:
        var right:bool=j==J.RIGHT
        var edge:float=model.body.area.end.x if right else model.body.area.position.x
        model.set_tail(right)
        set_here(Vector2(edge+(-380. if right else 380.),n.surface.floor_y))
        if not await visit(j): return
        await wait_part(P.CLIMB)
        if failed: return
        for i in 48:
            model._process(1./30.)
            await sample_frame()
        await shot("right" if right else "left",win)
        var bounds:Rect2i=model.silhouette
        bounds.position+=win.position
        print("Wall ",j," visible ",bounds," yaw ",model.pivot.rotation_degrees.y)
        check(model.body.area.encloses(bounds),"Climb within work area")
        if right:
            model.audit=true
            down_at=Vector2(320,320)
            button_event(true,down_at)
            drag_by(Vector2i(-70,33))
            check(model.dragging and not n.active() and not n.drop_later,"Drag interrupts climb")
            drag_by(Vector2i.ZERO,140000)
            button_event(false,down_at)
            model.audit=false
            tick_for(1.)
            check(n.climb.weight<=0. and not model.armed,"No old climb or special")
        else:
            await wait_part(P.OFF)
            check(absf(model.pivot.rotation.y)<.002,"Climb returns front")
    model.set_tail(false)
    set_here(Vector2(1280.,1050.))
    tick_for(1.)
    await settle()
    await touch(Z.SPOUT)
    await ready_fx()
    tick_for(.27)
    await touch(Z.SPOUT,Vector2.ZERO,2)
    tick_for(.28)
    check(r.face_name=="Surprise" and model.splash.visible,"P17 spout")
    tick_for(2.)
    await touch(Z.TAIL,await tail_point())
    tick_for(.26)
    await touch(Z.TAIL,await tail_point(),2)
    tick_for(.25)
    check(r.face_name=="Puff","P17 tail")
    tick_for(2.)
    print("P17 depth selection, two spouts, tail and face OK")
    model.brain.enabled=true
    model._save()
    print("D01-D05 menu, pause, travel, front, drag and fall checks complete")

func record(id: int) -> void:
    tag=["left","right","walk","seat"][id]
    var width:float=model.body.area.size.x
    var x:=width-392. if id==J.RIGHT else 392.
    var y:float=n.surface.floor_y
    if id>J.RIGHT:
        await make_fixture()
        x=box.position.x+95
        y=box.position.y+280
    model.set_tail(id==J.RIGHT or id==J.SIT)
    set_here(Vector2(x,y))
    await settle()
    rows=[]
    if not await visit(id): return
    if id>J.RIGHT:
        await wait_part(P.WALK if id==J.WALK else P.STAY)
        if failed: return
        for i in 45:
            if i>=5 and i<33:
                var t:=smoothstep(5.,32.,i)
                shift_app(Vector2i(roundi(t*218.),roundi(-98.*sin(PI*t*.7))))
            model._process(1./15.)
            await sample_frame()
        if id==J.WALK: await wait_part(P.STAY)
        if failed: return
        for i in 12:
            model._process(1./15.)
            await sample_frame()
        finish_fixture()
    await wait_part(P.OFF)
    for i in 9:
        model._process(1./15.)
        await sample_frame()
    print("Clip ",tag," frames=",rows.size())
    clips.append({"id":tag,"frames":rows})
    tag=""

func preview() -> void:
    for id in 4:
        await record(id)
        if failed: return
    var file:=FileAccess.open(output.path_join("frames.js"),FileAccess.WRITE)
    file.store_string("const replay="+JSON.stringify({"fps":15,"width":model.body.area.size.x,"height":model.body.area.size.y,"edge":win.size.x,"clips":clips})+";\n")
    file.close()

func performance() -> void:
    await make_fixture()
    set_here(Vector2(box.position.x+110,box.position.y+140))
    if not await visit(J.SIT): return
    await wait_part(P.STAY)
    if failed: return
    n.hold_time=30.
    model.set_process(true)
    for moving in [false,true]:
        var start:=Time.get_ticks_usec()
        var elapsed:=0.
        var frames:=0
        var reads:int=model.reads
        var scans:int=n.windows.scans
        var queries:int=n.windows.queries
        var changes:int=n.follow_count
        var writes:int=model.preferences.writes
        var max_dt:=0.
        var peak_lag:=0.
        var before:=Vector2i.ZERO
        while elapsed<6.:
            await get_tree().process_frame
            var time:float=(Time.get_ticks_usec()-start)*.000001
            max_dt=maxf(max_dt,time-elapsed)
            elapsed=time
            frames+=1
            if moving:
                var delta:=Vector2i(roundi(140.*sin(elapsed*1.12)),roundi(-77.*sin(elapsed*.95)))
                if delta!=before:
                    shift_app(delta)
                    before=delta
                app.stdio.get_buffer(4096)
            if not n.attached():
                check(false,"Follow interrupted")
                return
            peak_lag=maxf(peak_lag,Vector2(box.position-n.anchor.rect.position).length())
        var scans_hz:float=(n.windows.scans-scans)/elapsed
        var sample_hz:float=(n.windows.queries-queries)/elapsed
        print("Perf moving=",moving," fps=",frames/elapsed," max dt=",max_dt," outline/sec=",(model.reads-reads)/elapsed," scans/sec=",scans_hz," single/sec=",sample_hz," shifts=",n.follow_count-changes," writes=",model.preferences.writes-writes," max lag px=",peak_lag)
        check(scans_hz<3.6 and sample_hz<63. and model.preferences.writes==writes,"Bounded poll/save")
        if moving: check(n.follow_count-changes>50 and peak_lag<80.,"Responsive")
    model.set_process(false)
    finish_fixture()
    await wait_part(P.OFF)
