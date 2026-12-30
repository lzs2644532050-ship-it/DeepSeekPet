extends "res://scripts/p16_review.gd"

const Picker=preload("res://scripts/p17_pick.gd")
const Z=Picker.Zone
var probe_id
var r


func _ready() -> void:
    var args:=OS.get_cmdline_user_args()
    var mode:=args[2]
    output=ProjectSettings.globalize_path("res://../evidence/P17/"+args[1])
    if mode!="restore" and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK):
        get_tree().quit(2)
        return
    win=get_window()
    popup=model.menu
    n=model.nav
    probe_id=model.picker
    r=model.reactions
    await get_tree().create_timer(.62).timeout
    model.set_process(false)
    model.replay_usec=1000000
    print("Mode ",mode," screen ",model.body.area," size ",win.size," dpi ",model.dpi)
    if mode=="restore":
        check(not model.special and model.expression==3,"P17 reload")
    else:
        check(model.special and model.expression==6 and model.b_tail.visible and not model.brain.enabled,"Upgrade P16")
        model.set_expression(0)
        model.set_tail(false)
        model.brain.auto_sleep=false
        model._turn_view(0.)
        await settle()
        match mode:
            "perf": await performance()
            "preview": await record_clips()
            _:
                await quick_check()
                await trial()
                if mode=="initial":
                    await matrix()
                    await input_checks()
    print("P17_TEST_FAILED" if failed else "P17_TEST_OK"," reads=",probe_id.reads," reactions=",r.times," chains=",r.chains)
    model.shutdown()

func id_image(tag: String) -> Image:
    probe_id.expose(model,Vector2(win.size)*.5,win.size.y)
    await RenderingServer.frame_post_draw
    var img:Image=probe_id.get_texture().get_image()
    if tag!="":
        img.save_png(output.path_join(tag+"_id.png"))
        await shot(tag,win)
    return img

func quick_check() -> void:
    var image:=await id_image("front")
    var seen:={}
    for y in range(0,image.get_height(),3):
        for x in range(0,image.get_width(),3):
            var k:=Picker.decode(image.get_pixel(x,y))
            seen[k]=seen.get(k,0)+1
    print("Parts ",seen)
    for xy in [Vector2(328,88),Vector2(320,120),Vector2(320,274),Vector2(320,434),Vector2(392,197),Vector2(198,346),Vector2(5,5)]:
        var actual:int=await probe_id.pick(model,xy)
        print("Point ",xy," full ",image.get_pixelv(xy)," view ",actual)
        check(actual==Picker.decode(image.get_pixelv(xy)),"ID "+str(xy))
    check(seen.size()==11,"All areas including background")
    await open_menu()
    await tab(2)
    await shot("settings",popup)
    await press("close")

# Reference points for the 640 px test fixture only. Production uses mesh depth.
const ANCHORS:=[Vector2.ZERO,Vector2(342,89),Vector2(320,139),Vector2(180,218),Vector2(460,218),
    Vector2(395,198),Vector2(196,347),Vector2(443,347),Vector2(320,272),Vector2(320,426),Vector2(497,424)]

func touch(id: int,point:=Vector2.ZERO,result:=1) -> void:
    if point==Vector2.ZERO: point=ANCHORS[id]
    var reads:int=probe_id.reads
    model.audit=true
    button_event(true,point)
    check(model.gesture==MOUSE_BUTTON_LEFT,"Down "+str(id))
    button_event(false,point)
    model.audit=false
    await settle()
    print("Touch ",point," expected ",id," got ",model.last_zone," response ",model.last_result)
    check(probe_id.reads==reads+1 and model.last_zone==id and model.last_result==result,"Click "+str(id))

func ready_fx() -> void:
    if not model.splash:
        check(false,"FX missing")
        return
    for i in 80:
        if model.splash.ready_for_input: break
        await get_tree().process_frame
        model.splash.advance(model,0.)
    check(model.splash.ready_for_input,"Nonblocking viewport")

func take_frame() -> Image:
    var img:=Image.create(640,800,false,Image.FORMAT_RGBA8)
    img.blit_rect(win.get_texture().get_image(),Rect2i(0,0,640,640),Vector2i(0,160))
    var fx=model.splash
    if fx and fx.visible and fx.ready_for_input and fx.count>0:
        var layer:Image=await fx.review_image()
        check(layer!=null,"Native bitmap packet")
        if not layer: return img
        img.blend_rect(layer,Rect2i(Vector2i.ZERO,layer.get_size()),fx.position-win.position+Vector2i(0,160))
    return img

