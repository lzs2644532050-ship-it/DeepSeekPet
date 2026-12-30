extends SceneTree

const Scene=preload("res://scenes/p19_desktop.tscn")
const Nav=preload("res://scripts/p16_activity.gd")
const P=Nav.Phase
const C=Nav.C
const Mode=Nav.Mode
var p
var n
var errors:=0
var checks:=0
var max_slip:=0.
var worst:=0.
var worst_end:=0.
var real_frames:=0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        errors+=1
        if errors<10: print("FAILED ",label," stage ",n.stage," clip ",p.current_clip," point ",n.surface.point(p)," target ",n.target)

func step(dt: float) -> void:
    p.frame_time=dt
    p.advance_idle(minf(.066,dt))
    p.frame_time=0.
    real_frames+=1

func simulate(seconds: float,hz:=30.) -> void:
    for i in ceili(seconds*hz): step(1./hz)

func setup(area: Rect2i,size: int) -> void:
    p.body.area=area
    p.window.size=Vector2i.ONE*size
    var ratio:=size/640.
    p.silhouette=Rect2i(Vector2i(Vector2(145,69)*ratio),Vector2i(Vector2(371,503)*ratio))
    p.sole_y=roundi(570*ratio)
    p._bounds()
    p.body.stop(Vector2(area.get_center())-Vector2.ONE*size*.5)
    p.body.position.y=p.body.high.y
    p.body.grounded=true
    p._place()
    p._turn_view(0.)
    n.cooldown=0.
    n.after_drag=false

func path(hz: int,dx: float,run: bool) -> void:
    var initial:Vector2=p.body.position
    var goal:float=n.surface.point(p).x+dx
    n.forced=true
    n.route(p,goal,run)
    var last:=Vector3.ZERO
    var stance:=-1
    var steps:=0
    var last_id:=-1
    var previous:=0.
    var front_frames:=0
    var last_yaw:=0.
    for i in 40*hz:
        step(1./hz)
        var id:int=p.current_clip
        var dist:float=signf(dx)*(p.body.position.x-initial.x)
        check(dist>=previous-.001 and dist<=absf(dx)+.01,"overshoot")
        previous=dist
        if n.stage==P.FRONT:
            var yaw:=absf(p.pivot.rotation.y)
            if front_frames==0: check(absf(yaw-PI*.5)<.005,"turn starts at travel yaw")
            else: check(yaw<=last_yaw+.0001 and last_yaw-yaw<3.5/hz,"smooth planted return")
            check(absf(n.surface.point(p).x-goal)<.03 and p.body.grounded,"no travel in return")
            last_yaw=yaw
            front_frames+=1
        var foot:int=p.steps.contact
        if foot>=0 and id in [C.TURN,C.WALK,C.RUN]:
            var j:int=p.joints["Foot"+p.Pose.SIDE[foot]]
            var joint:Transform3D=p.rig.get_bone_global_pose(j)
            var pos:Vector3=Quaternion(Vector3.UP,p.steps.heading)*joint.origin+Vector3.BACK*p.steps.offset
            if stance==foot and last_id==id:
                max_slip=maxf(max_slip,pos.distance_to(last))
            else:
                steps+=1
                last=pos
            stance=foot
            last_id=id
            var low:=INF
            for v in joint*p.soles[j]: low=minf(low,v.y)
            worst=maxf(worst,absf(low))
        if not n.active(): break
    var delta:float=absf(n.surface.point(p).x-goal)
    worst_end=maxf(worst_end,delta)
    check(steps>=4 and delta<.03 and not n.active(),"arrival")
    check(front_frames>hz and absf(p.pivot.rotation.y)<.001,"front after travel")
    check(absf(p.body.position.y-initial.y)<.5,"floor shift")

