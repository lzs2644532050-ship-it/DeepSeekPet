extends SceneTree

const Scene=preload("res://scenes/p19_desktop.tscn")
const Trial=preload("res://scripts/p18_trial.gd")
const Dynamics=preload("res://scripts/p18_dynamics.gd")
const BONES:=["Spine","Chest","NeckBase","UpperArm_L","UpperArm_R","Hips","Thigh_L","Thigh_R"]
var p
var sk:Skeleton3D
var checks:=0
var errors:=0
var frames:=0
var max_ratio:=0.
var minimum:=INF
var loss:=0.
var contacts:=0
var samples:=[]
var output:=""

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool,message: String) -> void:
    checks+=1
    if not ok:
        if errors<14: print("FAILED ",message," at frame ",frames)
        errors+=1

func difference(a: Quaternion,b: Quaternion) -> float:
    var d:=a.inverse()*b
    return rad_to_deg(2.*atan2(Vector3(d.x,d.y,d.z).length(),absf(d.w)))

func verify(d) -> void:
    frames+=1
    for l in d.links:
        var q:=sk.get_bone_pose_rotation(l.index)
        var degrees:=difference(l.rest,q)
        max_ratio=maxf(max_ratio,deg_to_rad(degrees)/l.limit)
        check(q.is_finite() and absf(q.length_squared()-1.)<.00001 and degrees<=rad_to_deg(l.limit)+.004,
            "rotation "+sk.get_bone_name(l.index)+" "+str(degrees))
    if d.applied:
        if d.contact<1.: contacts+=1
        var base:float=d._fluke(sk,0.,p.steps.folded)
        var actual:float=d._bottom(sk.get_bone_global_pose(p.joints.TailB3),p.steps.folded)
        loss=maxf(loss,minf(Dynamics.CLEARANCE,base)-actual)
        minimum=minf(minimum,actual)
        check(actual>=minf(Dynamics.CLEARANCE,base)-.00005,"B tail clearance "+str(actual))

func unpose(d) -> void:
    var had:bool=d.applied
    d.undo(sk)
    if not had: return
    for l in d.links: check(difference(l.original,sk.get_bone_pose_rotation(l.index))<.00005,"reversible")

func kernel(hz: int,level: int,edge: int,yaw:=0.) -> Array:
    p.secondary=level
    p.window.size=Vector2i.ONE*edge
    p._turn_view(yaw)
    var d:=Dynamics.new()
    d.bind(p)
    var dt:=1./hz
    var readings:=[]
    var position:=Vector2.ZERO
    var largest:=0.
    for j in 3*hz+1:
        var t:=j*dt
        position.x=(smoothstep(.2,.6,t)-smoothstep(.8,1.2,t))*edge*.56
        p.body.position=position
        d.advance(p,dt)
        if j%(hz/15)==0:
            readings.append(d.links[1].angle.z)
            verify(d)
        largest=maxf(largest,difference(d.links[1].rest,sk.get_bone_pose_rotation(d.links[1].index)))
        unpose(d)
    check(d.substeps==360+120/hz,"120 Hz step count")
    check(absf(readings[-1])<.001,"settled")
    if level>0:
        check(largest>.8,"nonzero response")
        check(readings[7]*cos(yaw)<-.31 and readings[16]*cos(yaw)>.30,"counter motion")
    else: check(largest<.001,"disabled layer")
    print("Rate ",hz," size ",edge," level ",level," yaw ",yaw," tip deg ",largest)
    return [readings,largest]

func rates() -> void:
    var curves:=[]
    for hz in [15,30,60,120]: curves.append(kernel(hz,2,640)[0])
    for i in 3:
        var diff:=0.
        for j in curves[i].size(): diff=maxf(diff,absf(curves[i][j]-curves[3][j]))
        print("Rate deviation @",15<<i," vs 120Hz (deg) ",diff*6.3)
        check(diff*6.3<.60,"frame rate invariance")
    for edge in [224,1024]:
        var curve:Array=kernel(60,2,edge)[0]
        for i in curve.size(): check(absf(curve[i]-curves[2][i])<.0001,"scale")
    var last:=-1.
    for level in 4:
        var peak:float=kernel(60,level,640)[1]
        check(peak>last+.25,"distinct strength")
        last=peak
    kernel(60,2,640,PI)
    p._turn_view(0.)
    var d:=Dynamics.new()
    d.bind(p)
    for i in 40:
        p.body.position=Vector2.ZERO if i%2==0 else Vector2(-2700.,2100.)
        d.advance(p,.75 if i%3==0 else 1./60.)
        check(not d.applied,"jump / wake impulse")
    d.interrupt()
    var roots:=[]
    var tips:=[]
    for i in 100:
        p.body.position=Vector2(20.*smoothstep(3.,8.,i),0.)
        d.advance(p,1./120.)
        roots.append(absf(d.links[0].angle.z))
        tips.append(absf(d.links[1].angle.z))
        unpose(d)
    print("Root/tip impulse peak at 120Hz ",roots.find(roots.max())," / ",tips.find(tips.max()))
    check(roots.find(roots.max())<tips.find(tips.max()),"propagation")

