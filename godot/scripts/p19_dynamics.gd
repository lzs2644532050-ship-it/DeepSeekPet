extends "res://scripts/p18_dynamics.gd"

# P18 checks all 567 points on the low fluke up to eight times per frame.
# Bin by standing height once. Project each local box onto the actual Y axis
# before touching its vertices. This is an exact support query even if the
# fluke turns over or the extreme point moves to a different group.
class Fluke:
    const GROUPS:=12
    var chunks:Array[PackedVector3Array]=[]
    var centres:=PackedVector3Array()
    var radii:=PackedVector3Array()

    func _init(vertices: PackedVector3Array,rest: Transform3D):
        var heights:=rest*vertices
        var lo:=INF
        var hi:=-INF
        for v in heights:
            lo=minf(lo,v.y)
            hi=maxf(hi,v.y)
        for i in GROUPS: chunks.append(PackedVector3Array())
        for i in heights.size():
            var slot:=clampi(floori(inverse_lerp(lo,hi,heights[i].y)*GROUPS),0,GROUPS-1)
            chunks[slot].append(vertices[i])
        for i in range(GROUPS-1,-1,-1):
            if chunks[i].is_empty(): chunks.remove_at(i)
        for points in chunks:
            var box:=AABB(points[0],Vector3.ZERO)
            for v in points: box=box.expand(v)
            centres.append(box.get_center())
            radii.append(box.size*.5)

    func bottom(t: Transform3D) -> float:
        var row:=Vector3(t.basis.x.y,t.basis.y.y,t.basis.z.y)
        var radius_axis:=row.abs()
        var result:=INF
        for i in chunks.size():
            var lower:=t.origin.y+row.dot(centres[i])-radius_axis.dot(radii[i])
            if lower>result+.00001: continue
            for v in t*chunks[i]: result=minf(result,v.y)
        return result

var standing:Fluke
var sitting:Fluke
var asleep:=false

func bind(p) -> void:
    super(p)
    var rest:Transform3D=p.rig.get_bone_global_rest(p.joints.TailB3)
    standing=Fluke.new(low_rest,rest)
    sitting=Fluke.new(low_seat,rest)

func _bottom(t: Transform3D,fold: float) -> float:
    if fold==0.: return standing.bottom(t)
    if fold==1.: return sitting.bottom(t)
    return lerpf(standing.bottom(t),sitting.bottom(t),fold)

func advance(p,dt: float) -> void:
    # Wait for the crossfade to finish before suspending this layer.
    # On re-enable, sample a new reference rather than replaying old travel.
    if gain==0. and replacement==0.:
        if not asleep:
            for link in links:
                link.angle=Vector3.ZERO
                link.rate=Vector3.ZERO
            asleep=true
        return
    if asleep:
        interrupt()
        asleep=false
    super(p,dt)
