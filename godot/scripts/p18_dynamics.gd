extends RefCounted

# Camera-space motion of a rigid reference on the head or hips excites a
# chain of damped angular springs. All torques and angles are in rest axes.
const LEVELS:=["关闭","轻柔","标准","明显"]
const GAIN:=[0.,.58,1.,1.38]
const STEP:=1./120.
const GAP:=.16
const CLEARANCE:=.010
const MAX_TRAVEL:=24. # rig units / second, before filtering

class Link:
    enum Fit { FREE, LOCK, TIP, FRINGE, POM, FIN }
    var fit:=Fit.FREE
    var side:=1.
    var index:int
    var rest:Quaternion
    var local:Basis
    var limit:float
    var spring:float
    var damping:float
    var follow:float
    var size:Vector3
    var angle:=Vector3.ZERO
    var rate:=Vector3.ZERO
    var original:Quaternion
    var posed:Quaternion

    func _init(p,label: String,hz: float,ratio: float,amplitude: Vector3,carry: float):
        if label.ends_with("_L"): side=-1.
        if label.begins_with("Locks_"): fit=Fit.LOCK
        if label.begins_with("Tips_"): fit=Fit.TIP
        if label.begins_with("SideLock_"): fit=Fit.FRINGE
        if label.begins_with("Pom_"): fit=Fit.POM
        if label.begins_with("TailA"): fit=Fit.FIN
        index=p.joints[label]
        rest=p.rig.get_bone_rest(index).basis.get_rotation_quaternion()
        local=p.rig.get_bone_global_rest(index).basis.inverse()
        limit=deg_to_rad(p.limits[label])
        spring=TAU*hz
        damping=2.*ratio*spring
        size=amplitude
        follow=carry

    # Semi-implicit Euler. The child receives some of the previous link's
    # actual displacement, so a reversal reaches the end of a chain last.
    func step(force: Vector3,parent: Vector3,h: float) -> void:
        var target:=force.lerp(parent,follow)
        rate+=((target-angle)*(spring*spring)-rate*damping)*h
        angle+=rate*h
        if angle.length_squared()<1.e-10 and rate.length_squared()<1.e-8 and target.is_zero_approx():
            angle=Vector3.ZERO
            rate=Vector3.ZERO

    # Asymmetric clearance in model axes (degrees). At the hood seam the
    # upper lock can roll inward, the free tip can fan out. The scarf curl
    # and the ball may move away from the cheek but not through the coat.
    func fit_offset(v: Vector3) -> Vector3:
        var outward:=v.z*side
        match fit:
            Fit.LOCK:
                # The right wave has a little more space below the fleece.
                v.z=side*clampf(outward,-.54,.36 if side>0. else 0.)
                v.y=side*maxf(0.,v.y*side)
                v.x=clampf(v.x,-.20,.18)
            Fit.TIP:
                # Reserve space above the raised right tail when braking.
                v.z=side*clampf(outward,-2.85,3.2 if side>0. else 7.6)
                v.x=maxf(-.36,v.x)
            Fit.FRINGE:
                v.z=side*maxf(outward,0.)
                v.x=minf(v.x,0.)
            Fit.POM:
                v.z=side*maxf(-3.75,outward)
                v.x=minf(v.x,3.2)
            Fit.FIN:
                # The raised A fluke tucks behind the long right locks.
                if v.z>0.: v.z*=.68
                v.y=maxf(v.y,maxf(v.z,0.))
        return v

    func rotate(sk: Skeleton3D,gain: float) -> void:
        original=sk.get_bone_pose_rotation(index)
        var axis:=local*fit_offset(size*angle.limit_length(1.12)*gain)
        var a:=axis.length()
        if a<.0001:
            posed=original
            return
        var change:Quaternion=(rest.inverse()*original*Quaternion(axis/a,deg_to_rad(a))).normalized()
        if change.w<0.: change=-change
        var radians:=change.get_angle()
        if radians>limit: change=Quaternion.IDENTITY.slerp(change,limit/radians)
        posed=(rest*change).normalized()

