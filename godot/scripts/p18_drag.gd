extends "res://scripts/p14_feedback.gd"

# Replace only the old passive drag lag. Keep arm clearance, accessory
# placement, the knee bend, facial feedback and all explicit actions intact.
var replacement:=1.

func _turn(pet: Node,label: String,v: Vector3) -> void:
    if label.begins_with("Tail") or label.begins_with("Pom") or label.contains("Tips"):
        if replacement>=1.: return
        v*=1.-replacement
    super(pet,label,v)