func fx_shot(tag: String) -> void:
    await settle()
    var img:=await take_frame()
    check(img.save_png(output.path_join(tag+".png"))==OK,"Capture "+tag)

func trial() -> void:
    await touch(Z.SPOUT)
    await ready_fx()
    if failed: return
    tick_for(.28)
    await fx_shot("fountain")
    await touch(Z.SPOUT,Vector2.ZERO,2)
    tick_for(.32)
    check(r.face_name=="Surprise" and r.face_mix>.95,"Surprise")
    await fx_shot("burst")
    if OS.get_cmdline_user_args()[2]=="initial": await native_water()
    for id in [Z.FIN_L,Z.FIN_R,Z.CHARM,Z.POM_L,Z.POM_R,Z.TAIL,Z.BODY,Z.HEAD,Z.HOOD]:
        tick_for(3.)
        await settle()
        await touch(id,await tail_point() if id==Z.TAIL else Vector2.ZERO)
        if id==Z.CHARM: await ready_fx()
        tick_for(.12 if id!=Z.TAIL else .41)
        await fx_shot("touch_"+str(id))
        if id==Z.TAIL:
            await touch(id,await tail_point(),2)
            tick_for(.34)
            await fx_shot("puff")
        if id==Z.CHARM:
            tick_for(.3)
            await fx_shot("pearl")
    tick_for(3.)
    model._menu_command("sleep")
    tick_for(4.)
    model.dream_in=.01
    tick_for(.03)
    await ready_fx()
    tick_for(.82)
    await fx_shot("dream")
    print("FX count ",model.splash.emitted," peak ",model.splash.peak," launches ",model.splash.launches)
    model._menu_command("sleep")
    tick_for(4.)
    if OS.get_cmdline_user_args()[2]=="initial":
        await open_menu()
        await press("step_seat")
        tick_for(2.)
        await open_menu()
        await press("sleep")
        tick_for(4.)
        var count:int=model.splash.bursts
        var wait:float=model.dream_in
        check(model.current_clip==Clip.SLEEP and wait>0. and wait<=9.,"Seated dream timer")
        tick_for(wait+.8)
        check(model.splash.bursts==count+1 and model.splash.visible and model.dream_in>6.,"Automatic seated dream")
        await fx_shot("seated_dream")
        model._menu_command("sleep")
        tick_for(5.)
        model.play_stage(Clip.UP)
        tick_for(3.)
        print("Seated dream timer ",wait," seconds remaining before emission, wake and stand clip ",model.current_clip)

func tail_point() -> Vector2:
    # Follow the actual animated fluke centre, not a stale screen coordinate.
    var label:="RestingFlukeHigh" if model.b_tail.visible else "RisingFlukeLong"
    var bone:int=model.joints["TailB3" if model.b_tail.visible else "TailA3"]
    var tr:Transform3D=model.rig.get_bone_global_pose(bone)*model.rig.get_bone_global_rest(bone).affine_inverse()
    var pos:Vector2=model.camera.unproject_position(model.rig.to_global(tr*model.pieces[label].mesh.get_aabb().get_center()))
    var img:=await id_image("")
    for radius in range(0,80,2):
        for d in 12:
            var at:=Vector2i(pos+Vector2.RIGHT.rotated(d*TAU/12)*radius)
            if Picker.decode(img.get_pixelv(at))==Z.TAIL and model._hit(at): return Vector2(at)
    check(false,"No exposed tail")
    return pos

