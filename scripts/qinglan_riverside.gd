@tool
extends Node3D

## The art-directed shoreline sits on the live Terrain3D. The meshes are generated
## children without owners so a scene save never bakes the scatter twice.
const WATER := -8.65
const SEDGE := preload("res://assets/models/qinglan_sedge.glb")
const BLOOM := preload("res://assets/models/qinglan_bloom.glb")
const SCREE := preload("res://assets/models/qinglan_scree.glb")
const REEDS := preload("res://assets/models/qinglan_reeds.glb")
const FERN := preload("res://assets/models/qinglan_fern.glb")
const VINE := preload("res://assets/models/qinglan_vine.glb")

@export_tool_button("按当前地形重铺河岸") var refresh: Callable = rebuild
var _data: Terrain3DData
var _rng := RandomNumberGenerator.new()
var _layers: Dictionary = {}


func _ready() -> void:
	# Allow the parent world to bind its shared materials and native terrain first.
	await get_tree().process_frame
	if is_inside_tree():
		rebuild()


func rebuild() -> void:
	var world := get_parent() as XianxiaWorldV2Builder
	if not world:
		return
	var terrain := world.get_node_or_null("Terrain3D") as Terrain3D
	if terrain == null or terrain.data == null or terrain.data.get_region_count() == 0:
		return
	_data = terrain.data
	for child in get_children():
		if child is MultiMeshInstance3D and child.owner == null:
			remove_child(child)
			child.queue_free()
	_rng.seed = 38083
	_layers.clear()
	# Shore runs are deliberately discontinuous. Leave the pier, wheel and both
	# bridge approaches open. Negative side faces town, positive faces the pavilion.
	for run in [
		[-16.7,-13.4,-1], [-6.3,-3.75,-1], [5.55,7.9,-1], [9.25,10.75,-1],
		[-8.7,-6.35,1], [-3.2,.55,1], [7.62,8.94,1], [11.62,13.45,1], [15.1,18.6,1]
	]:
		_bank_run(run[0], run[1], run[2])
	# Small pockets on the dry side, behind the wetland plants.
	for p in [
		Vector2(-15.48,41.74), Vector2(-13.92,39.85), Vector2(-5.67,37.32),
		Vector2(-3.75,36.88), Vector2(6.44,33.56), Vector2(8.75,33.82),
		Vector2(-6.55,50.25), Vector2(-3.50,49.53), Vector2(-1.55,47.63),
		Vector2(8.88,45.35), Vector2(10.91,45.38), Vector2(12.75,44.36),
		Vector2(15.29,45.43), Vector2(17.67,45.79)
	]:
		_grove(p)

	_mill_vines(world.get_node("ValleyLandmarks/V2EastWaterwheelMill") as Node3D)
	var pigment := ShaderMaterial.new()
	pigment.shader = preload("res://shaders/qinglan_riverside.gdshader")
	_emit(world, "Reeds", REEDS, pigment)
	_emit(world, "Ferns", FERN, pigment)
	_emit(world, "MillVines", VINE, pigment)

	var palette := preload("res://scripts/pixel_palette.gd").new()
	_emit(world, "WaterGrass", SEDGE, palette.qinglan_foliage(1))
	_emit(world, "Wildflowers", BLOOM, palette.qinglan_foliage(2))
	_emit(world, "ShoreStones", SCREE, world.mat_granite_facet)
	_layers.clear()


