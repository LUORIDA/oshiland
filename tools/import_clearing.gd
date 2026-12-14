@tool
extends EditorScenePostImport

# Partition render geometry once per import. Retain the original surface for
# collision and ground probes. Never simplify shared edges independently.
const GRID := 2

func _post_import(scene: Node) -> Object:
	var terrain := scene.find_child("MountainFoot_ClearingTerrain*", true, false) as MeshInstance3D
	if not terrain or not terrain.mesh or terrain.mesh.get_surface_count() != 1:
		push_warning("Clearing layout changed, keeping original terrain.")
		return scene
	var source := terrain.mesh
	var arrays := source.surface_get_arrays(0)
	if source.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES or arrays[Mesh.ARRAY_INDEX] == null or arrays[Mesh.ARRAY_COLOR] == null or arrays[Mesh.ARRAY_NORMAL] == null:
		push_warning("Expected indexed terrain with normals and splat weights, keeping original terrain.")
		return scene
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounds := source.get_aabb()
	if bounds.size.x <= 0 or bounds.size.z <= 0:
		return scene
	var buckets: Dictionary[Vector2i, Array] = {}
	for i in range(0, indices.size(), 3):
		var center := (positions[indices[i]] + positions[indices[i + 1]] + positions[indices[i + 2]]) / 3.0
		var cell := Vector2i(floori((center.x - bounds.position.x) * GRID / bounds.size.x),
				floori((center.z - bounds.position.z) * GRID / bounds.size.z))
		cell = cell.clampi(0, GRID - 1)
		if not buckets.has(cell):
			buckets[cell] = []
		var bucket: Array = buckets[cell]
		bucket.append(indices[i])
		bucket.append(indices[i + 1])
		bucket.append(indices[i + 2])

	var tiles: Array[ArrayMesh] = []
	var count := 0
	for cell in buckets:
		var vertices := PackedVector3Array()
		var tile_normals := PackedVector3Array()
		var splat := PackedColorArray()
		var remap: Dictionary[int, int] = {}
		var local := PackedInt32Array()
		for idx: int in buckets[cell]:
			if not remap.has(idx):
				remap[idx] = vertices.size()
				vertices.append(positions[idx])
				tile_normals.append(normals[idx])
				splat.append(colors[idx])
			local.append(remap[idx])
		# terrain_splat uses world position, vertex normal and RGB weights only.
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = tile_normals
		data[Mesh.ARRAY_COLOR] = splat
		data[Mesh.ARRAY_INDEX] = local
		var tile := ArrayMesh.new()
		tile.resource_name = "Ground_%d_%d" % [cell.x, cell.y]
		tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		tiles.append(tile)
		count += local.size()
	if count == indices.size() and not tiles.is_empty():
		terrain.set_meta("render_tiles", tiles)
	print("CLEARING_IMPORT tiles=", tiles.size(), " indices=", count, "/", indices.size())
	return scene
