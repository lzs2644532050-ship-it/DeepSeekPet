extends RefCounted
# Local translations relative to the P8 rest frame, in Godot units.
# The same time samples are exported for Blender and the review player.
const PERIOD := 4.4
const INHALE := 1.72
const CLOSE := 0.10
const HOLD := 0.043
const OPEN := 0.175
const FIRST := 2.30
const INTERVALS := [4.65,3.54,5.15,3.86,4.27]
const BONES := ["Spine","Chest","NeckBase","UpperArm_L","UpperArm_R"]

static func wave(t: float, delay: float = 0.) -> float:
    # Delay each part of the inhale slightly, keeping exact rest at the seam.
    var s := fposmod(t, PERIOD)
    var peak := INHALE + delay
    var phase := s / peak if s < peak else (PERIOD-s)/(PERIOD-peak)
    return .5-.5*cos(PI*phase)

static func offsets(t: float) -> Array[Vector3]:
    var rib := wave(t)
    var shoulder := wave(t,.095)
    var chin := wave(t,.17)
    return [
        Vector3(0.,.006*wave(t,-.08),0.),
        Vector3(0.,.015*rib,.003*rib),
        Vector3(0.,.004*chin-.002*rib,-.002*chin),
        Vector3(-.004*shoulder,.001*shoulder,.001*shoulder),
        Vector3(.004*shoulder,.001*shoulder,.001*shoulder)
    ]

static func closure(elapsed: float) -> float:
    if elapsed < 0. or elapsed >= CLOSE+HOLD+OPEN:
        return 0.
    if elapsed < CLOSE:
        return smoothstep(0.,CLOSE,elapsed)
    return 1.-smoothstep(CLOSE+HOLD,CLOSE+HOLD+OPEN,elapsed)
