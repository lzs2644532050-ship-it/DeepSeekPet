extends RefCounted

# Shared deterministic input for the headless checks, geometry samples and
# D3D12 A/B recording. This script is loaded only by the test harness.
const CASES:=["drag","spin","land","tail","seat","run"]
const LENGTH:=[174,168,132,138,234,174]
const ANGLES:=[0.,135.,-58.,162.,-112.,70.]
const RESTING:=[false,true,true,false,true,false]
const FPS:=60
var p
var start:=Vector2.ZERO
var i:=0
var level:=2

func tick() -> void:
    p.frame_time=1./FPS
    p.advance_idle(p.frame_time)
    p.frame_time=0.

func begin(pet,id: int,strength: int) -> void:
    p=pet
    i=id
    level=strength
    p.brain.enabled=false
    p.brain.auto_sleep=false
    p.follow_pointer=false
    p.nav.roam.replay=Vector2(-9900.,-9900.)
    p.secondary=level
    p.angular_velocity=0.
    p.set_tail(RESTING[i])
    p._turn_view(deg_to_rad(ANGLES[i]))
    p.set_expression(0)
    p.nav.cancel(p,0.)
    p._begin_clip(p.REST)
    p.dragging=false
    p.feedback.drive=Vector2.ZERO
    p.body.mode=p.Physics.Mode.FLOAT
    p.body.stop(Vector2(p.body.area.get_center())-Vector2(p.window.size)*.5)
    p.body.position.y=p.body.high.y
    if i==0: p.body.position.y-=280.
    if i==2: p.body.position.y-=525.
    p.body.grounded=i!=0 and i!=2
    start=p.body.position
    p._place()
    p.dynamics.interrupt()
    for k in 110: tick()
    # Each take starts at an identical phase, independent of capture speed.
    p.pose_clock=0.
    p.breath_time=0.
    p.blink_time=-1.93
    p.interval_index=0
    p.set_blink(0.)
    p.dynamics.undo(p.rig)
    p.dynamics=p.Dynamics.new()
    p.dynamics.bind(p)
    for k in 8: tick()

func advance(f: int) -> void:
    var t:=float(f)/FPS
    match i:
        0:
            if f>=10 and f<111:
                p.dragging=true
                var x:=245.*smoothstep(.16,.56,t)-491.*smoothstep(.65,1.25,t)+246.*smoothstep(1.31,1.79,t)
                var y:=57.*sin((t-.16)*6.5)*smoothstep(.16,.41,t)*(1.-smoothstep(1.45,1.79,t))
                var dest:=start+Vector2(x,y)
                p.feedback.drive=((dest-p.body.position)*FPS/(1300.*p.body.scale)).limit_length(1.)
                p.body.position=dest
            elif f==111:
                p.dragging=false
                p.feedback.drive=Vector2.ZERO
        1:
            var degrees:=135.+137.*smoothstep(.14,.81,t)-203.*smoothstep(1.,1.89,t)
            p._turn_view(deg_to_rad(degrees))
        2:
            if f==15:
                p.body.mode=p.Physics.Mode.GRAVITY
                p.body.launch(start,Vector2(320.,0.))
        3:
            if f==11 or f==30: p.react(p.Z.TAIL)
        4:
            if f==6: p.nav_clip(p.Clip.DOWN)
            if f==133: p.nav_clip(p.Clip.UP)
        5:
            if f==5: p.nav_clip(p.Clip.RUN)
    tick()