func _bank_run(start: float, end: float, side: int) -> void:
	var x := start
	while x < end:
		var center := XianxiaWorldV2Builder._v2_river_z(x)
		# Locate the crossing of the water plane on the newly sculpted bank.
		var lo := 1.6
		var hi := 8.5
		for iteration in range(8):
			var mid := (lo + hi) * .5
			if _data.get_height(Vector3(x,0,center + side*mid)) < WATER:
				lo = mid
			else:
				hi = mid
		var shore := Vector2(x, center + side*hi)
		var size := _rng.randf_range(.74,1.19)
		for j in range(_rng.randi_range(4,8)):
			var spot := shore + Vector2(_rng.randf_range(-.22,.22),side*_rng.randf_range(-.12,.43))
			var sc := size * _rng.randf_range(.74,1.38)
			_place("WaterGrass", spot, Vector3(sc,sc*1.67,sc),-.13,.47)
		if _rng.randf() < .74:
			for j in range(_rng.randi_range(2,4)):
				var tuft := shore + Vector2(_rng.randf_range(-.34,.34),side*_rng.randf_range(-.21,.20))
				var scale_y := size * _rng.randf_range(.62,.94)
				_place("Reeds", tuft, Vector3(size,scale_y,size),-.22,.36)
		if _rng.randf() < .64:
			var r := _rng.randf_range(.41,.76)
			_place("ShoreStones", shore - Vector2(0,side*.14), Vector3(r,r*.65,r*.84),-.36,.14)
		x += _rng.randf_range(.64,1.24)


func _grove(center: Vector2) -> void:
	for i in range(3):
		var tuft := center + Vector2.from_angle(i*2.4) * _rng.randf_range(.16,.46)
		_place("Ferns", tuft, Vector3.ONE * _rng.randf_range(.71,1.22),.54,2.29)
	for j in range(14):
		var spot := center + Vector2.from_angle(j*2.4) * sqrt(float(j)) * .21
		var sc := _rng.randf_range(.79,1.42)
		var kind := "Wildflowers" if j % 4 == 0 else "WaterGrass"
		_place(kind, spot, Vector3.ONE*sc, .52,2.29)


func _mill_vines(mill: Node3D) -> void:
	# Anchor to the stone sill of each side bay, outside the wheel's sweep.
	for anchor in [
		Vector3(-3.31,.29,1.66), Vector3(-2.89,.26,1.66), Vector3(-2.05,.28,1.66),
		Vector3(3.83,.29,1.79), Vector3(4.19,.27,1.79), Vector3(4.97,.28,1.79)
	]:
		var scale_y := _rng.randf_range(.58,1.12)
		var basis_local := Basis.IDENTITY.scaled(Vector3(1.12,scale_y,1.0))
		_append("MillVines", mill.global_transform * Transform3D(basis_local,anchor))


func _place(kind: String, spot: Vector2, size: Vector3, low: float, high: float) -> void:
	var p := Vector3(spot.x,0,spot.y)
	p.y = _data.get_height(p)
	if not is_finite(p.y) or p.y < WATER + low or p.y > WATER + high:
		return
	if not _data.get_control_auto(p):
		return
	var n := _data.get_normal(p)
	var stone := kind == "ShoreStones"
	if n.y < (.42 if stone else .53):
		return
	var pose := Basis(Vector3.UP,_rng.randf()*TAU).scaled_local(size)
	if stone:
		var footprint := (get_parent() as XianxiaWorldV2Builder)._sample_ground_footprint(p, size.x*.40)
		if not footprint["hit"]:
			return
		p.y = lerpf(p.y, footprint["y_min"], .25) - size.y*.19
		var up := Vector3.UP.lerp(footprint["normal"], .45).normalized()
		pose = Basis(Quaternion(Vector3.UP,up)) * pose
	else:
		p.y -= .035*size.y
	_append(kind,Transform3D(pose,p))


func _append(kind: String, pose: Transform3D) -> void:
	if not _layers.has(kind):
		var instances: Array[Transform3D] = []
		_layers[kind] = instances
	_layers[kind].append(global_transform.affine_inverse() * pose)


func _emit(world: XianxiaWorldV2Builder, kind: String, scene: PackedScene, mat: Material) -> void:
	if not _layers.has(kind):
		return
	var source := scene.instantiate()
	var part := source as MeshInstance3D
	if not part:
		part = source.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	world._add_static_batch(self,part.mesh,mat,_layers[kind])
	get_child(-1).name = kind
	source.free()