class Chain:
    var upper:bool
    var probe:Vector3
    var direction:Vector3
    var links:Array[Link]=[]
    var previous:=Vector3.ZERO
    var velocity:=Vector3.ZERO
    var gravity:=Vector3.ZERO
    var sample:=Vector3.ZERO
    var mount:=-1
    var inverse_bind:Transform3D

    func _init(head: bool,point: Vector3,lever: Vector3):
        upper=head
        probe=point
        direction=lever.normalized()

    func drive(t: Transform3D,translation: Vector3,dt: float,cut: bool,sk: Skeleton3D,view: Transform3D) -> void:
        var pos:=t*probe
        # Sample the authored start of a tail flap before applying physics.
        # Deliberate motion of the proximal links can excite the fin even
        # during a tap with stationary hips. Never feed back the solved tip.
        if mount>=0:
            var driven:=view*sk.get_bone_global_pose(mount)*inverse_bind*probe
            pos=pos.lerp(driven,.62)
        # Convert measured screen motion back into the moving attachment's
        # axes. A half-turn thus reverses lateral swing in model coordinates.
        var axes:=t.basis.transposed()
        sample=(axes*((pos-previous+translation)/dt)).limit_length(17.) if not cut else Vector3.ZERO
        gravity=axes*Vector3.DOWN-Vector3.DOWN
        previous=pos
        if cut: velocity=Vector3.ZERO

    func step(h: float,impulse: Vector3) -> void:
        var delta:=(sample-velocity)*(1.-exp(-27.*h))
        velocity+=delta
        # Air drag, inertial acceleration, world gravity and collision impulse.
        # A smooth saturation keeps abrupt changes from pinning a joint.
        var load:=gravity*.94-velocity*.135-delta*(.006/h)+impulse
        var force:=direction.cross(load)
        var current_force:=force/sqrt(1.+force.length_squared())
        var parent:=Vector3.ZERO
        for link in links:
            link.step(current_force,parent,h)
            parent=link.angle

var chains:Array[Chain]=[]
var links:Array[Link]=[]
var lower:Chain
var hip:int
var head:int
var hip_inv:Transform3D
var head_inv:Transform3D
var low_rest:PackedVector3Array
var low_seat:PackedVector3Array
var last_pos:=Vector2.ZERO
var last_angle:=0.
var last_edge:=0
var last_screen:Rect2i
var elapsed:=0.
var impact:=Vector3.ZERO
var gain:=1.
var replacement:=1.
var cut:=true
var applied:=false
var contact:=1.
var substeps:=0

func _chain(head_mount: bool,point: Vector3,lever: Vector3) -> Chain:
    var c:=Chain.new(head_mount,point,lever)
    chains.append(c)
    return c

func _link(p,c: Chain,key: String,f: float,ratio: float,size: Vector3,carry:=0.) -> void:
    var link:=Link.new(p,key,f,ratio,size,carry)
    c.links.append(link)
    links.append(link)

func bind(p) -> void:
    var sk:Skeleton3D=p.rig
    head=p.joints.HeadMain
    hip=p.joints.Hips
    hip_inv=sk.get_bone_global_rest(hip).affine_inverse()
    head_inv=sk.get_bone_global_rest(head).affine_inverse()
    gain=GAIN[p.secondary]
    replacement=1. if p.secondary else 0.
    # Upper anchors stay close to the coat. Greater freedom is reserved for
    # the ends of the hair, away from the face, sleeves and long scarf.
    for i in 2:
        var side:float=-1. if i==0 else 1.
        var suffix:String=p.Pose.SIDE[i]
        var tips:=sk.get_bone_global_rest(p.joints["Tips"+suffix]).origin
        var lock:=_chain(true,tips+Vector3(0.,-.30,0.),Vector3(.28*side,-1.,-.34))
        _link(p,lock,"Locks"+suffix,4.05,.74,Vector3(.34,.36,.84))
        _link(p,lock,"Tips"+suffix,2.82,.56,Vector3(2.3,2.,6.3),.48)
        var fringe:=_chain(true,Vector3(.54*side,1.48,.18),Vector3(-.12*side,-1.,.11))
        _link(p,fringe,"SideLock"+suffix,4.25,.74,Vector3(.62,.48,1.10))
        var ball:=_chain(true,p.pieces["Snowball"+suffix].get_aabb().get_center(),Vector3(.10*side,-1.,.08))
        _link(p,ball,"Pom"+suffix,2.62,.51,Vector3(7.1,2.,10.1))
    var back:=_chain(true,Vector3(0.,1.,-.71),Vector3(0.,-1.,-.42))
    _link(p,back,"RearLocks",3.58,.74,Vector3(.38,.27,.36))
    _link(p,back,"RearTips",2.37,.61,Vector3(1.9,1.1,5.8),.52)
    for variant in ["A","B"]:
        var stem:String="Tail"+variant
        var end:=sk.get_bone_global_rest(p.joints[stem+"3"]).origin
        var c:=_chain(false,end,end-sk.get_bone_global_rest(p.joints[stem+"0"]).origin)
        _link(p,c,stem+"0",4.62,.78,Vector3(.85,1.50,.97))
        _link(p,c,stem+"1",3.93,.69,Vector3(1.4,3.75,2.72),.32)
        _link(p,c,stem+"2",3.12,.61,Vector3(1.95,5.35,4.38),.50)
        _link(p,c,stem+"3",2.46,.53,Vector3(2.65,7.85,7.2),.66)
        c.mount=c.links[1].index
        c.inverse_bind=sk.get_bone_global_rest(c.mount).affine_inverse()
        if variant=="B": lower=c
    # P15 binds this fluke rigidly to TailB3. The SeatTail shape uses
    # normalized (absolute) positions. Read both once from the CPU mesh.
    var mesh:Mesh=p.pieces.RestingFlukeLow.mesh
    var inv:=sk.get_bone_global_rest(p.joints.TailB3).affine_inverse()
    low_rest=inv*(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
    low_seat=inv*(mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX] as PackedVector3Array)