func ground_tests() -> void:
    n.set_mode(p,Mode.TASKBAR)
    for rate in [15,24,30,60,75,90,120,144,240]:
        setup(Rect2i(-1920,-210,1920,1040),640)
        path(rate,-353.,false)
        path(rate,621.,true)
    for size in [224,448,704,1024,1536]:
        setup(Rect2i(0,0,3000,1580),size)
        path(60,297.,true)
        path(60,-513.,false)
    check(max_slip<.0001 and worst<.0001 and worst_end<.03,"support")
    check(p.walker.max_hinge_error<.001,"hinge")
    print("9 rates, 6 sizes, 28 paths including planted return to front. support slip=",max_slip," floor=",worst," target error px=",worst_end," hinge clamp deg=",p.walker.max_hinge_error)
    setup(Rect2i(0,0,1920,1032),640)
    var y:float=p.body.position.y
    p.body.stop(p.body.position-Vector2(0,321))
    n.after_drag=true
    step(.01)
    var pause:float=n.cooldown
    check(pause>=2.99 and pause<8.,"release delay")
    simulate(pause-.12)
    check(absf(p.body.position.y-y+321.)<.01,"settled hold")
    simulate(4.)
    check(p.body.grounded and n.surface.on_floor(p),"return from suspended")
    n.route(p,n.surface.low,false)
    simulate(2.)
    n.full=true
    var freeze:Vector2=p.body.position
    simulate(1.)
    check(p.body.position==freeze and not n.active(),"fullscreen stops")
    n.full=false
    n.cancel(p,0.)
    simulate(1.)

func schedule_tests() -> void:
    setup(Rect2i(0,0,1920,1032),640)
    p.brain.enabled=true
    p.brain.auto_sleep=false
    n.rng.seed=160016
    p.brain.energy=85.
    p.brain.sleepiness=15.
    p.brain.mood=70.
    p.brain.boredom=45.
    var walks:=0
    var runs:=0
    var rest:=0
    for i in 10000:
        var decision:String=n.opportunity(p)
        if decision=="walk": walks+=1
        if decision=="run": runs+=1
        if decision=="rest": rest+=1
    print("seed 160016, 10000 opportunities walk ",walks," run ",runs," rest ",rest)
    check(walks>runs*3 and runs>0 and rest>0,"distribution")
    p.brain.auto_sleep=true
    p.sleep_after=30.
    n.inactive=24.
    n.request(p,"right")
    simulate(20.)
    check(p.current_clip==C.SLEEP,"autonomous clock")
    p._sleep_switch()
    simulate(5.)
    check(p.current_clip==C.SIT,"wake")
    p.play_stage(C.SLEEP)
    simulate(6.)
    p.speed=2
    simulate(8.)
    check(p.current_clip==C.SLEEP,"no random wake")
    p.speed=0
    p.play_stage(C.UP)
    simulate(5.)
    p.brain.auto_sleep=false
    p.brain.enabled=false
    n.inactive=0.
    n.cooldown=0.
    n.full=true
    n.route(p,n.surface.point(p).x+158.,false)
    simulate(1.)
    check(not n.active(),"fullscreen cancels autonomous motion")
    n.full=false
    simulate(40.,15.)
    check(not p.sleeping_sit() and p.action.kind!=p.Activity.Kind.SLEEP,"sleep off")

func stress() -> void:
    n.set_mode(p,Mode.TASKBAR)
    p.speed=1
    p.brain.enabled=true
    p.brain.auto_sleep=true
    p.sleep_after=180.
    n.inactive=0.
    var start:int=n.arrivals
    var slept:=0
    for i in 18000:
        step(1./30.)
        if p.current_clip==C.SLEEP: slept+=1
        check(p.body.position.is_finite() and p.body.position==p.body.position.clamp(p.body.low,p.body.high),"finite in area")
        check(p.brain.energy>=0 and p.brain.energy<=100,"energy")
    print("18000 frames, 600s movement / 6000s behavior, trips ",n.trips," arrivals +",n.arrivals-start," sleep frames ",slept)
    check(slept>0 and n.arrivals>start+3,"long session")

