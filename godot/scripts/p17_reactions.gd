extends "res://scripts/p15_pose.gd"

const Pick=preload("res://scripts/p17_pick.gd")
const Z=Pick.Zone
const COOLDOWN:=[0.,.10,.55,.34,.34,.44,.30,.30,.55,.65,.11]
const CHAIN:=.82
const SPAN:=1.58
var elapsed:={}
var last:={}
var previous:=Z.NONE
var clock:=0.
var face_name:=""
var face_age:=0.
var face_mix:=0.
var glance:=Vector2.ZERO
var strength:=1.
var cancelling:=false
var armature:={}
var profile:={}
var times:=0
var chains:=0

# A private Skin for each moving group. Its original vertex indices still
# refer to the same bind slot. Redistribute that slot to a child joint with
# an inverse bind about the attachment point. Shared GLB data stays read-only.
func attachment(p,label: String,parent: String,pivot: Vector3,limit: float,parts: Array) -> void:
    var rig:Skeleton3D=p.rig
    var root:=rig.find_bone(parent)
    var rest:=Transform3D(Basis.IDENTITY,pivot)
    var j:=rig.add_bone(label)
    rig.set_bone_parent(j,root)
    rig.set_bone_rest(j,rig.get_bone_global_rest(root).affine_inverse()*rest)
    rig.reset_bone_pose(j)
    p.joints[label]=j
    p.limits[label]=limit
    armature[label]=j
    var skin:Skin=p.pieces[parts[0]].skin.duplicate()
    var slot:=-1
    for i in skin.get_bind_count():
        if skin.get_bind_name(i)==parent: slot=i
    assert(slot>=0)
    skin.set_bind_name(slot,label)
    skin.set_bind_pose(slot,rest.affine_inverse())
    for key in parts:
        p.pieces[key].skin=skin
    profile[label]=parts

func install(p) -> void:
    for side in SIDE:
        var sign_x:float=-1. if side=="_L" else 1.
        attachment(p,"P17Fin"+side,"HeadMain",Vector3(.705*sign_x,2.288,-.187),24.,["Flipper"+side])
        # Keep the anchor attached. The ball and bow rise together on a shortening cord.
        var stem:=Vector3(.772*sign_x,1.807,-.036)
        attachment(p,"P17Cord"+side,"Pom"+side,stem,0.,["Drawstring"+side])
        attachment(p,"P17Ball"+side,"Pom"+side,stem,0.,
            ["Snowball"+side,"StringKnot"+side,"StringBow"+side+"a","StringBow"+side+"b"])
    var pieces:=["WhaleCharm"]
    for key in p.pieces:
        if key.begins_with("Charm") and key not in ["CharmLoop","CharmBead"]: pieces.append(key)
    attachment(p,"P17Charm","HeadMain",Vector3(.518,2.429,.474),21.,pieces)

func source(p,id: int) -> Vector2:
    var j:int=p.head
    var at:=Vector3(.11,3.077,-.095)
    if id==Z.CHARM:
        j=armature.P17Charm
        at=Vector3(.453,2.415,.57)
    var t:Transform3D=p.rig.get_bone_global_pose(j)*p.rig.get_bone_global_rest(j).affine_inverse()
    return p.camera.unproject_position(p.rig.to_global(t*at))

func running() -> bool:
    return not elapsed.is_empty() or face_name!=""

func cancel() -> void:
    previous=Z.NONE
    cancelling=true

func accept(id: int) -> int:
    if id<=Z.NONE or id>=COOLDOWN.size(): return 0
    var gap:float=clock-last.get(id,-10.)
    if gap<COOLDOWN[id]: return 0
    var combo:=id in [Z.SPOUT,Z.TAIL] and previous==id and gap<=CHAIN
    last[id]=clock
    previous=id
    times+=1
    if cancelling:
        elapsed.clear()
        strength=1.
        cancelling=false
    if id not in [Z.HEAD,Z.HOOD]:
        # Multiple taps add an impulse without resetting the existing motion.
        if not elapsed.has(id): elapsed[id]=[]
        elapsed[id].append(0.)
    if combo:
        chains+=1
        var mood:="Surprise" if id==Z.SPOUT else "Puff"
        # Extend a held expression on every repeat without blinking back to
        # the manual face. Mirror the smooth fade when a late tap arrives.
        face_age=0. if mood!=face_name else minf(face_age,.13*(1.-clampf((face_age-.82)/.48,0.,1.)))
        face_name=mood
    return 2 if combo else 1