func interrupt() -> void:
    cut=true
    impact=Vector3.ZERO
    elapsed=0.

func collide(normal: Vector2,approach: float,scale_factor: float) -> void:
    # A downward-moving anchor stops at the surface. The loose parts
    # continue downward before the spring pulls them back up.
    impact=(impact+Vector3(-normal.x,normal.y,0.)*clampf(approach/(1120.*scale_factor),0.,1.)).limit_length(1.3)

func prepare(level: int,dt: float) -> void:
    replacement=move_toward(replacement,1. if level else 0.,dt*4.5)
    gain=move_toward(gain,GAIN[level],dt*5.8)

func undo(sk: Skeleton3D) -> void:
    if not applied: return
    for link in links:
        if link.posed!=link.original: sk.set_bone_pose_rotation(link.index,link.original)
    applied=false

func _bottom(t: Transform3D,fold: float) -> float:
    var y:=INF
    for v in t*low_rest: y=minf(y,v.y)
    if fold==0.: return y
    var seated:=INF
    for v in t*low_seat: seated=minf(seated,v.y)
    # Interpolating the two minima is conservative between the morphs.
    return lerpf(y,seated,fold)

func _fluke(sk: Skeleton3D,w: float,fold: float) -> float:
    var t:=sk.get_bone_global_pose(hip)
    for link in lower.links:
        var q:=link.original.slerp(link.posed,w)
        t*=Transform3D(Basis(q),sk.get_bone_pose_position(link.index))
    return _bottom(t,fold)

func _support(sk: Skeleton3D,fold: float) -> void:
    contact=1.
    if _fluke(sk,1.,fold)>=CLEARANCE: return
    var floor_y:=minf(CLEARANCE,_fluke(sk,0.,fold))
    # Keep any deliberate P15/P17 rotation. Reduce only the additional
    # deflection, sharing the correction across the four joints.
    var hi:=1.
    contact=0.
    for i in 6:
        var mid:=(hi+contact)*.5
        if _fluke(sk,mid,fold)>=floor_y: contact=mid
        else: hi=mid
    for link in lower.links: link.posed=link.original.slerp(link.posed,contact)

func advance(p,dt: float) -> void:
    if dt<=0.: return
    var sk:Skeleton3D=p.rig
    var edge:int=p.window.size.y
    var angle:float=p.pivot.rotation.y
    var distance:Vector2=(p.body.position-last_pos)*p.camera.size/maxi(1,edge)
    var travel:=Vector3(distance.x,-distance.y,0.)
    var turn:=absf(angle_difference(last_angle,angle))
    var reset:bool=cut or dt>GAP or edge!=last_edge or p.body.area!=last_screen or \
        travel.length()>maxf(.55,MAX_TRAVEL*dt) or turn>maxf(.42,14.*dt)
    last_pos=p.body.position
    last_angle=angle
    last_screen=p.body.area
    last_edge=edge
    cut=false
    var view:Transform3D=p.camera.global_transform.affine_inverse()*sk.global_transform
    var upper:=view*sk.get_bone_global_pose(head)*head_inv
    var base:=view*sk.get_bone_global_pose(hip)*hip_inv
    for c in chains: c.drive(upper if c.upper else base,travel,dt,reset,sk,view)
    if reset: impact=Vector3.ZERO
    elapsed+=minf(dt,.10)
    var local_hit:=view.basis.transposed()*impact
    while elapsed+1.e-10>=STEP:
        for c in chains: c.step(STEP,local_hit)
        local_hit*=.86
        elapsed-=STEP
        substeps+=1
    impact=view.basis*local_hit
    if gain==0.: return
    # During a strong head turn, keep the waves that fall over the cuffs
    # close to the authored pose. This uses relative yaw, not camera yaw.
    var head_turn:=absf((base.basis.transposed()*upper.basis.z).x)
    var room:=1.-.86*smoothstep(.13,.37,head_turn)
    for link in links:
        var side_lock:=link.fit==Link.Fit.TIP or link.fit==Link.Fit.LOCK
        link.rotate(sk,gain*room if side_lock else gain)
    _support(sk,p.steps.folded)
    for link in links:
        if link.posed!=link.original:
            sk.set_bone_pose_rotation(link.index,link.posed)
            applied=true