func run() -> void:
    if DisplayServer.get_name()!="headless":
        quit(2)
        return
    p=Scene.instantiate()
    root.add_child(p)
    p.set_process(false)
    p.set_process_input(false)
    p.brain.enabled=false
    p.brain.auto_sleep=false
    p.follow_pointer=false
    n=p.nav
    setup(Rect2i(0,0,1920,1032),640)
    var hold:Vector2=p.body.position
    simulate(25.,15.)
    check(p.body.position==hold and n.mode==0,"fixed")
    ground_tests()
    schedule_tests()
    if not "--quick" in OS.get_cmdline_user_args(): stress()
    free_tests()
    if not "--quick" in OS.get_cmdline_user_args(): free_stress()
    swim_tests()
    menu_rest()
    manual_front()
    print("P16_TEST_OK" if errors==0 else "P16_TEST_FAILED"," checks=",checks," frames=",real_frames," errors=",errors)
    quit(0 if errors==0 else 1)

func free_tests() -> void:
    p.speed=0
    p.brain.enabled=false
    p.brain.auto_sleep=false
    n.cancel(p)
    p._interrupt()
    p._fade_out()
    simulate(3.)
    n.set_mode(p,Mode.FREE)
    var r=n.roam
    r.replay=Vector2(50.,14.)
    var area:=Rect2i(0,0,2560,1528)
    setup(area,640)
    n.rng.seed=160016
    for physical in 2:
        p.body.mode=physical
        for id in [0,1,2,1,0,2]:
            var before:Vector2=p.body.position
            n.set_mode(p,id)
            simulate(.2)
            check(p.body.mode==physical and before==p.body.position,"state switch")
    p.body.mode=0
    print("Six modes Fixed / Taskbar / Free x FLOAT / GRAVITY OK")
    for rect in [area,Rect2i(-1920,-160,1920,1080),Rect2i(-1920,-160,1920,1032),Rect2i(67,80,1853,1000),Rect2i(0,0,1280,680)]:
        for size in [224,448,640]:
            setup(rect,size)
            for z in 5:
                r.zone=z
                p.surface_refresh()
                var box:Rect2i=r.rectangle(rect)
                var region:Rect2=n.surface.region
                check(Rect2(rect).grow(.1).encloses(region) and absf(region.end.y-rect.end.y)<.1,"in work area")
                check(n.surface.low<=n.surface.high and n.surface.roof<=region.end.y,"usable")
                if z!=4: check(box.size.y==roundi(rect.size.y*[1.,.25,.4,.60][z]),"preset height")
    print("75 region cases: taskbar resize, negative display, top/side offsets, fallback monitor, scaled viewport")
    check(not r.set_custom(Rect2(-2.,-.7,.1,.1)) and not r.set_custom(Rect2(NAN,0.,.8,.8)),"invalid area")
    check(r.set_custom(Rect2(.57,.34,.02,.04)),"tiny custom")
    setup(area,640)
    check(n.surface.cramped and not r.on_ground(n.surface),"expanded")
    var at:Vector2=p.body.position
    p.brain.enabled=true
    n.wait=0.
    simulate(6.)
    check(at==p.body.position and not n.active(),"no floating gait")
    p.brain.enabled=false
    r.zone=0
    p.surface_refresh()
    r.sample(p)
    var side:=0
    var central:=0
    var blocked:=0
    var near:=0
    var dist:=0.
    var ceiling:=0.
    var air:=0
    var origin:Vector2=n.surface.point(p)
    var bins:=[0,0,0,0,0,0,0,0]
    for i in 1000:
        var here:Vector2=n.surface.point(p)
        var next:Vector2=r.choose(p,n,"walk")
        var d:=here.distance_to(next)
        if next==here: blocked+=1
        if d<55.: near+=1
        check(next.y==area.end.y and next.x>=n.surface.low and next.x<=n.surface.high,"free target")
        var t:float=(next.x-n.surface.low)/(n.surface.high-n.surface.low)
        bins[clampi(int(8*t),0,7)]+=1
        if t<.25 or t>.75: side+=1
        if t>.375 and t<.625: central+=1
        dist+=d
        r.remember(next)
        n.record_direction(next.x-here.x)
        p._turn_view(signf(next.x-here.x)*PI*.5)
        p.body.position.x=next.x-n.surface.anchor.x
    print("1000 ground goals: horizontal bins ",bins," edge halves ",side," centre quarter ",central," <55px ",near," mean distance ",dist/1000.)
    check(side>450 and central<330 and near<110 and blocked<10,"dispersion")
    p.body.position=origin-n.surface.anchor
    r.history.clear()
    n.flags.swim=true
    var dev:bool=p.dev
    p.dev=false
    check(r.choose(p,n,"air")!=origin,"swimming in regular mode")
    n.flags.swim=false
    check(r.choose(p,n,"air")==origin,"opt out enforced")
    n.flags.swim=true
    p.dev=dev
    for i in 1000:
        var next:Vector2=r.choose(p,n,"air")
        if next!=origin: air+=1
        check(next.x>=n.surface.low and next.x<=n.surface.high and next.y>=n.surface.roof and next.y<area.end.y,"air target")
        ceiling=maxf(ceiling,area.end.y-next.y)
        r.remember(next)
    print(air," 2D targets, peak height ",ceiling," scored ",r.considered," candidates")
    n.flags.swim=false
    r.replay=origin+Vector2(462.,-240.)
    r.sample(p)
    n.inactive=55.
    for needs in [[86.,84.,92.,81.,10.],[14.,34.,35.,18.,79.]]:
        p.brain.energy=needs[0]
        p.brain.mood=needs[1]
        p.brain.curiosity=needs[2]
        p.brain.boredom=needs[3]
        p.brain.sleepiness=needs[4]
        n.rest_cool=0.
        n.rng.seed=160016
        var counts:={}
        for i in 10000:
            var kind:String=r.decide(p,n)
            counts[kind]=counts.get(kind,0)+1
        print("energy, mood, curiosity, boredom, sleepiness ",needs," decisions ",counts)
        if needs[0]>50.:
            check(counts.walk>4*counts.run and counts.observe>200 and counts.walk>counts.rest,"active")
        else: check(counts.rest>counts.walk and not counts.has("run") and not counts.has("observe"),"tired")
    p.brain.curiosity=88.
    p.brain.energy=89.
    p.brain.sleepiness=4.
    p.brain.mood=72.
    n.inactive=1.
    check(not r.eligible(p,n),"recent interaction")
    n.inactive=70.
    check(r.eligible(p,n),"curious")
    n.flags.mouse=false
    check(not r.eligible(p,n),"pointer opt out")
    n.flags.mouse=true
    p._turn_view(-PI*.5)
    check(r.approach(p,n)==origin.x,"do not start an unreachable chase")
    p._turn_view(0.)
    n.request(p,"observe")
    simulate(.66)
    check(n.stage==P.OBSERVE and p.nav_eyes.x>.2,"eye onset")
    simulate(5.5)
    var gap:float=r.pointer.x-n.surface.point(p).x
    print("Observation elapsed ",r.follow_age," s, centre gap ",gap," silhouette safety ",gap-n.surface.edge*.372," cooldown ",r.mouse_cool)
    check(gap>368. and gap<400. and r.mouse_cool>60. and not r.eligible(p,n) and not r.tracking,"approach")
    simulate(3.)
    check(absf(p.pivot.rotation.y)<.001 and not n.active(),"greet facing forward")
    n.request(p,"observe")
    for i in 60:
        if r.tracking: break
        step(1./60.)
    check(r.tracking,"new observation after greeting fade")
    simulate(.12)
    for i in 7:
        r.replay.x+=32. if i%2 else -32.
        step(1./30.)
    check(not n.active() and r.mouse_cool>64.,"fast stop")
    r.replay=Vector2(28.,11.)
    n.flags.swim=true
    n.request(p,"air")
    simulate(.3)
    check(n.stage==P.SWIM and p.current_clip<0 and not p.body.running,"isolated test")
    n.full=true
    n.forced=false
    simulate(.2)
    check(not n.active(),"stop in air")
    n.full=false
    simulate(6.)
    check(n.surface.on_floor(p),"safe return")
    n.request(p,"hover")
    simulate(.2)
    setup(Rect2i(-1366,0,1366,740),448)
    check(not n.active(),"display changed")
    print("Pointer cooldown, rapid movement, interruption and monitor change passed")
    setup(area,640)
    n.cancel(p,0.)
    p.brain.auto_sleep=true
    p.sleep_after=30.
    n.inactive=31.
    simulate(.45)
    check(n.stage==P.SIT and n.sleep_after_rest,"automatic sit before sleep")
    p.brain.auto_sleep=false
    simulate(4.)
    check(n.stage==P.REST and not p.sleeping_sit(),"disable sleep while seating")
    n.request(p,"sleep")
    simulate(6.)
    n.set_mode(p,Mode.TASKBAR)
    p.speed=2
    simulate(5.)
    check(p.current_clip==C.SLEEP and p.manual_sleep,"test sleep is also protected")
    n.request(p,"wake")
    p.speed=0
    simulate(6.)
    check(p.current_clip==C.SIT,"explicit wake")
    p.play_stage(C.UP)
    simulate(3.)
    n.set_mode(p,Mode.FREE)
    var here:Vector2=n.surface.point(p)
    for mul in [-1.,1.]:
        r.replay=here+Vector2(351.,-290.+mul*212.)
        n.request(p,"observe")
        simulate(.46)
        check(p.nav_eyes.y*mul>.03,"vertical pointer axis")
        n.cancel(p)
        simulate(.66)
    print("Automatic sleep opt out during DOWN, manual sleep protection across modes, projected gaze up/down OK")

