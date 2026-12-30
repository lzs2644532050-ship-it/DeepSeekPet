"""Export a copy of the P15 character. Never save the input .blend."""
import sys
from pathlib import Path
import bpy

# Prepare the Albedo and SoftLight layers in memory, exactly as in the rig build.
def export():
    shaders={}
    for ob in meshes:
        attr=ob.data.color_attributes
        if "Pigment" in attr:
            c=attr["Pigment"]
            attr.remove(c)
        attr.active_color=attr["SoftLight"]
        attr.render_color_index=attr.find("SoftLight")
        mat=ob.data.materials[0]
        if mat in shaders: continue
        tree=mat.node_tree
        bs=tree.nodes.get("Principled BSDF")
        base=bs.inputs["Base Color"]
        strength=bs.inputs["Emission Strength"]
        shaders[mat]=(base.links[0].from_socket,strength.default_value)
        tree.links.new(tree.nodes["Albedo"].outputs["Color"],base)
        strength.default_value=0.
    for ob in scene.objects:
        ob.select_set(ob.type in ("MESH","ARMATURE"))
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=str(out/"P15_rig.glb"),export_format="GLB",
        use_selection=True,export_animations=False,export_cameras=False,export_lights=False,
        export_extras=True,export_skins=True,export_morph=True,export_morph_normal=True,
        export_vertex_color="ACTIVE",export_all_vertex_colors=False,export_yup=True)


if __name__ == "__main__":
    if not bpy.app.background or "--" not in sys.argv:
        raise SystemExit("Use Blender in background mode with -- OUTPUT_DIRECTORY")
    out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    out.mkdir(parents=True, exist_ok=False)
    scene = bpy.context.scene
    rig = scene.objects["PetRig"]
    meshes = sorted((o for o in scene.objects if o.type == "MESH"), key=lambda o: o.name)
    assert len(meshes) == 253 and len(rig.data.bones) == 37
    assert not (rig.animation_data and rig.animation_data.action), "Use P15_rig.blend"
    for ob in meshes:
        ob.hide_render = ob.hide_viewport = False
        keys = ob.data.shape_keys
        if keys and keys.animation_data:
            for curve in keys.animation_data.drivers:
                curve.mute = True
            for k in keys.key_blocks:
                k.value = 0.0
    bpy.context.view_layer.update()
    export()
    assert (out / "P15_rig.glb").is_file()
    print("Exported", out / "P15_rig.glb")