func performance() -> void:
    model.set_process(true)
    for stage in ["idle","motion","burst","settle"]:
        var elapsed:=0.
        var worst:=0.
        var frames:=0
        var at:=Time.get_ticks_usec()
        var before:int=model.reads
        var start:int=probe_id.reads
        var mem:=OS.get_static_memory_usage()
        var next:=.1
        while elapsed<6.:
            await get_tree().process_frame
            var wall:float=(Time.get_ticks_usec()-at)/1000000.
            worst=maxf(worst,wall-elapsed)
            elapsed=wall
            frames+=1
            if stage=="motion" and elapsed>next:
                next=elapsed+.22
                r.accept(Z.SPOUT)
            if stage=="burst" and elapsed>next:
                next=elapsed+.22
                model.audit=true
                button_event(true,ANCHORS[1])
                button_event(false,ANCHORS[1])
                model.audit=false
        var delta:int=probe_id.reads-start
        print("Perf ",stage," wall=",elapsed,"s frames=",frames," fps=",frames/elapsed," max_dt=",worst," outline/sec=",(model.reads-before)/elapsed," 7x7 reads=",delta," memory=",mem," -> ",OS.get_static_memory_usage())
        if stage=="burst":
            check(delta>12 and model.splash and model.splash.peak<=24,"Burst pool")
            check((model.reads-before)/elapsed<=32.,"Outline cap")
            print("Particle peak ",model.splash.peak," emitted ",model.splash.emitted," launches ",model.splash.launches," mean ID copy us ",float(probe_id.total_us)/probe_id.reads)
        else: check(delta<=1,"No passive picking")
    check(model.splash and not model.splash.visible and model.splash.count==0,"FX retirement")
    model.set_process(false)

func native_water() -> void:
    var fx=model.splash
    check(fx.ready_for_input and fx.visible and fx.handle>0,"Transparent surface")
    await settle()
    var wake:Image=await fx.review_image()
    if not wake:
        check(false,"Native capture")
        return
    var dot:Dictionary={}
    for d in fx.pool:
        if d.life<=0. or d.age<=.05: continue
        var point:Vector2i=Vector2i(fx.centre(d,d.age/d.life))
        if fx.position.y+point.y<win.position.y-2 and wake.get_pixelv(point).a>.6:
            dot=d
            break
    check(not dot.is_empty(),"Droplet above original window")
    if dot.is_empty(): return
    var center:=Vector2i(fx.centre(dot,dot.age/dot.life))
    var at:Vector2i=fx.position+center
    check(wake.save_png(output.path_join("water.png"))==OK,"Save water layer")
    fx.hide()
    var tile:=Window.new()
    tile.hide()
    tile.force_native=true
    tile.borderless=true
    tile.unfocusable=true
    tile.always_on_top=true
    tile.size=Vector2i(42,42)
    tile.position=at-Vector2i(21,21)
    var bg:=ColorRect.new()
    bg.size=Vector2(42,42)
    bg.color=Color("211848")
    tile.add_child(bg)
    model.add_child(tile)
    tile.show()
    tile.position=at-Vector2i(21,21)
    for state in ["under","wake","unpinned"]:
        if state=="unpinned":
            tile.hide()
            win.always_on_top=false
            fx.paint()
            await get_tree().create_timer(.23).timeout
        if state=="wake":
            fx.visible=true
            fx.paint()
            await get_tree().create_timer(.23).timeout
        await settle()
        var handle:=DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE,tile.get_window_id())
        var file:=FileAccess.open(output.path_join(state+".ready"),FileAccess.WRITE)
        var layer:int=fx.handle if fx.visible else 0
        file.store_line("%d %d %d %d %d"%[at.x,at.y,handle,layer,fx.pipe.pid])
        file.close()
        var start:=Time.get_ticks_msec()
        var ack:=output.path_join(state+".ack")
        while not FileAccess.file_exists(ack) and Time.get_ticks_msec()-start<7000: await get_tree().process_frame
        check(FileAccess.file_exists(ack),state+" native result")
    tile.hide()
    tile.queue_free()
    win.always_on_top=true
    fx.paint()
    print("External water drop at ",at," alpha=",wake.get_pixelv(center).a," native checks recorded")

