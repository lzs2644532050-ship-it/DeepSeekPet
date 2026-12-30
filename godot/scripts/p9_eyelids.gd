extends RefCounted

# Read the actual P8 eyelid strips, including their morph deltas. They are
# symmetrical, so one positive X profile serves both eyes. In Godot coordinates
# the visible lower edge of the upper lid has the minimum Y in each column.
const CUT := preload("res://shaders/p9_eyes.gdshader")
const SAMPLES := 512
const KEYS := ["HalfBlink", "Shut", "Surprise", "Serious", "Worried"]
var materials: Array[ShaderMaterial] = []
var folds: Array[MeshInstance3D] = []
var upper: MeshInstance3D
var rest := Transform3D.IDENTITY
var last := Transform3D.IDENTITY

func _profile(part: MeshInstance3D, top: bool) -> Dictionary:
    var mesh := part.mesh as ArrayMesh
    var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var morphs := mesh.surface_get_blend_shape_arrays(0)
    var edge := {}
    for i in verts.size():
        var x := absf(verts[i].x)
        if not edge.has(x) or (verts[i].y < verts[edge[x]].y if top else verts[i].y > verts[edge[x]].y):
            edge[x] = i
    var profile := {}
    for x in edge:
        var i: int = edge[x]
        var row := PackedFloat32Array([verts[i].y])
        for key in KEYS:
            var index := part.find_blend_shape_by_name(key)
            var delta := 0.
            if index >= 0:
                delta = morphs[index][Mesh.ARRAY_VERTEX][i].y
                if mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
                    delta -= verts[i].y
            row.append(delta)
        profile[x] = row
    return profile

func bind(pet: Node) -> void:
    upper = pet.pieces.UpperLid_L
    var a := _profile(upper, true)
    var b := _profile(pet.pieces.LowerLid_L, false)
    var xs := a.keys()
    xs.sort()
    assert(xs.size()>2 and xs.all(func(x): return b.has(x)))
    var domain := Vector2(xs.front(), xs.back()-xs.front())
    var image := Image.create(SAMPLES, 3, false, Image.FORMAT_RGBAF)
    var j := 1
    for x in SAMPLES:
        var pos := domain.x + domain.y * (x+.5)/SAMPLES
        while j < xs.size()-1 and pos>xs[j]: j+=1
        var l: float = xs[j-1]
        var r: float = xs[j]
        var t := inverse_lerp(l,r,pos)
        for y in 3:
            var k := y*2
            image.set_pixel(x,y,Color(lerpf(a[l][k],a[r][k],t),lerpf(b[l][k],b[r][k],t),
                lerpf(a[l][k+1],a[r][k+1],t),lerpf(b[l][k+1],b[r][k+1],t)))
    var strip := ImageTexture.create_from_image(image)
    for side in ["_L", "_R"]:
        for label in ["UpperLid", "LowerLid"]:
            folds.append(pet.pieces[label+side])
        for label in ["Sclera", "Iris", "Pupil", "Catchlight0", "Catchlight1", "Catchlight2"]:
            var part: MeshInstance3D = pet.pieces[label+side]
            var original: ShaderMaterial = pet.bindings[part]
            if original in materials: continue
            var copy := ShaderMaterial.new()
            copy.shader = CUT
            for param in ["base_map","gain","brightness","glint","iris","catchlight"]:
                var value = original.get_shader_parameter(param)
                if value != null: copy.set_shader_parameter(param, value)
            copy.set_shader_parameter("limits", strip)
            copy.set_shader_parameter("span", domain)
            copy.set_shader_parameter("to_rest", Transform3D.IDENTITY)
            materials.append(copy)
            for node in pet.bindings:
                if pet.bindings[node] == original: pet.bindings[node] = copy
    rest = pet.rig.get_bone_global_rest(pet.head)
    sync_face()

func sync_face() -> void:
    if not upper: return
    var v := Vector4.ZERO
    for i in 4:
        v[i] = upper.get_blend_shape_value(upper.find_blend_shape_by_name(KEYS[i]))
    var worry := upper.get_blend_shape_value(upper.find_blend_shape_by_name("Worried"))
    for mat in materials:
        mat.set_shader_parameter("weights",v)
        mat.set_shader_parameter("worried",worry)

func sync_pose(pose: Transform3D) -> void:
    if pose == last: return
    last = pose
    var to_rest := rest * pose.affine_inverse()
    for mat in materials:
        mat.set_shader_parameter("to_rest",to_rest)

func show_original(enabled: bool) -> void:
    for part in folds: part.visible = enabled
