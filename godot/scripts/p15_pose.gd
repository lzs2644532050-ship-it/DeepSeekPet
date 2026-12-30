extends "res://scripts/p14_feedback.gd"

# Local pose layer on the versioned P15 skeleton. The parent provides the
# rest-frame rotations, angle envelopes and non-destructive undo buffer.
enum Clip { WALK, RUN, TURN, DOWN, SIT, UP, DOZE, SLEEP, WAKE, STRETCH }
const NAMES := ["Walk","Run","TurnAround","SitDown","Sitting","StandUp","Doze","SleepSit","WakeUp","Stretch"]
const LABELS := ["走路","小跑","转身","坐下","坐姿","起身","打瞌睡","坐姿睡眠","醒来","伸懒腰"]
const DURATIONS := [2.50,2.25,2.25,1.75,3.,1.50,3.,3.5,1.75,2.75]
const STEPS := [6,10,8]
const STRIDE := [.164,.224,0.]
const SIDE := ["_L","_R"]
var thigh := 0.
var calf := 0.
var ankle_y := 0.
var half := 0.
var heel := PackedVector3Array()
var drape: Array[MeshInstance3D]=[]
var fins: Array[MeshInstance3D]=[]
var socks: Array[MeshInstance3D]=[]
var sock_fit:=0.
var offset:=0.
var heading:=0.
var contact:=-1
var seat:=0.
var closed:=0.
var joy:=0.
var folded:=0.
var cloth:=0.
var phase:=0.
var max_hinge_error:=0.

func bind(pet: Node) -> void:
    var sk: Skeleton3D=pet.rig
    thigh=sk.get_bone_rest(pet.joints.Shin_L).origin.length()
    calf=sk.get_bone_rest(pet.joints.Foot_L).origin.length()
    half=absf(sk.get_bone_global_rest(pet.joints.Thigh_L).origin.x)
    ankle_y=sk.get_bone_global_rest(pet.joints.Foot_L).origin.y
    heel=Transform3D(sk.get_bone_global_rest(pet.joints.Foot_L).basis,Vector3.ZERO) * (pet.soles[pet.joints.Foot_L] as PackedVector3Array)
    # Body correctives must not be overwritten by P8 face/eye updates.
    for item in pet.face_parts.duplicate():
        if item.find_blend_shape_by_name("SeatDrape")>=0: drape.append(item)
        elif item.find_blend_shape_by_name("SeatTail")>=0: fins.append(item)
        elif item.find_blend_shape_by_name("SockFit")>=0: socks.append(item)
        else: continue
        pet.face_parts.erase(item)

func _shift(pet: Node,label: String,v: Vector3) -> void:
    var sk: Skeleton3D=pet.rig
    var i:int=pet.joints[label]
    var old:=sk.get_bone_pose_position(i)
    saved_positions[i]=old
    var parent:=sk.get_bone_parent(i)
    sk.set_bone_pose_position(i,old+sk.get_bone_global_rest(parent).basis.inverse()*v)

func _leg(pet: Node,label: String,q: Quaternion) -> void:
    # Keep independent hinge stops in addition to P8's scalar envelope.
    var sk: Skeleton3D=pet.rig
    var i:int=pet.joints[label]
    var rest:=sk.get_bone_rest(i).basis.get_rotation_quaternion()
    var axes:=sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
    var local:=(axes.inverse()*q*axes).normalized()
    var e:=Basis(local).get_euler(EULER_ORDER_XYZ)
    if label.begins_with("Foot"):
        sock_fit=maxf(sock_fit,smoothstep(0.,.165,e.length()))
    var lo:=-99.
    var hi:=20.
    var side:=20.
    if label.begins_with("Shin"):
        lo=-2.
        hi=77.
        side=18.
    elif label.begins_with("Foot"):
        lo=-39.
        hi=27.
        side=15.
    var limited:=(e*(180./PI)).clamp(Vector3(lo,-side,-side),Vector3(hi,side,side))
    max_hinge_error=maxf(max_hinge_error,(limited-e*(180./PI)).length())
    saved[i]=sk.get_bone_pose_rotation(i)
    sk.set_bone_pose_rotation(i,(rest*Basis.from_euler(limited*(PI/180.),EULER_ORDER_XYZ).get_rotation_quaternion()).normalized())

func _ik(pet: Node,suffix: String,delta: Vector3,pitch: float,yaw: float) -> void:
    # Resolve the foot in a plane through hip and ankle, then compensate
    # the support sole for lateral weight shift and the heading of the turn.
    var reach:=clampf(delta.length(),absf(thigh-calf)+.00001,thigh+calf)
    var roll:=atan2(delta.x,-delta.y)
    var alpha:=atan2(delta.z,Vector2(delta.x,delta.y).length())+acos(clampf(
        (thigh*thigh+reach*reach-calf*calf)/(2.*thigh*reach),-1.,1.))
    var beta:=acos(clampf((reach*reach-thigh*thigh-calf*calf)/(2.*thigh*calf),-1.,1.))
    var a:=Quaternion(Vector3.BACK,roll)*Quaternion(Vector3.RIGHT,-alpha)
    var b:=Quaternion(Vector3.RIGHT,beta)
    var target:=Quaternion(Vector3.UP,yaw)*Quaternion(Vector3.RIGHT,pitch)
    _leg(pet,"Thigh"+suffix,a)
    _leg(pet,"Shin"+suffix,b)
    _leg(pet,"Foot"+suffix,(a*b).inverse()*target)

