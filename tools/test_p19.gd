extends SceneTree
const Scene=preload("res://scenes/p19_desktop.tscn")
const Previous=preload("res://scripts/p18_dynamics.gd")
var p
var checks:=0
var errors:=0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        if errors<12: print("FAILED ",label)
        errors+=1

func measure(d,transforms: Array[Transform3D],weights: Array[float]) -> float:
    var total:=0.
    var start:=Time.get_ticks_usec()
    for i in transforms.size(): total+=d._bottom(transforms[i],weights[i])
    var us:=Time.get_ticks_usec()-start
    check(is_finite(total),"finite measurement")
    return float(us)/transforms.size()

func run() -> void:
    p=Scene.instantiate()
    root.add_child(p)
    p.set_process(false)
    p.set_process_input(false)
    check(p.dev and p.preferences.path=="user://desktop_p19_test.cfg","separate test profile")
    check(p.menu.pages.size()>=3 and p.secondary==2,"settings")
    var rng:=RandomNumberGenerator.new()
    rng.seed=190110
    var d=p.dynamics
    var previous:=Previous.new()
    previous.bind(p)
    var rest:Transform3D=p.rig.get_bone_global_rest(p.joints.TailB3)
    var cases:Array[Transform3D]=[]
    var weights:Array[float]=[]
    var worst:=0.
    for i in 8192:
        var angles:=Vector3(rng.randf(),rng.randf(),rng.randf())*2.-Vector3.ONE
        var t:=rest
        t.basis=Basis.from_euler(angles*(.28 if i<4096 else PI))*rest.basis
        t.origin+=Vector3(0.,rng.randf_range(-.43,.06),0.)
        var w:float=[0.,1.,rng.randf()][i%3]
        var expected:float=previous._bottom(t,w)
        var error:=absf(expected-d._bottom(t,w))
        worst=maxf(worst,error)
        check(error<.000002,"B tail minimum")
        if i<4096:
            cases.append(t)
            weights.append(w)
    var old:=[]
    var current:=[]
    for rep in 5:
        old.append(measure(previous,cases,weights))
        current.append(measure(d,cases,weights))
    old.sort()
    current.sort()
    print("Seed 190110. 8192 support queries, max error ",worst)
    print("Near rest +-0.28 rad, 4096 calls x 5, median us/query P18=",old[2]," P19=",current[2])
    p.brain.enabled=false
    p.brain.auto_sleep=false
    p._choose_setting("secondary",0)
    for frame in 40: p.advance_idle(1./60.)
    var frozen:int=d.substeps
    for frame in 240:
        p._turn_view(frame*.035)
        p.advance_idle(1./60.)
    check(d.asleep and not d.applied and frozen==d.substeps,"disabled work stopped")
    p._choose_setting("secondary",2)
    p.advance_idle(1./60.)
    check(not d.asleep and d.substeps>frozen,"reactivated")
    for c in d.chains: check(c.velocity.is_zero_approx(),"no stale motion")
    print("Disabled 240 frames, no spring substeps. Fresh references on reactivation.")
    print("P19_TEST_OK" if errors==0 else "P19_TEST_FAILED"," checks=",checks," errors=",errors)
    quit(0 if errors==0 else 1)