func matrix() -> void:
    var tests:=0
    var covered:={}
    var blocked:=0
    for tail_b in [false,true]:
        model.set_tail(tail_b)
        for edge in [224,640,1024]:
            model._resize(edge)
            for yaw in [0,45,90,135,180,225,270,315]:
                model._turn_view(deg_to_rad(yaw))
                tick_for(.12)
                await settle()
                var tag:=("B" if tail_b else "A")+"_"+str(edge)+"_"+str(yaw)
                var img:=await id_image(tag if edge==640 or yaw==45 else "")
                var visible:={}
                var pitch:=maxi(1,edge/166)
                for y in range(2,edge-2,pitch):
                    for x in range(2,edge-2,pitch):
                        var id:=Picker.decode(img.get_pixel(x,y))
                        if id==0 or visible.has(id): continue
                        if Picker.decode(img.get_pixel(x-2,y))!=id or Picker.decode(img.get_pixel(x+2,y))!=id: continue
                        if Picker.decode(img.get_pixel(x,y-2))!=id or Picker.decode(img.get_pixel(x,y+2))!=id: continue
                        visible[id]=Vector2(x,y)
                if yaw==0 and not tail_b: check(visible.size()==10,"All front regions "+tag)
                if yaw==180: check(not visible.has(Z.CHARM),"Charm occluded "+tag)
                if yaw in [0,45,315]:
                    # Render the tail in isolation and probe a pixel where a nearer
                    # surface hides it in the complete scene.
                    probe_id.expose(model,Vector2(win.size)*.5,edge)
                    for key in probe_id.mirrors:
                        if not model.pieces[key].get_parent().name.begins_with("BodyTail_"):
                            probe_id.mirrors[key].hide()
                    await RenderingServer.frame_post_draw
                    var only:Image=probe_id.get_texture().get_image()
                    var occluded:=Vector2i.ZERO
                    for y in range(edge/2,edge-2,2):
                        for x in range(2,edge-2,2):
                            if Picker.decode(only.get_pixel(x,y))!=Z.TAIL: continue
                            var id:=Picker.decode(img.get_pixel(x,y))
                            if id not in [Z.HEAD,Z.BODY]: continue
                            if Picker.decode(img.get_pixel(x,y+2))!=id or Picker.decode(img.get_pixel(x,y-2))!=id: continue
                            occluded=Vector2i(x,y)
                            break
                        if occluded!=Vector2i.ZERO: break
                    if occluded!=Vector2i.ZERO:
                        var part:int=await probe_id.pick(model,Vector2(occluded))
                        check(part in [Z.BODY,Z.HEAD],"Occlusion "+tag)
                        blocked+=1
                        if yaw==0 and edge==640:
                            only.save_png(output.path_join(tag+"_tail_only.png"))
                            print("Covered tail ",tag," ",occluded," foreground ",part)
                    else: check(yaw!=0,"Overlap expected "+tag)
                for id in visible:
                    var xy:Vector2=visible[id]
                    var actual:int=await probe_id.pick(model,xy)
                    check(actual==id,"Pixel "+tag+" "+str(xy)+" expected "+str(id)+" got "+str(actual))
                    check(model._hit(Vector2i(xy)),"Matches desktop alpha "+tag+" "+str(xy))
                    tests+=1
                    covered[id]=covered.get(id,0)+1
                print(tag," regions ",visible.keys())
    check(blocked>=6 and tests>235 and covered.size()==10,"View matrix")
    print("MATRIX 48 views, ",tests," visible targets, ",blocked," covered tail points. By ID ",covered)
    model._turn_view(0.)
    model._resize(640)
    model.set_tail(false)
    tick_for(.5)
    await settle()