func _station(i: int,n: int) -> float:
    if i<=0: return 0.
    if i>=n-1: return float(n-1)
    return float(i)

func _steps(pet: Node,id: int,t: float,amount: float) -> void:
    var run:=id==Clip.RUN
    var turn:=id==Clip.TURN
    var n:int=STEPS[id]
    var stride:float=STRIDE[id]
    var u:=clampf((t-.125)/(DURATIONS[id]-.25),0.,1.)*n
    var k:=mini(floori(u),n-1)
    var f:=u-k
    phase=u*PI
    var pulse:=sin(f*PI)
    var blend:=smoothstep(0.,.76,u)*smoothstep(0.,.76,n-u)
    var center:=u-.5
    if k==0: center=.5*f*f
    if k==n-1: center=n-1.-.5*(1.-f)*(1.-f)
    var arc:=PI/(n-1.) if turn else 0.
    heading=center*arc
    offset=stride*center
    var lean:=-sin(phase)*(.025 if run else .018)*amount
    var load:=.003 if turn else (.021 if run else .011)
    var drop:=(load*(1.-.78*pulse*pulse)+.002)*smoothstep(0.,.43,u)*smoothstep(0.,.43,n-u)*amount
    _shift(pet,"Hips",Vector3(lean,-drop,0.))
    contact=k%2 if f>.0001 and f<.9999 else -1
    for side in 2:
        var swing:=side!=k%2
        var foot:=float(k)
        if swing:
            foot=lerpf(_station(k-1,n),_station(k+1,n),smoothstep(0.,1.,f))
        var h:=(foot-center)*arc*amount
        var x:=half*(-1. if side==0 else 1.)
        var up:=pulse*pulse*amount if swing else 0.
        # The closing half-stride gathers the feet under the hips. A lower
        # arc here leaves ankle clearance as the trailing shoe catches up.
        var run_height:=.047 if k==n-1 else .057
        var rise:=up*(run_height if run else (.032 if turn else .039))
        var pitch:=deg_to_rad(up*(2.5+4.7*cos(f*PI))) if not turn else 0.
        var delta:=Vector3(x*(cos(h)-1.)-lean,-thigh-calf+drop+rise,(foot-center)*stride*amount-x*sin(h))
        _ik(pet,SIDE[side],delta,pitch,h)
    var drive:=blend*amount
    var swing_size:=1. if run else (.54 if turn else .73)
    var wave:=sin(phase-.60)*drive
    var lead:=1. if turn else 0.
    _turn(pet,"Spine",Vector3(2.55 if run else .88,1.4*lead,0.)*drive+Vector3(0.,0.,1.31*wave))
    _turn(pet,"HeadMain",Vector3(-.84*drive,3.6*lead*drive,-.94*wave))
    _turn(pet,"ScarfEnd",Vector3(-1.*drive,0.,1.45*drive+.42*wave))
    for i in 2:
        var sign_x:=-1. if i==0 else 1.
        var beat:=sign_x*cos(phase-.21)
        # Bring the left mitten forward from the elbow so the shoulder
        # seam stays behind the short scarf fringe, even at full speed.
        var arm:=(beat*2.75+.45)*swing_size*drive
        _turn(pet,"UpperArm"+SIDE[i],Vector3(arm,0.,sign_x*6.2*drive))
        _turn(pet,"Forearm"+SIDE[i],Vector3((sign_x*cos(phase-.54)*6.8-4.2)*swing_size*drive,0.,sign_x*2.*drive))
        _turn(pet,"Palm"+SIDE[i],Vector3(0.,0.,sign_x*3.6*wave))
        _turn(pet,"SideLock"+SIDE[i],Vector3(-3.45*drive,0.,sign_x*1.17*drive))
    _secondary(pet,drive,phase,swing_size)
    cloth=.135*drive
    folded=drop/.37

func _secondary(pet: Node,drive: float,angle: float,amp: float) -> void:
    var sway:=sin(angle-.8)*drive*amp
    for i in 2:
        var sign_x:=-1. if i==0 else 1.
        _turn(pet,"Tips"+SIDE[i],Vector3(.82*drive,0.,sign_x*.67*drive+2.1*sway))
        _turn(pet,"Pom"+SIDE[i],Vector3(-1.4*drive,0.,sin(angle-1.22)*4.2*drive*amp))
        var key:="Tail"+("A" if i==0 else "B")
        for j in range(1,4):
            var beat:=sin(angle-.47*j-.38)*amp
            _turn(pet,key+str(j),Vector3(0.,beat*(1.+j*.8),-sign_x*(.82+.72*beat)*j)*drive)
    _turn(pet,"RearTips",Vector3(.56*drive,0.,-sway*1.8))

