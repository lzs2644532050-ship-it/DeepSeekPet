extends "res://scripts/p15_pose.gd"

# Each half cycle transfers the weight to the opposite boot and lifts
# the free knee. Travel advances on the push, not during the grip change.
var phase_angle:=0.
var weight:=0.
var looking:=0.
var reach:=0.
var direction:=1.
var peak:=0.
var duration:=0.
var beats:=0
var down:=0.

func plan(height: float,edge: int,side: float) -> void:
    direction=side
    beats=clampi(roundi(height/(edge*.064)),3,14)
    duration=beats*.45
    phase_angle=0.
    weight=0.
    down=0.
    peak=height

func sample(t: float) -> float:
    var sec:=t-.38
    var u:=clampf(sec/duration,0.,1.)
    var v:=clampf((sec-duration-.92)/duration,0.,1.)
    down=smoothstep(.29,.92,sec-duration)
    weight=smoothstep(0.,.38,t)*(1.-smoothstep(0.,.42,sec-2.*duration-.92))
    looking=smoothstep(-.2,.36,sec-duration)*(1.-smoothstep(.55,1.,sec-duration))
    var steps:float=beats*(u-v)
    phase_angle=steps*PI
    reach=sin(phase_angle)
    var part:=fposmod(steps,1.)
    return peak*(floorf(steps)+smoothstep(.08,.94,part))/beats

func total() -> float:
    return .38+duration*2.+.92+.42

func pose(p) -> void:
    var a:=phase_angle
    var w:=weight
    var press:=pow(sin(a),2.)*w
    _shift(p,"Hips",Vector3(.030*reach*w,.018*press,-.030*w))
    _turn(p,"Hips",Vector3(1.,-3.*reach,2.*reach)*w)
    _turn(p,"Spine",Vector3(-2.2+1.6*press,4.*reach,2.1*reach)*w)
    _turn(p,"Chest",Vector3(-.8,5.*sin(a-.44),-2.2*reach)*w)
    _turn(p,"HeadMain",Vector3(lerpf(-5.,3.,down)+.92*sin(a-.55),-direction*(4.5+7.*looking),-2.2*reach)*w)
    _turn(p,"ScarfEnd",Vector3(-1.3*press,0.,4.*sin(a-.8)*w))
    _turn(p,"RearTips",Vector3(2.*w,0.,-4.*sin(a-.93)*w))
    for i in 2:
        var side:=-1. if i==0 else 1.
        var suffix:String=SIDE[i]
        var pull:=.5+.5*side*cos(a-.40)
        var knee:=.5-.5*side*cos(a+.32)
        _turn(p,"UpperArm"+suffix,Vector3(-11.-20.*pull,side*3.,side*(8.+2.*pull))*w)
        _turn(p,"Forearm"+suffix,Vector3(-10.-20.*pull,0.,side*6.)*w)
        _turn(p,"Palm"+suffix,Vector3(-7.-8.*pull,0.,side*6.)*w)
        _leg(p,"Thigh"+suffix,Quaternion(Vector3.RIGHT,deg_to_rad((-10.-51.*knee)*w)))
        _leg(p,"Shin"+suffix,Quaternion(Vector3.RIGHT,deg_to_rad((9.+34.*knee)*w)))
        _leg(p,"Foot"+suffix,Quaternion(Vector3.RIGHT,deg_to_rad((4.+22.*knee)*w)))
        _turn(p,"Tips"+suffix,Vector3(-2.2*w,0.,side*3.*sin(a-.8)*w))
        _turn(p,"Pom"+suffix,Vector3(4.*sin(a-1.),0.,side*(4.+2.*cos(a)))*w)
        var chain:="TailA" if i==0 else "TailB"
        for j in range(1,4):
            _turn(p,chain+str(j),Vector3(0.,3.*sin(a-.42*j),-side*j*(2.+1.1*cos(a-.53*j)))*w)
