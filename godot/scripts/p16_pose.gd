extends "res://scripts/p15_pose.gd"

# P15 builds the pose and owns the root offset. Fold additional pairs of
# steps into its steady middle cycle, preserving both half-steps at the ends.
const TURN_RATE:=.80
var planned := -1
var count := 0
var unit := 0.
var interval := 0.
var duration := 0.
var swing_time := 0.
var swing_fade := 0.

static func step_count(id: int,distance: float) -> int:
    var limit:float=PI/7. if id==Clip.TURN else STRIDE[id]
    var spans:=maxi(1,ceili(absf(distance)/limit-.00001))
    return spans+1 if spans%2 else spans+2

static func period(id: int) -> float:
    return (DURATIONS[id]-.25)/STEPS[id]/(TURN_RATE if id==Clip.TURN else 1.)

static func travel_time(id: int,distance: float) -> float:
    return .25+period(id)*step_count(id,distance)

func plan(id: int,distance: float) -> void:
    planned=id
    count=step_count(id,distance)
    unit=distance/(count-1)
    interval=period(id)
    duration=.25+interval*count

func _steps(pet: Node,id: int,t: float,amount: float) -> void:
    if planned!=id:
        super(pet,id,t,amount)
        return
    var u:=clampf((t+duration-DURATIONS[id]-.125)/interval,0.,count)
    var k:=mini(floori(u),count-1)
    var f:=u-float(k)
    var native:int=STEPS[id]
    var slot:=k if k==0 else (native-1 if k==count-1 else (2-k%2))
    var native_interval:float=(DURATIONS[id]-.25)/STEPS[id]
    super(pet,id,.125+native_interval*(slot+f),amount)
    var center:=u-.5
    if k==0: center=.5*f*f
    if k==count-1: center=count-1.-.5*(1.-f)*(1.-f)
    if id==Clip.TURN: heading=center*unit
    else: offset=center*unit

func _ik(pet: Node,suffix: String,delta: Vector3,pitch: float,yaw: float) -> void:
    if planned==Clip.TURN:
        var x:=half*(-1. if suffix=="_L" else 1.)
        var h:=yaw*unit/(PI/7.)
        delta.x+=x*(cos(h)-cos(yaw))
        delta.z=-x*sin(h)
        yaw=h
    elif planned in [Clip.WALK,Clip.RUN]:
        delta.z*=unit/STRIDE[planned]
    super(pet,suffix,delta,pitch,yaw)

func _turn(pet: Node,label: String,v: Vector3) -> void:
    if planned==Clip.TURN and label in ["HeadMain","Spine"]:
        v.y*=signf(unit)
    super(pet,label,v)

func _leg(pet: Node,label: String,q: Quaternion) -> void:
    if swing_fade>0. and pet.current_clip==Clip.SIT:
        var side:=1. if label.ends_with("_L") else -1.
        var wave:=maxf(0.,side*sin(swing_time*TAU/1.45))
        var angle:=-3.4 if label.begins_with("Thigh") else (1.35 if label.begins_with("Foot") else .65)
        q=Quaternion(Vector3.RIGHT,deg_to_rad(angle*wave*wave*swing_fade))*q
    super(pet,label,q)