func free_stress() -> void:
    n.cancel(p)
    n.set_mode(p,Mode.FREE)
    p.brain.enabled=true
    p.brain.auto_sleep=true
    p.sleep_after=240.
    n.inactive=0.
    p.speed=1
    p.brain.rng.seed=160016
    n.rng.seed=160016
    p.brain.schedule()
    n.schedule(p)
    setup(Rect2i(0,0,2560,1528),640)
    n.roam.replay=Vector2(50.,60.)
    n.flags.swim=false
    var frames:={}
    var started:=Time.get_ticks_msec()
    var walks:int=n.arrivals
    var air:int=n.roam.airborne
    var start_mem:=OS.get_static_memory_usage()
    var peak:=start_mem
    var states:={}
    var previous:=""
    for i in 54000:
        if i==27000:
            n.flags.swim=true
            check(n.roam.airborne==air,"No swimming when disabled")
        step(1./30.)
        var label:String=n.label()
        frames[label]=frames.get(label,0)+1
        if previous!=label:
            states[label]=states.get(label,0)+1
            previous=label
        if i%300==0: peak=maxi(peak,OS.get_static_memory_usage())
        if n.stage==P.GO: check(n.surface.on_floor(p) and not p.body.running,"never air walk")
        if n.stage==P.SWIM: check(p.current_clip<0 and not p.body.running,"single owner")
        check(p.body.position.is_finite() and p.body.position==p.body.position.clamp(p.body.low,p.body.high),"contained")
        check(n.roam.history.size()<=6,"history cap")
    print("Free x10 1800s motion @30, 18000s decisions, swim off/on 900s each. Arrivals +",n.arrivals-walks," air +",n.roam.airborne-air," transitions ",states)
    print("Frames ",frames," static bytes start/peak/end ",start_mem,"/",peak,"/",OS.get_static_memory_usage()," elapsed ms ",Time.get_ticks_msec()-started)
    check(n.arrivals-walks>4 and n.roam.airborne>air and states.get("睡醒伸展",0)>1,"long free session")

