extends "res://scripts/p9_activity.gd"

const Brain := preload("res://scripts/p13_brain.gd")
const Act := Brain.Act
const DURATIONS := {Act.SCAN:3.32, Act.CURIOUS:2.58, Act.INSPECT:2.86, Act.WAG:2.72,
    Act.SWAY:3.56, Act.SCARF:3.18, Act.YAWN:3.46, Act.DOZE:4.68,
    Act.STRETCH:3.64, Act.AVERT:2.66}

# P9 owns its six kinds. An extra clip can occupy the idle slot without
# putting an out-of-range value into the old kind, name or duration tables.
var clip := Act.IDLE
var angles := {} # axis * degrees, in the common Godot rest frame
var face := Vector4.ZERO # eyelids, round mouth, smile, pointer suppression
var side := 1.
var _from_angles := {}
var _from_face := Vector4.ZERO

func current() -> int:
    return int(kind) if clip == Act.IDLE else int(clip)

func moving() -> bool:
    return clip != Act.IDLE or not angles.is_empty() or face != Vector4.ZERO or super()

func begin(next: Kind) -> void:
    _from_angles = angles
    _from_face = face
    clip = Act.IDLE
    super(next)

func play(id: int, direction := 1.) -> void:
    if id in DURATIONS:
        begin(Kind.IDLE)
        clip = id as Act
        side = direction
    else:
        begin(id as Kind)

func _neck(pitch: float, yaw: float, roll: float) -> void:
    angles.HeadMain = Vector3(pitch,yaw,roll)
    angles.RearTips = Vector3(-pitch*.42,-yaw*.74,0.)
    angles.Pom_L = Vector3(-pitch*.44,0.,roll*1.1)
    angles.Pom_R = Vector3(-pitch*.44,0.,roll*.86)
    # The face can look down while the curls over the two sleeves stay out
    # in front. The long scarf on the right needs more lateral clearance.
    angles.SideLock_L = Vector3(-pitch,0.,-absf(yaw)*.46-roll)
    angles.SideLock_R = Vector3(-pitch,0.,absf(yaw)*.68-roll)

func _stretch_arms(lift: float) -> void:
    for s in [-1.,1.]:
        var suffix := "_L" if s < 0. else "_R"
        angles["UpperArm"+suffix] = Vector3(-2.6,0.,s*19.) * lift
        angles["Forearm"+suffix] = Vector3(-6.3,0.,s*11.) * lift
        angles["Palm"+suffix] = Vector3(0.,0.,s*9.) * lift
        angles["SideLock"+suffix] = Vector3(-3.,0.,s*.8) * lift

