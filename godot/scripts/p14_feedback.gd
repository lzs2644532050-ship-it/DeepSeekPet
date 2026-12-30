extends RefCounted

# A transient pose layer over P13. No scale changes and no changes to the
# character root or camera. Filtered velocities are in units of pet size.
const LAND_TIME := .58
var drive := Vector2.ZERO
var lean := Vector2.ZERO
var arms := Vector2.ZERO
var boots := Vector2.ZERO
var hair := Vector2.ZERO
var bob := Vector2.ZERO
var tail := Vector2.ZERO
var recoil := Vector2.ZERO
var puzzled := 0.
var surprised := 0.
var landing := 0.
var age := LAND_TIME
var saved := {}
var saved_positions := {}

func collide(normal: Vector2, speed: float) -> void:
    var force := clampf(speed/1350.,.08,1.)
    recoil = (recoil+normal*force).limit_length(1.)
    if normal==Vector2.UP:
        # Very small return drops must not restart a larger knee bend.
        if age>=.30 or force>landing:
            age = 0.
            landing = force

func busy() -> bool:
    return landing>0. or lean!=Vector2.ZERO or arms!=Vector2.ZERO or boots!=Vector2.ZERO \
        or hair!=Vector2.ZERO or bob!=Vector2.ZERO or tail!=Vector2.ZERO or recoil!=Vector2.ZERO \
        or puzzled>0. or surprised>0.

func _follow(v: Vector2, target: Vector2, rate: float, dt: float) -> Vector2:
    var value := v.lerp(target,1.-exp(-rate*dt))
    if target.is_zero_approx() and value.length_squared()<.000004: return Vector2.ZERO
    return value

func advance(dt: float, flight: Vector2, dragging: bool) -> void:
    var v := drive if dragging else flight*.58
    v = (v+recoil*.57).limit_length(1.)
    lean = _follow(lean,v,17.,dt)
    arms = _follow(arms,lean,13.,dt)
    boots = _follow(boots,lean,9.8,dt)
    hair = _follow(hair,lean,11.5,dt)
    bob = _follow(bob,hair,12.8,dt)
    tail = _follow(tail,boots,8.3,dt)
    recoil = _follow(recoil,Vector2.ZERO,9.5,dt)
    var speed := drive.length() if dragging else 0.
    var wide := smoothstep(.45,.90,speed)
    var unsure := smoothstep(.06,.36,speed)*(1.-wide)
    var weight := 1.-exp(-dt*(14. if dragging else 8.))
    surprised = lerpf(surprised,wide,weight)
    puzzled = lerpf(puzzled,unsure,weight)
    if surprised<.002 and wide==0.: surprised=0.
    if puzzled<.002 and unsure==0.: puzzled=0.
    age += dt
    if age>=LAND_TIME: landing=0.

func bend() -> float:
    return landing * smoothstep(0.,.095,age) * (1.-smoothstep(.125,.43,age))

func undo(pet: Node) -> void:
    # Remove exactly the previous layer, never reset the underlying P13 pose.
    for i in saved: pet.rig.set_bone_pose_rotation(i,saved[i])
    for i in saved_positions: pet.rig.set_bone_pose_position(i,saved_positions[i])
    saved.clear()
    saved_positions.clear()

func _turn(pet: Node, label: String, v: Vector3) -> void:
    if v.is_zero_approx(): return
    var i: int = pet.joints[label]
    var rig: Skeleton3D = pet.rig
    var original := rig.get_bone_pose_rotation(i)
    saved[i] = original
    var rest := rig.get_bone_rest(i).basis.get_rotation_quaternion()
    var axis := rig.get_bone_global_rest(i).basis.inverse()*v
    var change := (rest.inverse()*original*Quaternion(axis.normalized(),deg_to_rad(v.length()))).normalized()
    if change.w<0.: change = -change
    var limit := deg_to_rad(float(pet.limits[label]))
    if change.get_angle()>limit: change=Quaternion.IDENTITY.slerp(change,limit/change.get_angle())
    rig.set_bone_pose_rotation(i,(rest*change).normalized())

func _sink(pet: Node, label: String, depth: float) -> void:
    if depth==0.: return
    var i: int = pet.joints[label]
    var rig: Skeleton3D = pet.rig
    var original := rig.get_bone_pose_position(i)
    saved_positions[i] = original
    var parent := rig.get_bone_parent(i)
    var down := rig.get_bone_global_rest(parent).basis.inverse()*Vector3.DOWN
    rig.set_bone_pose_position(i,original+down*depth)

