extends RefCounted

# Store destinations as global support points. Keep all transparent margins
# out of region tests. Full rotations use the swept radius of the P15 rig.
var floor_y:=0.
var anchor:=Vector2.ZERO
var contact_y:=0.
var region:=Rect2()
var low:=0.
var high:=0.
var roof:=0.
var cramped:=false
var seat_line:=0.
var feet:=[0.,0.]
var area:=Rect2i()
var edge:=0

func refresh(pet: Node,requested: Rect2i) -> void:
    area=pet.body.area
    edge=pet.window.size.y
    var shape:Rect2i=pet.silhouette
    floor_y=area.end.y
    var rect:=requested.intersection(area)
    if not rect.has_area(): rect=area
    # The widest seated pose reaches 234px from centre at edge 640.
    var radius:=maxf(edge*.372,maxf(edge*.5-shape.position.x,shape.end.x-edge*.5))
    var height:=maxf(edge*.799,shape.size.y)
    cramped=rect.size.x<2.*radius or rect.size.y<height
    var extent:=Vector2(rect.size).max(Vector2(2.*radius,height)).min(Vector2(area.size))
    var begin:=(Rect2(rect).get_center()-extent*.5).clamp(Vector2(area.position),Vector2(area.end)-extent)
    region=Rect2(begin,extent)
    low=ceilf(region.position.x+radius)
    high=floorf(region.end.x-radius)
    roof=minf(region.end.y,ceilf(region.position.y+height))
    if high<low:
        low=region.get_center().x
        high=low

func support(pet: Node) -> float:
    var sk:Skeleton3D=pet.rig
    var transform:Transform3D=pet.camera.global_transform.affine_inverse()*sk.global_transform
    var scale:float=pet.window.size.y/pet.camera.size
    var pad:=maxf(1.,roundf(2.*pet.window.size.y/640.))
    for i in 2:
        var j:int=pet.joints["Foot"+pet.Pose.SIDE[i]]
        var bottom:=-INF
        for v in transform*sk.get_bone_global_pose(j)*pet.soles[j]:
            bottom=maxf(bottom,-v.y)
        feet[i]=bottom*scale+pet.window.size.y*.5+pad
    var bearing:int=pet.steps.contact
    var foot:float=feet[bearing] if bearing>=0 else maxf(feet[0],feet[1])
    # The supporting underside of the seated hem is at model y=0 in
    # both P15 tails (outline included: row 572 at 640). Swinging feet
    # must not move the seat. Blend while the support transfers.
    seat_line=pet.window.size.y*.5-transform.origin.y*scale+pad
    contact_y=roundf(lerpf(foot,seat_line,smoothstep(.67,.98,pet.steps.seat)))
    if pet.nav.swimming(): contact_y=roundf(seat_line)
    return contact_y

func point(pet: Node) -> Vector2:
    anchor=Vector2(pet.window.size.x*.5,contact_y)
    return pet.body.position+anchor

func on_floor(pet: Node) -> bool:
    return absf(point(pet).y-floor_y)<=maxf(2.,edge*.004)

func clamp_x(x: float) -> float:
    return clampf(x,low,high)