func swim_tests() -> void:
    n.cancel(p,0.)
    p._interrupt()
    p._fade_out()
    p.brain.enabled=false
    p.brain.auto_sleep=false
    p.speed=0
    simulate(3.)
    n.set_mode(p,Mode.FREE)
    n.roam.replay=Vector2(-2680.,-60.)
    n.roam.zone=0
    n.flags.swim=true
    n.rng.seed=160016
    var worst_dt:=0.
    var speed_min:=INF
    var speed_max:=0.
    var fastest:=0.
    var cases:=0
    var base_time:=0.
    for hz in [15,24,30,60,75,90,120,144,240]:
        for edge in ([224,448,640,704,1024,1536] if hz==60 else [640]):
            for quick in [false,true]:
                p.body.mode=cases%2
                cases+=1
                setup(Rect2i(-2700,-100,3200,1800),edge)
                n.roam.history.clear()
                var begin:Vector2=n.surface.point(p)
                var target:Vector2=begin+Vector2(.61,-.34)*edge
                n.forced=true
                n.rng.seed=160016
                n.swim.begin(p,n,"fast" if quick else "normal",target)
                var speed:=0.
                var hover:=false
                var frames:=0
                var max_angle:=0.
                var prev:=begin
                var before:=p.preferences.writes as int
                var dt:float=1./hz
                while n.active() and frames<20*hz:
                    step(dt)
                    frames+=1
                    var here:Vector2=n.surface.point(p)
                    speed=maxf(speed,here.distance_to(prev)/dt*640./edge)
                    prev=here
                    max_angle=maxf(max_angle,n.swim.stroke*n.swim.lift)
                    check(p.current_clip<0 and not p.body.running and p.body.velocity==Vector2.ZERO,"swim owner")
                    check(n.surface.region.grow(.5).has_point(here) and here.y>=n.surface.roof,"flight bounds")
                    if n.swimming() and n.swim.part==n.swim.Part.HOVER and not hover:
                        check(here.distance_to(target)<.05,"hover arrival")
                        hover=true
                var duration:float=frames*dt
                if quick: fastest=maxf(fastest,speed)
                else:
                    if base_time==0.: base_time=duration
                    worst_dt=maxf(worst_dt,absf(duration-base_time))
                    speed_min=minf(speed_min,speed)
                    speed_max=maxf(speed_max,speed)
                check(hover and max_angle>.95 and not n.active() and n.surface.on_floor(p),"swim reaches then lands")
                check(absf(p.pivot.rotation.y)<.001,"swim ends facing front")
                check(absf(prev.x-target.x)<.01 and p.body.grounded,"no landing slip")
                check(speed<=(300. if quick else 181.),"speed ceiling "+str(speed))
                check(p.preferences.writes==before,"no per-frame saves")
                check(p.flippers.max_hinge_error<.001 and p.flippers.saved.is_empty(),"joint safety")
    print("SWIM ",cases," paths 9 rates 6 sizes. Normalized normal peaks ",speed_min,"..",speed_max," fast peak ",fastest," px/s. Max duration variation ",worst_dt)
    check(worst_dt<.38 and speed_min>125. and fastest>210.,"frame invariance")
    setup(Rect2i(0,0,2560,1528),640)
    p.body.mode=0
    p.play_stage(C.TURN)
    var ticks:=0
    while p.current_clip==C.TURN and ticks<220:
        step(1./60.)
        ticks+=1
    check(ticks>=165 and ticks<=166 and absf(absf(p.pivot.rotation.y)-PI)<.001,"slower 180")
    print("SWIM manual 180 degrees completed in ",ticks," ticks @60")
    n.roam.replay=Vector2(4.,8.)
    n.flags.swim=true
    n.request(p,"turn")
    simulate(2.4)
    check(n.swimming(),"swimming before manual takeover")
    var stop:Vector2=p.body.position
    p.play_stage(C.TURN)
    simulate(1.1)
    check(not n.swimming() and n.swim.fade<=0. and p.current_clip==C.TURN and p.body.position==stop and n.target==Vector2.ZERO,"manual clip cancels swim")
    simulate(14.)
    check(n.surface.on_floor(p),"controlled return after interruption")
    n.request(p,"hover")
    simulate(.55)
    check(p.nav_eyes.y<-.30,"anticipate takeoff")
    p.look_index=1
    p.set_gaze(Vector2.LEFT)
    p.set_expression(3)
    simulate(1.1)
    check(p.gaze==Vector2.LEFT and p.expression==3 and p.look_index==1,"manual gaze and expression retained")
    p.look_index=0
    p.set_gaze(Vector2.ZERO)
    p.set_expression(0)
    var key:=InputEventKey.new()
    key.shift_pressed=true
    key.pressed=true
    key.keycode=KEY_1
    p._input(key)
    check(n.after_landing==C.WALK and p.current_clip<0,"hold walk while airborne")
    var looked_down:=false
    for i in 360:
        step(1./30.)
        if p.nav_eyes.y>.3: looked_down=true
        if p.current_clip==C.WALK: break
    check(looked_down,"look down before contact")
    check(p.current_clip==C.WALK and n.after_landing<0 and n.surface.on_floor(p),"walk after soft landing")
    simulate(6.)
    p.brain.enabled=true
    n.roam.set_custom(Rect2(0.,.01,1.,.76))
    n.roam.zone=n.roam.CUSTOM
    p.apply_zone()
    n.request(p,"hover")
    simulate(18.)
    check(n.swimming() and n.swim.part==n.swim.Part.HOVER and n.wait>0.,"air-only region rests between trips")
    n.request(p,"land")
    simulate(12.)
    check(n.surface.on_floor(p) and not n.active(),"manual return from air-only region")
    print("SWIM manual walk after landing, custom hover rest and return checked")

