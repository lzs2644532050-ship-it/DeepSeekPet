extends SceneTree
const D=preload("res://scripts/p16d_activity.gd")
const P=D.Part
const J=D.Job
const C=D.C
var p
var n
var errors:=0
var checks:=0
var frames:=0
var gap:=0.
var last_x:=0.
var contact:=-1
var max_slide:=0.
var max_climb:=0.
var max_arm:=0.
var max_knee:=0.

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        errors+=1
        if errors<=10: print("FAILED ",label," part ",n.label()," stage ",n.stage," clip ",p.current_clip," pos ",p.body.position)

func step(hz: int) -> void:
    p.frame_time=1./hz
    p.advance_idle(minf(.066,p.frame_time))
    p.frame_time=0.
    frames+=1
    if n.attached():
        var at:Vector2=n.surface.point(p)
        gap=maxf(gap,absf(at.y-n.anchor.rect.position.y))
        check(gap<1.6,"stance gap "+str(gap))
        check(at.x>=n.anchor.rect.position.x and at.x<n.anchor.rect.end.x,"over support")
    if n.part==P.CLIMB:
        var arm:int=p.joints.UpperArm_L
        var shin:int=p.joints.Shin_L
        var qa:Quaternion=p.rig.get_bone_rest(arm).basis.get_rotation_quaternion()
        var qs:Quaternion=p.rig.get_bone_rest(shin).basis.get_rotation_quaternion()
        max_arm=maxf(max_arm,rad_to_deg(qa.angle_to(p.rig.get_bone_pose_rotation(arm))))
        max_knee=maxf(max_knee,rad_to_deg(qs.angle_to(p.rig.get_bone_pose_rotation(shin))))
        max_climb=maxf(max_climb,n.surface.floor_y-p.body.position.y-n.surface.seat_line)
    if n.part==P.WALK and p.current_clip==C.WALK and p.steps.contact>=0:
        var j:int=p.joints["Foot"+p.Pose.SIDE[p.steps.contact]]
        var leg:Transform3D=p.camera.global_transform.affine_inverse()*p.rig.global_transform*p.rig.get_bone_global_pose(j)
        var x:float=p.body.position.x-n.anchor.rect.position.x+leg.origin.x*n.surface.edge/p.camera.size
        if contact==j:
            var dx:=absf(x-last_x)
            if dx>.5: print("Stance delta ",dx," braking ",p.braking," frame ",frames," size ",n.surface.edge)
            max_slide=maxf(max_slide,dx)
        last_x=x
        contact=j
    else: contact=-1

func until(id: int,hz: int,seconds:=32.) -> bool:
    for i in ceili(seconds*hz):
        if n.part==id and (id!=P.OFF or not n.active()): return true
        step(hz)
    check(false,"timeout "+D.STATES[id]+" "+n.status)
    return false

func fixture(hz: int,edge: int,tail: bool,physics: int) -> void:
    n.cancel(p,0.)
    p.set_tail(tail)
    p.window.size=Vector2i.ONE*edge
    p.dpi=1. if not tail else 1.75
    p.body.mode=physics
    p.body.area=Rect2i(-2400,-350,2400,1720)
    p.silhouette=Rect2i(Vector2i(Vector2(145,68)*edge/640.),Vector2i(Vector2(371,504)*edge/640.))
    p.sole_y=roundi(edge*.89)
    p._bounds()
    p.body.stop(Vector2(-1200.-edge*.5,p.body.high.y))
    p.body.grounded=true
    p._turn_view(0.)
    p._place()
    p.brain.enabled=false
    p.brain.auto_sleep=false
    n.roam.zone=0
    n.roam.replay=Vector2(-2399,1350)
    n.set_mode(p,D.Mode.FIXED)
    n.windows.simulated=true
    for i in hz: step(hz)

func trial(hz: int,edge: int,job: int,mode: int) -> void:
    fixture(hz,edge,job%2==1,mode)
    var box:=Rect2i(-1670,630,994,525)
    var accepted:bool=n.begin_job(p,job)
    check(accepted,"start "+n.status)
    if not accepted: return
    if job<=J.RIGHT:
        if not until(P.CLIMB,hz): return
        var from:float=p.body.position.y
        var high:=from
        while n.part==P.CLIMB:
            step(hz)
            high=minf(high,p.body.position.y)
            check(p.body.position.y>=p.body.low.y-1.,"ceiling")
        check(from-high>edge*.13,"climb")
    else:
        n.windows.sample=[["1",box]]
        n.windows.fresh=true
        if not until(P.WALK if job==J.WALK else P.STAY,hz): return
        for i in hz*2:
            box.position+=Vector2i(1 if i%2==0 else -2,1 if i%4<2 else -1)
            n.windows.sample=[["1",box]]
            step(hz)
            check(n.attached(),"tracking")
        if not until(P.STAY,hz): return
        if job==J.WALK: check(absf(n.surface.point(p).x-n.anchor.end.x)<1.5,"endpoint")
        else: check(p.current_clip==C.SIT,"seat")
        p.idle_paused=true
        var pos:Vector2=p.body.position
        var t:float=n.age
        for i in 12: step(hz)
        check(p.body.position==pos and n.age==t,"pause")
        p.idle_paused=false
        if hz!=30:
            n.windows.sample=[] if mode==0 else [["-",box],["1",box]]
            step(hz)
            check(n.part==P.FALL,"lost or covered")
    if not until(P.OFF,hz,45.): return
    check(absf(p.pivot.rotation.y)<.005 and p.body.mode==mode,"yaw/physics restored")
    check(p.body.grounded and n.surface.on_floor(p),"land")
    print("Route ",job," Hz ",hz," size ",edge," release ",mode," y ",p.body.position.y," cumulative ",frames)