func _seat(pet: Node,p: float,id: int,t: float,clock: float,amount:=1.) -> void:
    seat=p
    var a:=deg_to_rad(94.*smoothstep(0.,.86,p))
    var g:=deg_to_rad(80.*smoothstep(.28,1.,p)-17.*smoothstep(0.,.27,p)*(1.-smoothstep(.27,.6,p)))
    var toes:=maxf(g,0.)*.80
    # Place the actual heel at height zero throughout the foot roll.
    var ground:=0.
    for v in heel: ground=maxf(ground,-v.y*cos(toes)-v.z*sin(toes))
    var drop:=thigh*(1.-cos(a))+calf*(1.-cos(g))+ankle_y-ground
    _shift(pet,"Hips",Vector3(0.,-drop,0.))
    cloth=smoothstep(.222,.79,p)
    folded=clampf(drop/.399,0.,1.)
    var weight:=smoothstep(0.,.68,p)
    var breathe:=sin(TAU*clock/3.5)*weight
    var nod:=0.
    var reach:=0.
    var roll:=0.
    var yawn:=0.
    match id:
        Clip.DOZE:
            var dip:=smoothstep(.18,.98,t)*(1.-smoothstep(1.02,1.5,t))
            var sink:=smoothstep(1.34,2.85,t)
            nod=3.35*dip+4.55*sink
            closed=.96*dip+sink
            roll=-1.28*dip-.88*sink
        Clip.SLEEP:
            closed=1.
            nod=4.55+.40*breathe
            roll=-.88
        Clip.WAKE:
            var slow:=1.-smoothstep(.15,1.46,t)
            closed=1.-smoothstep(.19,.86,t)+.92*smoothstep(.89,1.04,t)*(1.-smoothstep(1.05,1.37,t))
            nod=4.55*slow-1.1*smoothstep(.67,1.19,t)*(1.-smoothstep(1.19,1.7,t))
            roll=-.88*slow
        Clip.STRETCH:
            reach=smoothstep(.10,1.,t)*(1.-smoothstep(1.43,2.6,t))
            closed=smoothstep(.48,.93,t)*(1.-smoothstep(1.47,2.17,t))
            nod=-1.75*reach
            joy=.77*reach
            yawn=sin(reach*PI)*.87
    # Keep the current head and arm gestures through the start of a grab.
    # The lower body returns along the seated path with both heels supported.
    nod*=amount
    reach*=amount
    roll*=amount
    yawn*=amount
    var effort:=sin(p*PI)
    nod+=1.98*effort
    var neck:=nod+.18*breathe
    _turn(pet,"Spine",Vector3(1.42*effort+.17*nod,0.,0.))
    _turn(pet,"HeadMain",Vector3(neck,0.,roll))
    _turn(pet,"ScarfEnd",Vector3(-1.2*effort,0.,0.))
    for i in 2:
        var sign_x:=-1. if i==0 else 1.
        var suffix:String=SIDE[i]
        _shift(pet,"Thigh"+suffix,Vector3(sign_x*.04*smoothstep(0.,.8,p),0.,.147*smoothstep(.44,.89,p)))
        _leg(pet,"Thigh"+suffix,Quaternion(Vector3.RIGHT,-a))
        _leg(pet,"Shin"+suffix,Quaternion(Vector3.RIGHT,a-g))
        _leg(pet,"Foot"+suffix,Quaternion(Vector3.RIGHT,g-toes))
        var lift:=7.*smoothstep(.12,.76,p)+11.8*reach+3.5*effort
        _turn(pet,"UpperArm"+suffix,Vector3(-2.62*reach-.52*effort,0.,sign_x*lift))
        _turn(pet,"Forearm"+suffix,Vector3(-6.*reach-2.2*effort,0.,sign_x*10.*reach))
        _turn(pet,"Palm"+suffix,Vector3(0.,0.,sign_x*(7.*reach+yawn)))
        _turn(pet,"SideLock"+suffix,Vector3(-neck-3.1*reach-.86*weight,0.,sign_x*reach-roll))
    _secondary(pet,weight,clock*TAU/3.5,.30+.22*effort)

func evaluate(pet: Node,id: int,t: float,clock: float,amount:=1.,seat_override:=-1.) -> void:
    offset=0.
    heading=0.
    closed=0.
    joy=0.
    cloth=0.
    folded=0.
    seat=0.
    sock_fit=0.
    contact=-1
    if seat_override>=0.:
        _seat(pet,seat_override,id,t,clock,amount)
    elif id in [Clip.WALK,Clip.RUN,Clip.TURN]:
        _steps(pet,id,t,amount)
    elif id>=Clip.DOWN:
        var p:=1.
        if id==Clip.DOWN: p=smoothstep(.06,1.68,t)
        if id==Clip.UP: p=1.-smoothstep(.08,1.43,t)
        _seat(pet,p,id,t,clock)
    for part in drape: part.set_blend_shape_value(0,cloth)
    for part in fins: part.set_blend_shape_value(0,folded)
    for part in socks: part.set_blend_shape_value(0,sock_fit)
