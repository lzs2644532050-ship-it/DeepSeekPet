extends SubViewport

# Orthographic micro-view of the same World3D. Only this camera can see the
# unlit mesh instances. The GPU depth test resolves the nearest skinned part.
enum Zone { NONE, SPOUT, HOOD, FIN_L, FIN_R, CHARM, POM_L, POM_R, HEAD, BODY, TAIL }
const NAMES:=["空白","喷水装饰","鲸鱼帽","左侧鳍","右侧鳍","鲸鱼挂件","左毛球","右毛球","头部","身体","鲸鱼尾巴"]
const MASK:=1<<19
const SIDE:=7
var lens:=Camera3D.new()
var layer:=Node3D.new()
var morphs:={}
var mirrors:={}
var reads:=0
var pending:=false
var last_us:=0
var total_us:=0

static func zone_for(label: String,group: String) -> int:
    match group:
        "WhaleHood":
            if label.begins_with("Spout") or label=="SprayGleam": return Zone.SPOUT
            if label=="Flipper_L": return Zone.FIN_L
            if label=="Flipper_R": return Zone.FIN_R
            return Zone.HOOD
        "HoodCharms":
            if label.begins_with("Charm") or label=="WhaleCharm": return Zone.CHARM
            return Zone.POM_L if "_L" in label else Zone.POM_R
        "BodyTail_A","BodyTail_B": return Zone.TAIL
        "FaceFeatures","Head","Fringe","BackHair": return Zone.HEAD
    return Zone.BODY

# 3 levels per channel survive linear to sRGB conversion. No MSAA, filtering,
# lighting, outlines or particles in this pass.
static func decode(pixel: Color) -> int:
    var id:=roundi(pixel.r*2.)+3*roundi(pixel.g*2.)+9*roundi(pixel.b*2.)
    return id if id<NAMES.size() else 0

func setup(p) -> void:
    size=Vector2i.ONE*SIDE
    render_target_update_mode=SubViewport.UPDATE_DISABLED
    transparent_bg=true
    handle_input_locally=false
    gui_disable_input=true
    p.add_child(self)
    layer.name="PickSurface"
    layer.hide()
    p.rig.add_child(layer)
    p.camera.cull_mask &= ~MASK
    lens.cull_mask=MASK
    lens.environment=Environment.new()
    lens.environment.background_mode=Environment.BG_COLOR
    lens.environment.background_color=Color.BLACK
    add_child(lens)
    lens.current=true
    var materials:={}
    for key in p.pieces:
        var node:MeshInstance3D=p.pieces[key]
        var id:=zone_for(key,node.get_parent().name)
        if not materials.has(id):
            var mat:=StandardMaterial3D.new()
            mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
            mat.albedo_color=Color(float(id%3)/2.,float((id/3)%3)/2.,float(id/9)/2.)
            materials[id]=mat
        var copy:=MeshInstance3D.new()
        copy.layers=MASK
        copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        copy.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
        copy.mesh=node.mesh
        copy.skin=node.skin
        copy.material_override=materials[id]
        layer.add_child(copy)
        copy.skeleton=copy.get_path_to(p.rig)
        mirrors[key]=copy
        if node.get_blend_shape_count()>0: morphs[node]=copy

func expose(p,point: Vector2,side: int=SIDE) -> void:
    for key in mirrors: mirrors[key].visible=p.pieces[key].is_visible_in_tree()
    for source in morphs:
        var copy:MeshInstance3D=morphs[source]
        for i in source.get_blend_shape_count():
            copy.set_blend_shape_value(i,source.get_blend_shape_value(i))
    var camera:Camera3D=p.camera
    size=Vector2i.ONE*side
    lens.set_orthogonal(camera.size*float(side)/p.window.size.y,camera.near,camera.far)
    lens.global_transform=Transform3D(camera.global_basis,camera.project_position(point,0.))
    layer.show()
    RenderingServer.frame_post_draw.connect(layer.hide,CONNECT_ONE_SHOT)
    render_target_update_mode=SubViewport.UPDATE_ONCE

func pick(p,point: Vector2) -> int:
    if pending or not is_inside_tree(): return Zone.NONE
    pending=true
    expose(p,point.floor()+Vector2(.5,.5))
    await RenderingServer.frame_post_draw
    var start:=Time.get_ticks_usec()
    var img:=get_texture().get_image()
    reads+=1
    last_us=Time.get_ticks_usec()-start
    total_us+=last_us
    pending=false
    if img==null or img.is_empty(): return Zone.NONE
    return decode(img.get_pixelv(size/2))
