extends SceneTree

const Gate=preload("res://scripts/p17_reactions.gd")
const Z=Gate.Z
var p
var errors:=0
var checks:=0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        errors+=1
        if errors<=10: print("FAILED ",label)

func inspect_binds() -> void:
    var total:=0
    var parts:=0
    for key in p.reactions.profile:
        var index:int=p.joints[key]
        var vertices:=0
        for name in p.reactions.profile[key]:
            parts+=1
            var piece:MeshInstance3D=p.pieces[name]
            var skin:=piece.skin
            var slot:=-1
            for i in skin.get_bind_count():
                if skin.get_bind_name(i)==key: slot=i
            check(slot>=0,"No bind "+key)
            if slot<0: continue
            var net:Transform3D=p.rig.get_bone_global_rest(index)*skin.get_bind_pose(slot)
            check(net.origin.length()<.00001 and net.basis.is_equal_approx(Basis.IDENTITY),"Bind at rest "+key)
            for s in piece.mesh.get_surface_count():
                var arrays:=piece.mesh.surface_get_arrays(s)
                var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
                var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
                var n:int=arrays[Mesh.ARRAY_VERTEX].size()
                var stride:=weights.size()/n
                var valid:=0
                for i in n:
                    for k in stride:
                        var at:=i*stride+k
                        if bones[at]==slot and weights[at]>.999:
                            valid+=1
                            break
                check(valid==n,name+" rigid "+str(valid)+"/"+str(n))
                vertices+=n
        print(key," meshes=",p.reactions.profile[key].size()," vertices=",vertices)
        total+=vertices
    check(p.rig.get_bone_count()==44 and p.reactions.profile.size()==7,"Private helper count")
    print("P17 bindings ",parts," meshes, ",total," surface vertices")

func angle(key: String) -> float:
    var j:int=p.joints[key]
    var rest:Quaternion=p.rig.get_bone_rest(j).basis.get_rotation_quaternion()
    return rad_to_deg(rest.angle_to(p.rig.get_bone_pose_rotation(j)))

func rate(hz: int) -> void:
    for id in [Z.FIN_L,Z.CHARM,Z.POM_L,Z.TAIL]:
        check(p.reactions.accept(id)==1,"Different target")
    var peak:=Vector4.ZERO
    var j:int=p.joints.P17Ball_L
    var cord:int=p.joints.P17Cord_L
    for i in 2*hz:
        p.frame_time=1./hz
        p.advance_idle(minf(.066,p.frame_time))
        var dist:float=p.rig.get_bone_pose_position(j).distance_to(p.rig.get_bone_rest(j).origin)
        var current:=Vector4(angle("P17Fin_L"),angle("P17Charm"),dist,angle("HeadMain"))
        peak=peak.max(current)
        check(current.x<=24.02 and current.y<=21.02 and current.w<=16.02,"Rotation limits")
        check(angle("P17Fin_R")<.05 and p.rig.get_bone_pose_scale(cord).y>.70,"Independent fin and cord")
    check(peak.x>10. and peak.y>10. and peak.z>.05 and peak.w>9.,"Reaction amplitudes")
    check(not p.reactions.running() and angle("P17Fin_L")<.05 and angle("P17Charm")<.05,"Rotations return")
    check(p.rig.get_bone_pose_scale(cord)==Vector3.ONE and p.rig.get_bone_pose_position(j).is_equal_approx(p.rig.get_bone_rest(j).origin),"Cord and pom return")
    print(hz," Hz peak fin deg, charm deg, lift, head deg ",peak)

func run() -> void:
    if DisplayServer.get_name()!="headless":
        quit(2)
        return
    p=load("res://scenes/p19_desktop.tscn").instantiate()
    root.add_child(p)
    p.set_process(false)
    p.set_process_input(false)
    p.brain.enabled=false
    p.brain.auto_sleep=false
    p.follow_pointer=false
    inspect_binds()
    for hz in [15,30,60,120]: rate(hz)
    for id in range(Z.SPOUT,Z.TAIL+1):
        var gate:=Gate.new()
        check(gate.accept(id)==1 and gate.accept(id)==0,"Cool-down")
        gate.tick(Gate.COOLDOWN[id]+.002)
        check(gate.accept(id)==(2 if id in [Z.SPOUT,Z.TAIL] else 1),"Repeat")
        gate.tick(.83)
        check(gate.accept(id)==1,"Combo expiry")
        gate.cancel()
        gate.tick(.2)
        check(not gate.running() and gate.face_mix==0.,"Cancel")
    print("P17_STATE_OK" if not errors else "P17_STATE_FAILED"," checks=",checks," errors=",errors)
    quit(1 if errors else 0)