func _sample() -> void:
    var t := elapsed
    match clip:
        Act.SCAN:
            # Eyes lead the two turns, then settle before the shoulders.
            var turn := pulse(.66,.98,1.65,.12)-.93*pulse(1.93,2.42,3.23,1.21)
            var yaw := 3.1*turn*side
            _neck(0.,yaw,0.)
            angles.Spine = Vector3(0.,yaw,0.)
            pose.w = .42*pulse(1.10,2.48,3.32,.34)
            look.x = side*.87*(pulse(.26,.95,1.36)-pulse(1.50,2.25,2.83,1.12))
            face.w = pulse(.24,2.55,3.18)
        Act.CURIOUS:
            pose.y = .94*pulse(.78,1.61,2.48,.12) - .15*pulse(1.09,1.12,1.39,.83)
            pose.w = .65*pulse(1.18,1.76,2.58,.41)
            angles.Spine = Vector3(1.3,0.,-.95)*pulse(.83,1.50,2.38,.16)
            look = Vector2(.52,-.41)*pulse(.26,1.50,2.11)
            face.w = pulse(.26,1.54,2.25)
        Act.INSPECT:
            var dip := pulse(.96,1.91,2.80,.16)
            look = Vector2(.26*sin(t*3.5),.72)*pulse(.34,1.94,2.52)
            face.w = pulse(.31,2.1,2.61)
            _neck(4.2*dip,1.1*dip,0.)
            angles.Spine = Vector3(2.7*dip,0.,0.)
            pose.w = .52*pulse(1.4,1.93,2.86,.55)
        Act.WAG:
            var drive := pulse(.35,2.05,2.72)
            var beat := sin(t*TAU*1.28)
            pose.w = drive*(.58+.42*beat)
            for suffix in ["A","B"]:
                var sign_tail := 1. if suffix == "A" else -1.
                angles["Tail"+suffix+"2"] = Vector3(0.,3.8,0.)*drive*beat
                angles["Tail"+suffix+"3"] = Vector3(0.,0.,-sign_tail*6.)*drive*sin(t*TAU*1.28-.78)
            angles.Chest = Vector3(0.,0.,.88*drive*beat)
            face.z = .86*pulse(.46,1.30,2.28)
            face.x = .74*pulse(.51,1.08,1.78)
        Act.SWAY:
            var arc := sin(3.68*t)*pulse(.54,2.87,3.56)
            angles.Spine = Vector3(0.,0.,2.9*arc)
            _neck(0.,0.,-1.18*arc)
            angles.Palm_R = Vector3(0.,0.,-5.*arc)
            angles.Palm_L = Vector3(0.,0.,-5.*arc)
            pose.w = .55*pulse(.91,2.58,3.48,.19)
        Act.SCARF:
            # Bring the mitten towards the long fringe. The cloth trails
            # behind two short brushes and settles after the wrist releases.
            var brush := pulse(1.04,1.91,2.70,.24)-.16*pulse(1.39,1.43,1.72,1.13)
            var cloth := pulse(1.30,2.02,2.95,.72)-.34*pulse(1.59,1.61,1.93,1.32)
            angles.UpperArm_R = Vector3(-2.8,-1.,6.)*brush
            angles.Forearm_R = Vector3(-9.,-5.,-2.)*brush
            angles.Palm_R = Vector3(-8.,-4.,-12.)*brush
            angles.ScarfEnd = Vector3(-2.4,0.,3.2)*cloth
            _neck(1.8*brush,1.5*brush,0.)
            angles.SideLock_R = Vector3(-4.1,0.,2.1)*brush
            look = Vector2(.33,.64)*pulse(.34,2.04,2.85)
            face.w = pulse(.34,2.04,2.85)
        Act.YAWN:
            var inhale := pulse(1.32,1.92,3.15,.12)
            _neck(-.24*inhale + 1.8*pulse(2.77,2.83,3.46,2.06),0.,-.46*inhale)
            angles.Spine = Vector3(-.78*inhale,0.,0.)
            face.x = pulse(.95,2.16,3.30)
            face.y = pulse(1.32,1.96,2.81,.28)
            pose.w = .32*inhale
        Act.DOZE:
            var nod := pulse(1.35,1.72,2.28,.3)+.89*pulse(3.13,3.61,4.28,2.38)
            _neck(3.5*nod,0.,-1.48*nod)
            angles.Spine = Vector3(1.65*nod,0.,0.)
            face.x = pulse(1.06,1.83,2.33)-.02*pulse(2.12,2.14,2.31,1.86)
            face.x += pulse(2.98,3.79,4.52,2.33)
            face.w = pulse(.91,3.85,4.66)
        Act.STRETCH:
            var lift := pulse(1.21,2.02,3.28,.19)
            _neck(-.18*lift,0.,-.38*lift)
            _stretch_arms(lift)
            angles.Spine = Vector3(-.85*lift,0.,0.)
            pose.w = .99*pulse(1.43,2.20,3.64,.45)
            face.x = pulse(.73,1.62,2.72)
            face.z = .70*pulse(1.20,1.86,3.10)
        Act.AVERT:
            # Let P10 track the actual pointer before breaking eye contact.
            var away := pulse(1.10,1.77,2.48,.72)
            face.w = away
            look = Vector2(.76*side,.21)*away
            _neck(0.,side*2.6*pulse(1.38,1.70,2.66,.91),0.)
            angles.Spine = Vector3(0.,side*.95*away,0.)

func tick(dt: float) -> void:
    if clip == Act.IDLE:
        super(dt)
        if _from_angles.is_empty() and _from_face == Vector4.ZERO: return
        var fade := 1.-smoothstep(0.,.62 if kind == Kind.IDLE else .36,elapsed)
        angles = {}
        face = _from_face * fade
        # Hand off already closed lids to PAT or SLEEP. Two independent
        # cross-fades would briefly expose the pupils in the middle.
        if kind == Kind.PAT:
            face.x = _from_face.x * (1.-smoothstep(.31,.45,elapsed))
        elif kind == Kind.SLEEP:
            face.x = _from_face.x * (1.-smoothstep(1.13,1.25,elapsed))
        if fade > 0.:
            for joint in _from_angles: angles[joint] = _from_angles[joint]*fade
        return
    elapsed += dt
    pose = Vector4.ZERO
    look = Vector2.ZERO
    face = Vector4.ZERO
    angles = {}
    _sample()
    var mix := smoothstep(0.,.40,elapsed)
    if mix < 1.:
        for joint in _from_angles:
            var start: Vector3 = _from_angles[joint]
            angles[joint] = start.lerp(angles.get(joint,Vector3.ZERO),mix)
        pose = _from_pose.lerp(pose,mix)
        look = _from_look.lerp(look,mix)
        face = _from_face.lerp(face,mix)
    rest = _from_rest*(1.-mix)
    joy = _from_joy*(1.-mix)
    if elapsed >= DURATIONS[clip]:
        angles = {}
        begin(Kind.IDLE)
