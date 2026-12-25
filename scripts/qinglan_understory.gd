@tool
extends Node3D

const FERN := preload("res://assets/models/qinglan_fern.glb")
const BLOOM := preload("res://assets/models/qinglan_bloom.glb")
const GRASS := preload("res://assets/models/qinglan_sedge.glb")

@export_enum("蕨丛", "花丛", "矮草", "长丛") var kind := 0

func _ready() -> void:
	# 利用现有植株拼出不同轮廓，保留原有各处的旋转、缩放和落地点。
	var leaf := ShaderMaterial.new()
	leaf.shader = preload("res://shaders/qinglan_riverside.gdshader")
	var palette := preload("res://scripts/pixel_palette.gd").new()
	var grass := palette.qinglan_foliage(1)
	_plant(FERN, leaf, -.12, -.06, .34, .86 if kind == 2 else 1.35)
	_plant(GRASS, grass, .22, .19, -.61, 1.11)
	if kind != 2:
		_plant(FERN, leaf, .31, -.12, -2.08, .96)
	if kind == 1:
		var flowers := palette.qinglan_foliage(2)
		_plant(BLOOM, flowers, -.21, .08, .12, 1.14)
		_plant(BLOOM, flowers, .34, .07, 2.69, .84)
	elif kind == 3:
		_plant(FERN, leaf, -.72, .16, -1.13, 1.05)
		_plant(FERN, leaf, .78, .05, 1.87, 1.28)

func _plant(scene: PackedScene, finish: Material, x: float, z: float, yaw: float, size: float) -> void:
	var plant := scene.instantiate() as Node3D
	plant.position = Vector3(x, .035, z)
	plant.rotation.y = yaw
	plant.scale = Vector3.ONE * size
	for mesh: MeshInstance3D in plant.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = finish
	add_child(plant)