func input_checks() -> void:
    var at:Vector2=ANCHORS[1]
    var before:int=probe_id.reads
    var times:int=r.times
    model.audit=true
    for kind in ["drag","focus","hold"]:
        model.replay_usec+=50000
        down_at=at
        button_event(true,at)
        check(model.armed,"Armed for "+kind)
        match kind:
            "drag":
                drag_by(Vector2i(21,-18))
                check(model.dragging and not model.armed,"Drag overrides spout")
                drag_by(Vector2i(-21,18))
                drag_by(Vector2i.ZERO,100000)
                button_event(false,at)
            "focus":
                win.focus_exited.emit()
                button_event(false,at)
            "hold":
                model.press_ms-=1000
                button_event(false,at)
        tick_for(2.)
        await settle()
        check(not model.armed and not r.running() and not model.splash.visible and model.gesture==MOUSE_BUTTON_NONE and probe_id.reads==before,"No hit from "+kind)
    model.audit=false
    for dx in [45.,-50.]:
        var ev:=InputEventMouseMotion.new()
        ev.position=Vector2(320+dx,181)
        ev.relative=Vector2(dx,0.)
        win.push_input(ev,true)
        check((model.motion.current()==Act.PAT)==(dx<0.),"Head stroke")
    check(probe_id.reads==before and r.times==times,"Stroke excluded")
    tick_for(3.)
    await settle()
    await touch(Z.FIN_L)
    await touch(Z.FIN_L,Vector2.ZERO,0)
    await touch(Z.FIN_R)
    tick_for(.1)
    check(r.elapsed.has(Z.FIN_L) and r.elapsed.has(Z.FIN_R),"Independent cool-down")
    await key(KEY_P)
    var fixed:float=r.clock
    tick_for(.5)
    check(r.clock==fixed,"Freeze reaction")
    await key(KEY_P)
    tick_for(2.)
    model.set_expression(3)
    await touch(Z.SPOUT)
    await ready_fx()
    tick_for(.28)
    await touch(Z.SPOUT,Vector2.ZERO,2)
    tick_for(.25)
    check(model.expression==3 and r.face_mix>.90,"Manual face preserved under reaction")
    await touch(Z.SPOUT,Vector2.ZERO,2)
    tick_for(.017)
    check(r.face_mix>.90,"Third tap holds expression")
    tick_for(2.)
    check(model.expression==3 and r.face_mix==0.,"Manual face restored")
    await open_menu()
    await tab(2)
    var pid:int=model.splash.pipe.pid
    await press("special")
    check(not model.special,"Switch off")
    await get_tree().create_timer(.3).timeout
    check(not OS.is_process_running(pid),"Native layer exits on disable")
    await shot("disabled",popup)
    await press("close")
    before=probe_id.reads
    model.audit=true
    await click(win,at,MOUSE_BUTTON_LEFT)
    tick_for(3.)
    await click(win,model._head_center(),MOUSE_BUTTON_LEFT)
    model.audit=false
    check(model.motion.current()==Act.PAT and before==probe_id.reads and not model.splash.visible,"Preserved P16 touch while disabled")
    tick_for(3.)
    model._menu_command("sleep")
    tick_for(22.)
    check(not model.splash.visible and model.dream_in==0.,"No dream FX if disabled")
    model._menu_command("sleep")
    tick_for(3.)
    model._save()
    print("INPUT drag out and back, focus loss, hold, stroke, cool-down, pause, manual face, switch, sleep OK")

func record_clips() -> void:
    var manifest:={"fps":20,"views":[0],"clips":[]}
    var rows:=[
        ["轻点喷水",Z.SPOUT,0,38],
        ["连点喷水 · 惊讶",Z.SPOUT,6,43],
        ["左侧鳍",Z.FIN_L,0,35],
        ["右侧鳍",Z.FIN_R,0,35],
        ["鲸鱼挂件",Z.CHARM,0,44],
        ["左毛球",Z.POM_L,0,35],
        ["右毛球",Z.POM_R,0,35],
        ["上翘尾 · 回头",Z.TAIL,0,39],
        ["尾巴连点 · 鼓腮",Z.TAIL,7,45],
        ["下垂尾 · 回头",Z.TAIL,0,39],
        ["睡眠气泡",Z.NONE,0,56],
        ["摸摸鲸鱼帽",Z.HOOD,0,45],
        ["轻点身体",Z.BODY,0,35],
        ["摸摸头",Z.HEAD,0,45]
    ]
    var total:=0
    for i in rows.size():
        var row:Array=rows[i]
        var id:int=row[1]
        model.set_tail(i==9)
        model._turn_view(deg_to_rad(46. if i==9 else 0.))
        tick_for(3.)
        await settle()
        if not id:
            model._menu_command("sleep")
            tick_for(4.)
            model.dream_in=.01
            tick_for(.03)
        else:
            await touch(id,await tail_point() if id==Z.TAIL else Vector2.ZERO)
        if id in [Z.NONE,Z.SPOUT,Z.CHARM]: await ready_fx()
        var count_fx:=0
        for f in row[3]:
            if row[2] and f==row[2]:
                await touch(id,await tail_point() if id==Z.TAIL else Vector2.ZERO,2)
            tick_for(.05)
            await RenderingServer.frame_post_draw
            var img:=await take_frame()
            var bounds:=img.get_used_rect()
            check(bounds.position.y>1 and bounds.end.y<799,"Vertical padding "+str(i))
            check(img.save_png(output.path_join("%02d_000_%03d.png"%[i,f]))==OK,"PNG")
            if model.splash and model.splash.count>0: count_fx+=1
            total+=1
        if not id: model._menu_command("sleep")
        print("Clip ",i," ",row[0]," frames=",row[3]," active FX=",count_fx)
        manifest.clips.append({"label":row[0],"frames":row[3],"second":row[2],"id":id})
    var file:=FileAccess.open(output.path_join("samples.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(manifest))
    file.close()
    print("P17 samples ",total)