func apply(pet: Node) -> void:
    if not busy(): return
    var crouch := bend()
    var ripple := landing * sin(PI*clampf((age-.085)/.46,0.,1.))
    var screen: Vector3 = pet.rig.global_basis.inverse()*pet.camera.global_basis.z
    var tilt := lean.x*3.15
    _turn(pet,"Spine",screen*tilt+Vector3(1.65*crouch+lean.y*.72,0.,0.))
    _turn(pet,"Chest",screen*(1.05*lean.x))
    _turn(pet,"HeadMain",Vector3(lean.y*.65+crouch*.46,0.,-.4*lean.x))
    _turn(pet,"ScarfEnd",Vector3(-2.2*(lean.length()+crouch),0.,0.))
    # Solve the two-link sagittal bend from the actual rest lengths. The
    # ankle stays under its hip; the foot's net pitch is zero on landing.
    var a := pet.rig.get_bone_rest(pet.joints.Shin_L).origin.length() as float
    var b := pet.rig.get_bone_rest(pet.joints.Foot_L).origin.length() as float
    # Leave clearance between the boot cuffs and their bows.
    var thigh := 4.60*crouch
    var shin := rad_to_deg(asin(clampf(a/b*sin(deg_to_rad(thigh)),-1.,1.)))
    _sink(pet,"Hips",a*(1.-cos(deg_to_rad(thigh)))+b*(1.-cos(deg_to_rad(shin))))
    _sink(pet,"Spine",.025*crouch)
    _sink(pet,"Chest",.016*crouch)
    _sink(pet,"NeckBase",.007*crouch)
    var airborne := 1.-crouch
    for sign_x in [-1.,1.]:
        var suffix := "_L" if sign_x<0. else "_R"
        _turn(pet,"Thigh"+suffix,Vector3(-thigh,0.,-3.9*boots.x*airborne))
        _turn(pet,"Shin"+suffix,Vector3(thigh+shin+3.5*boots.y*airborne,0.,-1.6*boots.x*airborne))
        _turn(pet,"Foot"+suffix,Vector3(-shin-4.*boots.y*airborne,0.,2.5*boots.x*airborne))
        var spread := 4.1*arms.length()+4.4*crouch
        _turn(pet,"UpperArm"+suffix,Vector3(-.12*spread,0.,sign_x*spread-1.9*arms.x))
        _turn(pet,"SideLock"+suffix,Vector3(-.35*spread,0.,sign_x*.07*spread))
        _turn(pet,"Forearm"+suffix,Vector3(-1.4*arms.y,0.,sign_x*spread*.55-1.8*arms.x))
        _turn(pet,"Palm"+suffix,Vector3(0.,0.,-4.5*arms.x))
        # The inner wave on the long-scarf side passes behind the hem.
        if suffix=="_R": _turn(pet,"Locks_R",Vector3(1.15*lean.length(),0.,0.))
        _turn(pet,"Tips"+suffix,Vector3(.48*hair.y,0.,-2.6*hair.x+sign_x*1.5*ripple))
        _turn(pet,"Pom"+suffix,Vector3(-1.5*bob.y,0.,-5.*bob.x+sign_x*2.4*ripple))
    _turn(pet,"RearTips",Vector3(.7*hair.y,0.,-1.6*hair.x))
    for variant in ["A","B"]:
        var side := -1. if variant=="A" else 1.
        var wave := .50*tail.y+.60*absf(tail.x)+.84*ripple
        _turn(pet,"Tail"+variant+"1",Vector3(0.,-2.2*tail.x,side*1.7*wave))
        _turn(pet,"Tail"+variant+"2",Vector3(0.,-2.9*tail.x,side*3.5*wave))
        _turn(pet,"Tail"+variant+"3",Vector3(0.,-3.*tail.x,side*6.8*wave))

func face(pet: Node) -> void:
    if pet.expression!=0 or (surprised==0. and puzzled==0.): return
    var room := maxf(0.,1.-pet.action.rest-pet.action.joy-pet.motion.face.y-pet.motion.face.z)
    var lid := maxf(pet.blink,pet.motion.face.x)
    for part in pet.face_parts:
        var brow: bool = String(part.name).begins_with("Brow")
        var mouth: bool = part.name in [&"Smile",&"Tongue"]
        if brow or mouth:
            var worry: int = part.find_blend_shape_by_name("Worried")
            if worry>=0: part.set_blend_shape_value(worry,room*puzzled*(.82 if brow else .55))
        var surprise: int = part.find_blend_shape_by_name("Surprise")
        if surprise>=0:
            var base: float = part.get_blend_shape_value(surprise)
            var amount := room*surprised*(1. if brow or mouth else 1.-lid)
            part.set_blend_shape_value(surprise,clampf(base+amount,0.,1.))
    pet.lid_surface.sync_face()