func wave(id: int,frequency: float,decay: float,delay:=0.) -> float:
    var amount:=0.
    for age in elapsed.get(id,[]):
        var t:float=maxf(0.,age-delay)
        amount+=sin(t*frequency)*exp(-decay*t)*(1.-smoothstep(1.08,1.45,t))
    return clampf(amount*strength,-1.,1.)

func tick(dt: float) -> void:
    clock+=dt
    if cancelling:
        strength=move_toward(strength,0.,dt*6.5)
        if strength<=0.:
            elapsed.clear()
            face_name=""
    for id in elapsed.keys():
        var waves:Array=elapsed[id]
        for i in waves.size(): waves[i]+=dt
        while not waves.is_empty() and waves[0]>=SPAN: waves.pop_front()
        if waves.is_empty(): elapsed.erase(id)
    if face_name!="":
        face_age+=dt
        if face_age>=1.3: face_name=""
    face_mix=0. if face_name=="" else strength*smoothstep(0.,.13,face_age)*(1.-smoothstep(.82,1.3,face_age))

func undo(p: Node) -> void:
    super(p)
    for side in SIDE:
        var j:int=armature["P17Cord"+side]
        if p.rig.get_bone_pose_scale(j)!=Vector3.ONE: p.rig.set_bone_pose_scale(j,Vector3.ONE)

func draw(p) -> void:
    glance=Vector2.ZERO
    for side in SIDE:
        var left:bool=side=="_L"
        var sign_x:float=-1. if left else 1.
        var fin:=wave(Z.FIN_L if left else Z.FIN_R,19.,3.7)
        _turn(p,"P17Fin"+side,Vector3(9.,2.*sign_x,25.*sign_x)*fin)
        var pom:=Z.POM_L if left else Z.POM_R
        if elapsed.has(pom):
            var rise:=wave(pom,15.7,4.2)
            var lift:=.106*maxf(0.,rise)+.027*minf(0.,rise)
            var cord:int=armature["P17Cord"+side]
            p.rig.set_bone_pose_scale(cord,Vector3(1.,1.-lift/.371,1.))
            _shift(p,"P17Ball"+side,Vector3.UP*lift)
            _turn(p,"Pom"+side,Vector3(4.,0.,13.*sign_x)*wave(pom,12.6,3.6,.035))
    var swing:=wave(Z.CHARM,14.,2.7)
    _turn(p,"P17Charm",Vector3(-4.*absf(swing),-4.*swing,23.*swing))
    var nod:=wave(Z.BODY,10.,3.6)
    var splash:=wave(Z.SPOUT,13.,4.)
    var look:=0.
    var side_sign:float=-1. if p.b_tail.visible else 1.
    if elapsed.has(Z.TAIL):
        for t in elapsed[Z.TAIL]:
            look=maxf(look,smoothstep(.035,.37,t)*(1.-smoothstep(.8,1.5,t))*strength)
        var prefix:="TailB" if p.b_tail.visible else "TailA"
        for i in 4:
            var flap:=wave(Z.TAIL,19.,2.75,.038*i)
            var v:=Vector3(.13*flap,.68*flap,.65*absf(flap)*side_sign)
            _turn(p,prefix+str(i),v*(4.+3.25*i))
    _turn(p,"Spine",Vector3(0.,4.8*look*side_sign,-2.*nod))
    _turn(p,"Chest",Vector3(1.4*nod,4.5*look*side_sign,0.))
    _turn(p,"NeckBase",Vector3(0.,4.8*look*side_sign,0.))
    _turn(p,"HeadMain",Vector3(4.4*look+4.*nod-2.5*splash,14.*look*side_sign,2.8*nod))
    glance=Vector2(.65*side_sign,.31)*look

func blend_face(p) -> void:
    if face_mix<=0.: return
    for node in p.face_parts:
        for i in node.get_blend_shape_count():
            var key:String=node.mesh.get_blend_shape_name(i)
            if key in p.MOODS:
                var value:float=node.get_blend_shape_value(i)
                node.set_blend_shape_value(i,lerpf(value,1. if key==face_name else 0.,face_mix))
    if face_name=="Puff":
        p.blush.set_shader_parameter("strength",lerpf([0.,0.,.12,.68,.33,.24,0.,.13][p.expression],.33,face_mix))
        p.pieces.CheekVolume.material_overlay=p.blush