func menu_rest() -> void:
    n.cancel(p,0.)
    p._interrupt()
    p._fade_out()
    p.speed=0
    p.brain.enabled=false
    p.brain.auto_sleep=false
    n.roam.zone=0
    simulate(2.)
    for mode in [Mode.FIXED,Mode.TASKBAR,Mode.FREE]:
        n.set_mode(p,mode)
        setup(Rect2i(0,0,2560,1528),640)
        for seated in [false,true]:
            if seated:
                p.play_stage(C.DOWN)
                simulate(2.)
            p._menu_command("sleep")
            simulate(4.)
            p.brain.sleepiness=80.
            p.brain.energy=30.
            var start:float=p.brain.clock
            simulate(10.)
            check(absf(p.brain.sleepiness-71.9)<.001,"nap recovery")
            p.menu.show()
            simulate(10.)
            check(absf(p.brain.sleepiness-63.8)<.001 and absf(p.brain.energy-42.4)<.001,"menu recovery")
            p.idle_paused=true
            simulate(2.)
            p.idle_paused=false
            check(absf(p.brain.clock-start-20.)<.001,"no double charge or paused sleep")
            print("NAP mode=",mode," seated=",seated," tired 80 -> 71.9 -> ",p.brain.sleepiness," energy=",p.brain.energy)
            p.speed=2
            simulate(3.)
            p.speed=0
            check(p.brain.sleepiness==0. and p.brain.energy==100. and (p.sleeping_sit() or p.motion.current()==Nav.Act.SLEEP),"manual nap stays asleep")
            p._menu_command("sleep")
            simulate(5.)
            if seated: p.play_stage(C.UP)
            simulate(3.)
            check(p.current_clip<0 and p.motion.current()!=Nav.Act.SLEEP,"manual wake")

func manual_front() -> void:
    n.set_mode(p,Mode.FIXED)
    for clip in [C.WALK,C.RUN]:
        setup(Rect2i(0,0,2560,1528),640)
        p._turn_view(-PI*.5 if clip==C.WALK else PI*.75)
        p.play_stage(clip)
        simulate(2.84)
        check(n.stage==P.FRONT,"manual travel returns")
        var at:Vector2=p.body.position
        simulate(3.)
        check(absf(p.pivot.rotation.y)<.001 and p.body.position==at and not n.active(),"manual front at destination")
    p._turn_view(PI*.5)
    p.play_stage(C.WALK)
    simulate(3.)
    n.cancel(p)
    p.show_angle(45.)
    simulate(4.)
    check(absf(p.pivot.rotation.y+PI*.25)<.001 and not n.active(),"preserve new user yaw")
    p.play_stage(C.TURN)
    simulate(5.)
    check(absf(p.pivot.rotation.y-PI*.75)<.001,"standalone rotation not undone")
    print("Manual walk/run return, interrupt and standalone turn OK")