func sample(label: String,original: bool) -> Dictionary:
    var move:=[]
    for key in BONES:
        var j:int=p.joints[key]
        var v:=sk.get_bone_pose_position(j)-sk.get_bone_rest(j).origin
        move.append([v.x,v.y,v.z])
    var rotations:={}
    var old:={}
    if original and p.dynamics.applied:
        for l in p.dynamics.links: old[l.index]=l.original
    for i in 37:
        var name:=String(sk.get_bone_name(i))
        var rest:=sk.get_bone_rest(i).basis.get_rotation_quaternion()
        var world:=sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
        var local:Quaternion=old.get(i,sk.get_bone_pose_rotation(i))
        var q:Quaternion=(world*rest.inverse()*local*world.inverse()).normalized()
        if q.w<0.: q=-q
        if Vector3(q.x,q.y,q.z).length()>.000001:
            rotations[name]=[q.w,q.x,-q.z,q.y]
    return {"name":label,"rotations":rotations,"move":move,"SeatDrape":p.steps.cloth,"SeatTail":p.steps.folded,"SockFit":p.steps.sock_fit}

func integration() -> void:
    p.window.size=Vector2i.ONE*640
    p.dpi=1.5
    p.body.area=Rect2i(0,0,2560,1528)
    p.silhouette=Rect2i(145,68,371,504)
    p.sole_y=570
    p._bounds()
    var trial:=Trial.new()
    for i in Trial.CASES.size():
        trial.begin(p,i,3)
        var peaks:={}
        var hit:=false
        var seated:=false
        var run_pose:=false
        var look:=false
        for f in Trial.LENGTH[i]:
            trial.advance(f)
            verify(p.dynamics)
            hit=hit or p.feedback.landing>0.
            seated=seated or p.steps.seat>.95
            run_pose=run_pose or p.current_clip==p.Clip.RUN
            look=look or p.reactions.face_name=="Puff"
            for j in [1,3,9,13,17]:
                var l=p.dynamics.links[j]
                var key:=sk.get_bone_name(l.index)
                peaks[key]=maxf(peaks.get(key,0.),difference(l.original,l.posed))
            if f%5==0 or i==2 and f in [51,56,62,68]:
                var label:String=Trial.CASES[i]+"@"+str(f)
                samples.append([sample(label,true),sample(label,false)])
            if i==0 and f==32:
                var before:=sk.get_bone_global_pose(p.joints.Tips_L)
                p.idle_paused=true
                for k in 18: trial.tick()
                check(before.is_equal_approx(sk.get_bone_global_pose(p.joints.Tips_L)),"pause")
                p.idle_paused=false
        if i==2: check(hit and p.body.grounded,"land")
        if i==3:
            check(look and p.last_result==2,"P17 combo")
            check(peaks.TailA3>.2,"stationary tap excites the distal tail")
        if i==4: check(seated and p.steps.seat<.01,"sit up")
        if i==5: check(run_pose,"run")
        print("Peak additional rotation ",Trial.CASES[i]," ",peaks)
    var data:=FileAccess.open(output.path_join("samples.json"),FileAccess.WRITE)
    data.store_string(JSON.stringify({"bones":BONES,"samples":samples}))
    data.close()

func stress() -> void:
    var rng:=RandomNumberGenerator.new()
    rng.seed=180016
    var at:=Vector2(120.,150.)
    p.brain.enabled=false
    for i in 2400:
        if i%96==0: p.set_tail(not p.b_tail.visible)
        if i%127==0: p._choose_setting("secondary",(i/127)%4)
        if i%151==0: p.react(p.Z.POM_L if i%2 else p.Z.TAIL)
        if i%175==0: p.set_expression((i/175)%8)
        if i%80==0: p.idle_paused=true
        if i%80==3: p.idle_paused=false
        if i%197==0: p.dynamics.interrupt()
        var dt:float=[1./15.,1./30.,1./60.,1./120.][rng.randi_range(0,3)]
        at+=Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(4.,880.)*dt
        p.body.position=at
        p._turn_view(p.pivot.rotation.y+dt*rng.randf_range(-5.,5.))
        p.frame_time=dt
        p.advance_idle(minf(.066,dt))
        verify(p.dynamics)
    check(p.expression==((2399/175)%8),"manual expression")
    check(p.rig.get_bone_count()==44 and p.pieces.size()==253,"unchanged rig")
    print("Seed 180016 repeated reversals, menu level, manual face, both tails, pause OK")

