extends RefCounted

# The first three actions share the same timeline whether triggered manually
# or by the idle scheduler. All four channels are weights, never Euler angles.
enum Kind { IDLE, TILT, WAVE, TURN, SLEEP, PAT }
const NAMES := ["待机", "歪头", "挥手", "回望", "睡眠", "摸头"]
const LENGTH := [0., 2.32, 2.40, 2.60, INF, 2.15]

var kind := Kind.IDLE
var elapsed := 0.
var pose := Vector4.ZERO # Reach, Tilt, Turn, tail
var look := Vector2.ZERO
var rest := 0.
var joy := 0.
var _from_pose := Vector4.ZERO
var _from_look := Vector2.ZERO
var _from_rest := 0.
var _from_joy := 0.

func begin(next: Kind) -> void:
    _from_pose = pose
    _from_look = look
    _from_rest = rest
    _from_joy = joy
    kind = next
    elapsed = 0.

func pulse(rise: float, hold: float, end: float, delay := 0.) -> float:
    return smoothstep(delay, rise, elapsed) * (1. - smoothstep(hold, end, elapsed))

func moving() -> bool:
    return kind != Kind.IDLE or pose != Vector4.ZERO or rest > 0. or joy > 0. or look != Vector2.ZERO

func tick(dt: float) -> void:
    elapsed += dt
    var target := Vector4.ZERO
    var eyes := Vector2.ZERO
    var sleep_level := 0.
    var happy := 0.
    var t := elapsed
    match kind:
        Kind.TILT:
            target.y = pulse(.59, 1.36, 2.17) * (.94 + .06*sin(t*6.))
            target.w = .82*pulse(.92, 1.43, 2.32, .14)
            eyes = Vector2(.45, -.38)*pulse(.23, 1.23, 1.85)
        Kind.WAVE:
            # Two arcs with a soft dip between them. The tail follows the arm.
            var dip := .32*pulse(1.04, 1.08, 1.51, .62)
            target.x = .98*pulse(.64, 1.53, 2.25) - dip
            target.w = .87*pulse(.83, 1.68, 2.4, .19) - .15*pulse(1.23, 1.27, 1.62, .86)
        Kind.TURN:
            eyes.x = -.86*pulse(.30, 1.42, 1.93)
            target.z = .98*pulse(.80, 1.5, 2.42, .08)
            target.w = .96*pulse(1.04, 1.59, 2.60, .19)
        Kind.SLEEP:
            sleep_level = smoothstep(0., 1.13, t)
            target.y = .94*smoothstep(.22, 1.72, t)
            target.w = .6*smoothstep(.38, 1.94, t)
        Kind.PAT:
            happy = pulse(.31, 1.11, 1.87)
            target.y = .78*pulse(.39, .90, 1.89) - .22*pulse(.62, .65, .92, .40)
            target.w = .95*pulse(.54, 1.24, 2.15, .07) - .32*pulse(.88, .93, 1.27, .54)
    # Carry the current pose through interruptions, including a pat during
    # a wave or a wake-up halfway through closing the eyes.
    var fade := 1. - smoothstep(0., .62 if kind == Kind.IDLE else .36, t)
    pose = target + _from_pose * fade * (1. - target.x - target.y - target.z)
    pose.w = target.w + _from_pose.w * fade * (1. - target.w)
    look = eyes + _from_look * fade * (1. - absf(eyes.x) - absf(eyes.y))
    rest = sleep_level + _from_rest * fade * (1. - sleep_level - happy)
    joy = happy + _from_joy * fade * (1. - sleep_level - happy)
    # A sleeping pet can smile with its eyes already shut.
    if kind == Kind.PAT and _from_rest > 0.:
        rest = _from_rest * (1. - happy) * (1. - smoothstep(.31, .44, t))
    if t >= LENGTH[kind] and kind != Kind.IDLE:
        begin(Kind.IDLE)
