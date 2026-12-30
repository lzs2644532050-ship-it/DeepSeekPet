extends RefCounted

# Keep the six P9 identifiers stable for the existing inputs and desktop UI.
enum Act { IDLE, TILT, WAVE, TURN, SLEEP, PAT, SCAN, CURIOUS, INSPECT, WAG,
    SWAY, SCARF, YAWN, DOZE, STRETCH, AVERT }
enum Priority { IDLE, AUTO, REQUIRED, INTERACTION, DIRECT }
enum Level { QUIET, NORMAL, LIVELY }
const NAMES := ["待机","歪头","挥手","回望","睡眠","摸头","左右张望","好奇歪头","低头观察",
    "开心摇尾巴","轻晃身体","整理围巾","打哈欠","打瞌睡","伸懒腰","移开视线"]
const PREVIEWS := [Act.SCAN, Act.CURIOUS, Act.INSPECT, Act.WAG, Act.SWAY,
    Act.SCARF, Act.YAWN, Act.DOZE, Act.STRETCH, Act.AVERT]
const COOLDOWN := {Act.TILT:30., Act.WAVE:47., Act.TURN:36., Act.SCAN:25.,
    Act.CURIOUS:24., Act.INSPECT:29., Act.WAG:26., Act.SWAY:23., Act.SCARF:52.,
    Act.YAWN:42., Act.DOZE:48., Act.AVERT:35.}
const FOLLOW_UP := {
    Act.SCAN:[Act.CURIOUS, Act.INSPECT], Act.CURIOUS:[Act.INSPECT, Act.AVERT],
    Act.INSPECT:[Act.SCARF, Act.TILT], Act.SWAY:[Act.WAG], Act.WAVE:[Act.WAG],
    Act.TURN:[Act.SCAN], Act.YAWN:[Act.DOZE], Act.AVERT:[Act.TILT, Act.SWAY]
}

var energy := 82.
var mood := 68.
var curiosity := 64.
var boredom := 12.
var sleepiness := 8.
var enabled := true
var level := Level.NORMAL
var auto_sleep := true
var rng := RandomNumberGenerator.new()
var clock := 0.
var wait_left := 0.
var recent: Array[int] = []
var available_at := {}
var pending := Act.IDLE
var chain_length := 0
var gaze_time := 0.

func _init() -> void:
    schedule()

func schedule() -> void:
    pending = Act.IDLE
    chain_length = 0
    var pace: float = [1.75, 1., .62][level]
    var interest := (curiosity + boredom) / 200.
    wait_left = rng.randf_range(8., 19.) * pace * (1.18 - .44*interest + sleepiness*.003)

func _bound() -> void:
    energy = clampf(energy,0.,100.)
    mood = clampf(mood,0.,100.)
    curiosity = clampf(curiosity,0.,100.)
    boredom = clampf(boredom,0.,100.)
    sleepiness = clampf(sleepiness,0.,100.)

func advance(dt: float, current: int, watching: bool) -> void:
    clock += dt
    gaze_time = gaze_time+dt if watching and current == Act.IDLE else 0.
    if current == Act.SLEEP:
        energy += dt*.62
        sleepiness -= dt*.81
        boredom -= dt*.35
        mood = move_toward(mood,70.,dt*.08)
        curiosity = move_toward(curiosity,48.,dt*.12)
    elif current == Act.DOZE:
        energy += dt*1.8
        sleepiness -= dt*3.5
        boredom -= dt*.30
        mood = move_toward(mood,62.,dt*.14)
    else:
        var busy := current != Act.IDLE
        energy -= dt*(.22 if busy else .095)
        sleepiness += dt*(.24 + .002*(100.-energy))
        boredom += dt*(-.54 if busy else .48)
        curiosity = move_toward(curiosity,46.+boredom*.46,dt*.21)
        mood = move_toward(mood,60.-boredom*.22,dt*.085)
    _bound()

func interact(pat := false) -> void:
    # One change per interaction, never per mouse-motion event.
    energy += 10. if pat else 1.
    mood += 15. if pat else 2.
    boredom -= 28. if pat else 9.
    curiosity += 6. if pat else 10.
    sleepiness -= 25. if pat else 4.
    _bound()
    schedule()

func wake() -> void:
    sleepiness *= .32
    curiosity += 12.
    _bound()
    schedule()
    if enabled:
        pending = Act.STRETCH
        wait_left = rng.randf_range(.18,.48)

func weights(watching: bool) -> Dictionary:
    var tired := maxf(sleepiness,100.-energy) * .01
    var playful := mood*.01 * (.45 + energy*.0055)
    var lively: float = [.60,1.,1.55][level]
    var options := {
        Act.SCAN: .7 + curiosity*.025,
        Act.CURIOUS: .45 + curiosity*.032,
        Act.INSPECT: .55 + curiosity*.016 + boredom*.012,
        Act.SWAY: .65 + boredom*.026,
        Act.SCARF: .65 + boredom*.021,
        Act.TILT: .45 + curiosity*.009,
        Act.TURN: .45 + boredom*.015
    }
    if tired < .85:
        options[Act.WAVE] = 1.65*playful*lively
        options[Act.WAG] = 4.3*playful*lively
    if watching and gaze_time >= 1.1:
        options[Act.AVERT] = 1.3+curiosity*.026
    if tired > .30:
        options[Act.YAWN] = .65+5.*tired*tired
    if tired > .48:
        options[Act.DOZE] = .55+6.*tired*tired
    for id in options.keys():
        if available_at.get(id,0.) > clock or (not recent.is_empty() and id == recent.back()):
            options.erase(id)
        elif id in recent:
            options[id] *= .29
    return options

func choose(watching: bool) -> int:
    var options := weights(watching)
    if pending == Act.STRETCH or pending in options:
        return pending
    chain_length = 0
    var total := 0.
    for w in options.values(): total += w
    var ticket := rng.randf()*total
    for id in options:
        ticket -= options[id]
        if ticket <= 0.: return id
    return Act.IDLE

# The caller owns the animation clock and priority. A plan is only consumed
# when the previous movement has finished. Check conditions again at that time.
func decide(dt: float, current: int, priority: int, free: bool, watching: bool,
        quiet: float, sleep_after: float) -> int:
    advance(dt,current,watching)
    if priority >= Priority.REQUIRED or current == Act.SLEEP: return Act.IDLE
    if auto_sleep and quiet >= sleep_after: return Act.SLEEP
    if not enabled or not free: return Act.IDLE
    wait_left -= dt
    if wait_left > 0.: return Act.IDLE
    var result := choose(watching)
    if result == Act.IDLE:
        schedule()
        return Act.IDLE
    record(result,true)
    return result

func record(id: int, autonomous: bool) -> void:
    if id in COOLDOWN:
        available_at[id] = clock + COOLDOWN[id]
        recent.append(id)
        if recent.size()>4: recent.pop_front()
    match id:
        Act.INSPECT, Act.CURIOUS, Act.SCAN: curiosity -= 9.
        Act.WAG, Act.WAVE:
            mood += 4.
            energy -= 2.
        Act.STRETCH: mood += 5.
    boredom -= 5.
    _bound()
    var length := chain_length + 1
    schedule()
    var chance: float = [.23,.43,.62][level]
    if id == Act.YAWN: chance = .81
    if autonomous and length < 3 and id in FOLLOW_UP and rng.randf() < chance:
        var candidates: Array = FOLLOW_UP[id]
        pending = candidates[rng.randi_range(0,candidates.size()-1)]
        chain_length = length
        wait_left = rng.randf_range(.36,1.24)