func parity() -> void:
    var previous:=preload("res://scripts/p14_feedback.gd").new()
    var next:=preload("res://scripts/p18_drag.gd").new()
    next.replacement=0.
    var untouched:=[]
    for j in 44: untouched.append(sk.get_bone_pose(j))
    for i in 120:
        var target:=Vector2.from_angle(.11*i)*.85
        for layer in [previous,next]:
            if i==60: layer.collide(Vector2.UP,1150.)
            layer.drive=target
            layer.advance(1./60.,Vector2.ZERO,i<60)
        previous.apply(p)
        var reference:=[]
        for j in 44: reference.append(sk.get_bone_pose(j))
        previous.undo(p)
        next.apply(p)
        for j in 44: check(sk.get_bone_pose(j).is_equal_approx(reference[j]),"legacy drag")
        next.undo(p)
        next.replacement=1.
        next.apply(p)
        for key in ["Pom_L","Pom_R","Tips_L","Tips_R","RearTips","TailA3","TailB3"]:
            var j:int=p.joints[key]
            check(sk.get_bone_pose(j).is_equal_approx(untouched[j]),"double lag "+key)
        next.undo(p)
        next.replacement=0.
    for j in 44: check(sk.get_bone_pose(j).is_equal_approx(untouched[j]),"feedback undo")
    var event:=InputEventKey.new()
    event.keycode=KEY_D
    event.alt_pressed=true
    event.pressed=true
    p._choose_setting("secondary",1)
    p._input(event)
    check(p.secondary==0,"Alt+D off")
    p._input(event)
    check(p.secondary==1,"Alt+D returns to selected level")
    for broken in [-1,8,"high",true]:
        var cfg:=ConfigFile.new()
        cfg.set_value("pet","secondary_motion",broken)
        p.preferences.restore_area(cfg,p)
        check(p.secondary==2,"invalid strength fallback")
    print("P16D passive drag parity for 44 bones, old lag suppression, hotkey, invalid settings OK")

func sleep_test() -> void:
    p.set_expression(0)
    p.set_tail(true)
    p._turn_view(0.)
    p.body.stop(Vector2(320.,100.))
    p.brain.enabled=false
    p.brain.auto_sleep=false
    p.secondary=2
    p.nav_clip(p.Clip.SLEEP)
    p.frame_time=.05
    var max_change:=0.
    var max_step:=0.
    var variation:=0.
    var initial:={}
    var previous:={}
    for i in 1300:
        p.advance_idle(.05)
        if i>100:
            check(p.current_clip==p.Clip.SLEEP,"sleep retained")
            for l in p.dynamics.links:
                var q:Quaternion=l.original.inverse()*l.posed
                if l.index not in initial: initial[l.index]=q
                variation=maxf(variation,difference(initial[l.index],q))
                max_step=maxf(max_step,difference(previous.get(l.index,q),q))
                previous[l.index]=q
                max_change=maxf(max_change,difference(l.original,l.posed))
    # The held nod has a nonzero equilibrium angle under gravity. Measure
    # jitter separately from this static offset and from the breathing cycle.
    check(max_step<.08 and variation<.45 and max_change<1.2,"quiet asleep")
    p._sleep_switch()
    for i in 150: p.advance_idle(.05)
    check(not p.sleeping_sit(),"wake")
    print("60 s sleep at 20 FPS. Peak degrees ",max_change," step ",max_step," drift from start ",variation)
    if p.seated():
        p.nav_clip(p.Clip.UP)
        for i in 50: p.advance_idle(.05)

func run() -> void:
    output=OS.get_cmdline_user_args()[-1]
    p=Scene.instantiate()
    root.add_child(p)
    p.set_process(false)
    p.set_process_input(false)
    sk=p.rig
    check(p.dynamics.links.size()==18,"link count")
    check(p.secondary==2,"default")
    parity()
    rates()
    integration()
    sleep_test()
    stress()
    print("Limit fraction ",max_ratio," min B y ",minimum," constrained frames ",contacts," worst extra deficit ",loss)
    print("P18_TEST_OK" if errors==0 else "P18_TEST_FAILED"," checks=",checks," frames=",frames," errors=",errors)
    quit(0 if errors==0 else 1)