func autonomy() -> void:
    fixture(30,480,false,0)
    n.rng.seed=161704
    p.speed=1
    p.brain.enabled=true
    p.brain.rng.seed=161704
    p.brain.energy=92.
    p.brain.mood=80.
    p.brain.curiosity=88.
    p.brain.boredom=44.
    p.brain.sleepiness=12.
    p.brain.auto_sleep=false
    n.roam.replay=Vector2(-2399,-349)
    n.auto_climb=true
    n.auto_window=true
    n.set_mode(p,D.Mode.FREE)
    var counts:=[0,0,0,0]
    var cycles:=0
    var entry:=P.OFF
    for i in 18000:
        if n.part==P.SCAN:
            n.windows.sample=[["app",Rect2i(-1780,510,1100,540)]]
            n.windows.fresh=true
        step(30)
        if n.part==P.SWIM and entry!=P.SWIM:
            counts[n.job]+=1
            check(n.auto_trip,"autonomous source")
        if entry!=P.OFF and n.part==P.OFF: cycles+=1
        entry=n.part
    print("Seed 161704 Free simulation 600 s at 30Hz 10x needs & decisions. L/R/walk/seat ",counts," cycles ",cycles)
    check(counts[0]+counts[1]>0 and counts[2]+counts[3]>0,"automatic free routes")
    n.cancel(p)
    p._interrupt()
    p.brain.enabled=false
    p.speed=0
    for i in 150: step(30)
    fixture(30,480,true,1)
    n.set_mode(p,D.Mode.FREE)
    n.windows.simulated=true
    n.roam.zone=1
    p.surface_refresh()
    check(not n.begin_job(p,J.LEFT,true),"Respect lower quarter")
    n.roam.zone=0
    p.surface_refresh()
    n.windows.sample=[]
    check(n.begin_job(p,J.WALK),"Request without support")
    n.windows.fresh=true
    step(30)
    check(n.part==P.OFF and not n.status.is_empty(),"No eligible application")
    var before:Vector2=p.body.position
    n.auto_window=true
    n.auto_climb=true
    n.set_mode(p,D.Mode.FIXED)
    n.wait=0.
    p.brain.enabled=true
    for i in 300: step(30)
    check(n.part==P.OFF and p.body.position==before,"Fixed holds")
    n.set_mode(p,D.Mode.TASKBAR)
    n.wait=0.
    for i in 600:
        step(30)
        check(n.part==P.OFF,"Taskbar never climbs")
    print("Fixed, taskbar, cramped region and no eligible application OK")

func boundaries() -> void:
    fixture(60,640,false,0)
    var box:=Rect2i(-1670,630,994,525)
    p.body.stop(Vector2(-1525,860)-n.surface.anchor)
    check(n.begin_job(p,J.WALK),"Resize route")
    n.windows.sample=[["win",box]]
    n.windows.fresh=true
    if not until(P.WALK,60): return
    for i in 78: step(60)
    box.size.x=286
    n.windows.sample=[["win",box]]
    if not until(P.STAY,60,6.): return
    check(n.attached() and n.anchor.rect==box and absf(p.pivot.rotation.y)<.002,"Resize keeps planted foot and current bounds")
    var at:Vector2=p.body.position
    n.windows.sample=[["new",box]]
    step(60)
    check(n.part==P.FALL and at.distance_to(p.body.position)<1.,"No migration onto replacement window")
    until(P.OFF,60,5.)
    check(p.body.grounded,"Replacement recovery")
    fixture(60,640,true,1)
    check(n.begin_job(p,J.SIT),"Offscreen support")
    n.windows.sample=[["win",Rect2i(-1420,701,1024,488)]]
    n.windows.fresh=true
    if not until(P.STAY,60): return
    p.body.stop(p.body.position)
    n.windows.sample=[["win",Rect2i(140,701,1024,488)]]
    step(60)
    check(n.part==P.FALL and p.body.position.x<0.,"No cross-monitor following")
    until(P.OFF,60,5.)
    check(p.body.mode==1 and p.body.grounded,"Gravity restored")
    print("Resize, replacement, secondary display loss OK")

func run() -> void:
    p=load("res://scenes/p19_desktop.tscn").instantiate()
    root.add_child(p)
    p.set_process(false)
    p.set_process_input(false)
    p.follow_pointer=false
    n=p.traverse
    check(n==p.nav and not n.auto_window and not n.auto_climb,"defaults")
    var space:=Rect2(0,0,1920,1032)
    var rect:=Rect2i(165,662,1020,300)
    var visible:=D.Windows.spans(rect,[Rect2i(570,250,250,590)],space,480)
    check(visible.size()==2,"partial occlusion")
    check(D.Windows.spans(rect,[rect],space,480).is_empty(),"covered")
    check(D.Windows.spans(rect,[],space,1024).is_empty(),"no headroom")
    for hz in [15,30,60,120]:
        for job in 4:
            trial(hz,224 if hz==15 else (1024 if hz==60 else 640),job,(hz+job)%2)
            if errors: break
        if errors: break
    if errors==0: boundaries()
    if errors==0: autonomy()
    print("Max y gap ",gap," max stance slip ",max_slide," max climb ",max_climb," arm ",max_arm," shin ",max_knee," lost ",n.falls)
    check(max_arm>19. and max_arm<=34.1 and max_knee>35. and max_knee<78.1,"climb leg/arm range")
    check(max_slide<.01,"stance slip")
    print("P16D_TEST_OK" if errors==0 else "P16D_TEST_FAILED"," checks=",checks," frames=",frames," errors=",errors)
    quit(0 if errors==0 else 1)
