"""Blender paired BVH check for the actual Godot P18 bone samples.
Evaluate the same pose with and without the reversible spring layer. The
P15 source is opened in background mode and never written.
"""
from pathlib import Path
from mathutils import Vector, Quaternion
from mathutils.bvhtree import BVHTree
import bpy, json, sys, time
from collections import Counter

args = sys.argv[sys.argv.index("--")+1:]
data = json.loads(Path(args[0]).read_text(encoding="utf8"))
stride = int(args[1]) if len(args)>1 else 1
assert Path(bpy.data.filepath).name=="P15_rig.blend"
scene = bpy.context.scene
rig = scene.objects["PetRig"]
assert bpy.app.background and not (rig.animation_data and rig.animation_data.action)
for obj in scene.objects:
    if obj.type=="MESH": obj.hide_viewport=False
body = [o for o in scene.objects if o.type=="MESH" and o["stage_group"]!="FaceFeatures"]
assert len(body)==215 and all(o.matrix_world.is_identity for o in body)
frames = [f for pair in data["samples"] for f in pair]
correctives=[(o.data.shape_keys.key_blocks[1],o.data.shape_keys.key_blocks[1].name)
             for o in body if o.data.shape_keys and o.data.shape_keys.key_blocks[1].name in {"SeatDrape","SeatTail","SockFit"}]
assert len(correctives)==35
issues=Counter()
seen=set()
def issue(pair):
    if before:
        seen.add(pair)
        return
    if pair in seen: return
    key=(label.split("@")[0],pair)
    if not issues[key]: print("Contact",label,pair,flush=True)
    issues[key]+=1
bones = sorted({name for f in frames for name in f["rotations"]})
basis = {name:rig.pose.bones[name].bone.matrix_local.to_quaternion() for name in bones}
for name in bones: rig.pose.bones[name].rotation_mode="QUATERNION"

def apply_pose(frame):
    for block,k in correctives:block.value=frame[k]
    for name,(x,y,z) in zip(data["bones"],frame["move"]):
        b=rig.pose.bones[name]
        b.location=b.bone.matrix_local.to_3x3().inverted() @ Vector((x,-z,y))
    for name,q in basis.items():
        offset=Quaternion(frame["rotations"].get(name,(1,0,0,0))).normalized()
        rig.pose.bones[name].rotation_quaternion=q.inverted() @ offset @ q
    bpy.context.view_layer.update()
    if not frame["rotations"] and not rig.animation_data:
        for name in ("Foot_L","Foot_R","TailA0","TailB0"):
            pb=rig.pose.bones[name]
            assert (pb.head-pb.bone.head_local).length<1e-5,name

def contacts():
    dep=bpy.context.evaluated_depsgraph_get()
    trees={o.name:BVHTree.FromObject(o,dep) for o in body}
    pairs={(a,b) for a in trees for b in trees if a<b and trees[a].overlap(trees[b])}
    for omit in "AB":
        valid={o.name for o in body if o["stage_group"]!="BodyTail_"+omit}
        connected={"CoatVolume"}
        while True:
            more=({a for a,b in pairs if b in connected}|{b for a,b in pairs if a in connected})&valid-connected
            if not more: break
            connected.update(more)
        if connected!=valid:issue(("detached",tuple(sorted(valid-connected))))
    for ob in body:
        if ob["stage_group"] not in {"BodyTail_A","BodyTail_B","Boots","WinterCoat","BackHair","InnerSkirt"}:continue
        ev=ob.evaluated_get(dep)
        if min(p[2] for p in ev.bound_box)<-.0005:
            low=min(v.co.z for v in ev.data.vertices)
            if low<-.0005:issue(("floor",ob.name))
    return pairs


start=time.time()
print("P18 geometry",bpy.app.version_string,len(body),"meshes",len(bones),"animated bones",flush=True)
count=0
# The same hair ribbons meet at their roots in the neutral P15 model.
# Report re-contacts at those existing seams separately from new pairs.
before=True
groups={ob.name:ob["stage_group"] for ob in body}
neutral={pair for pair in contacts() if {groups[pair[0]],groups[pair[1]]}<={"BackHair","Fringe"}}
seams=Counter()
for original,posed in data["samples"][::stride]:
    assert original["name"]==posed["name"]
    label=posed["name"]
    before=True
    seen.clear()
    apply_pose(original)
    old=contacts()
    before=False
    apply_pose(posed)
    new=contacts()
    seams.update((new-old)&neutral)
    for pair in sorted(new-old-neutral):
        issue(pair)
    count+=1
    if count%20==0: print("Paired poses checked",count,flush=True)
print("Existing P15 seams meeting again",dict(seams))
print("Samples",count,"pose pairs, both tails, floor and attachment, new contacts",
      dict(issues),"seconds",round(time.time()-start,1),flush=True)
assert not issues
print("P18_GEOMETRY_OK")
