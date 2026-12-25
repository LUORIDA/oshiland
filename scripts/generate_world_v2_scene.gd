extends SceneTree

# 《欧世兰德传奇 2.0》 Native Godot Scene Assembler (`scenes/world_v2.tscn`)
# Builds a 100% Godot-Editor-editable level composed of lightweight modular HD-2D kit GLBs
# (3–31 KB per reusable piece) + all high-craft Xianxia buildings, bridge, waterwheel mill,
# ferry pier, black-awning boat, roadside pavilion, hero trees & volumetric 3D shrubs!
#
# Run:
#   & "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "d:\project\XianxiaHD2D" --headless --script "res://scripts/generate_world_v2_scene.gd"

var _root: Node3D
var _cache: Dictionary = {}

func _res(path: String) -> PackedScene:
	if not _cache.has(path):
		var sc := load(path) as PackedScene
		if sc == null:
			push_error("Failed to load PackedScene: " + path)
		_cache[path] = sc
	return _cache[path]

func _group(parent: Node, nm: String) -> Node3D:
	var g := Node3D.new()
	g.name = nm
	parent.add_child(g)
	g.owner = _root
	return g

func _place(parent: Node, path: String, nm: String, pos: Vector3, yaw_deg: float = 0.0, sc: Vector3 = Vector3.ONE) -> Node3D:
	var ps := _res(path)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.name = nm
	inst.position = pos
	inst.rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	inst.scale = sc
	parent.add_child(inst)
	inst.owner = _root
	return inst

func _place_balustrade_run(parent: Node, prefix: String, p0: Vector3, p1: Vector3) -> void:
	var d := p1 - p0
	var horiz := Vector2(d.x, d.z).length()
	if horiz < 0.25:
		return
	var yaw_deg := rad_to_deg(atan2(-d.z, d.x))
	var n := maxi(1, int(round(horiz / 3.20)))
	var seg_len := horiz / float(n)
	for i in range(n):
		var t := (float(i) + 0.5) / float(n)
		var mid := p0.lerp(p1, t)
		_place(
			parent,
			"res://assets/models/kit/kit_balustrade_seg.glb",
			"%s_%d" % [prefix, i + 1],
			mid,
			yaw_deg,
			Vector3(seg_len / 3.20, 1.0, 1.0)
		)

func _place_stairs(parent: Node, nm: String, path: String, base_w: float, base_run: float, base_rise: float, p_top: Vector3, p_bot: Vector3, width: float) -> void:
	var dx := p_bot.x - p_top.x
	var dz := p_bot.z - p_top.z
	var horiz := sqrt(dx * dx + dz * dz)
	var rise := p_top.y - p_bot.y
	var yaw_deg := rad_to_deg(atan2(dx, dz))
	_place(
		parent,
		path,
		nm,
		p_top,
		yaw_deg,
		Vector3(width / base_w, rise / base_rise, horiz / base_run)
	)

func _river_center_z(gx: float) -> float:
	return 43.0 - 0.30 * (gx - 3.0) - 2.6 * cos((gx - 3.0) * 0.11)

func _river_half_width(gx: float) -> float:
	var bp := -0.55 * exp(-pow((gx - 3.0) / 4.2, 2.0))
	var cv :=  1.85 * exp(-pow((gx + 11.5) / 5.5, 2.0))
	var cn := -0.60 * exp(-pow((gx - 16.5) / 5.0, 2.0))
	return 4.15 + bp + cv + cn

func _peak_pt(lx: float, lz: float, y: float = 5.40) -> Vector3:
	var ca := cos(deg_to_rad(28.0))
	var sa := sin(deg_to_rad(28.0))
	return Vector3(-14.0 + lx * ca + lz * sa, y, -12.0 - lx * sa + lz * ca)

func _inn_pt(lx: float, lz: float, y: float = -5.20) -> Vector3:
	var ci := cos(deg_to_rad(-14.0))
	var si := sin(deg_to_rad(-14.0))
	return Vector3(11.8 + lx * ci + lz * si, y, 14.6 - lx * si + lz * ci)

func _initialize() -> void:
	print("=== Assembling Editable Godot Scene res://scenes/world_v2.tscn ===")
	_root = Node3D.new()
	_root.name = "XianxiaWorldV2"
	_root.set_script(load("res://scripts/world_v2_builder.gd"))

	const KIT := "res://assets/models/kit/"
	const MOD := "res://assets/models/"

	# =====================================================================
	# 1. BASE GROUND & S-BEND JADE STREAM
	# =====================================================================
	var g_base := _group(_root, "BaseGround")
	_place(g_base, KIT + "kit_valley_stream_bed.glb",   "ValleyStreamBed",   Vector3.ZERO)
	_place(g_base, KIT + "kit_town_terrace_ground.glb", "TownTerraceGround", Vector3.ZERO)
	_place(g_base, KIT + "kit_stream_ribbon.glb",       "JadeStreamWater",   Vector3.ZERO)

	# =====================================================================
	# 2. MODULAR STEPPED DIORAMA CLIFF TERRACES (Replaces giant monolithic heightmap!)
	#    Matches world_v2_overview_concept.jpg: crisp grass-capped stratified rock tiers!
	# =====================================================================
	var g_cliffs := _group(_root, "SteppedCliffTerraces")

	# 2a. NW Asking-the-Dao Peak Massif (3 stacked tiers supporting +28° Peak Plaza Y=+5.40!)
	# Lower Tier (top Y = -2.20, base plunges into Town Ground Y = -6.40)
	var nw_tier1 := [
		["NW_Tier1_W1",  KIT + "kit_terrace_cliff_hex.glb",  Vector3(-25.0, -2.20,  -4.0),  18.0, Vector3(1.55, 1.15, 1.45)],
		["NW_Tier1_W2",  KIT + "kit_terrace_cliff_rect.glb", Vector3(-18.5, -2.20,   4.2),  12.0, Vector3(1.15, 1.15, 1.05)],
		["NW_Tier1_C1",  KIT + "kit_terrace_cliff_hex.glb",  Vector3(-12.5, -2.20,  -2.8),  34.0, Vector3(1.20, 1.15, 1.15)],
		["NW_Tier1_NE",  KIT + "kit_terrace_cliff_rect.glb", Vector3( -2.0, -2.20, -10.5), -14.0, Vector3(1.35, 1.15, 1.25)],
		["NW_Tier1_FarW",KIT + "kit_terrace_cliff_hex.glb",  Vector3(-34.0, -2.20, -14.0),  55.0, Vector3(1.85, 1.15, 1.75)],
	]
	for t in nw_tier1:
		_place(g_cliffs, t[1], t[0], t[2], t[3], t[4])

	# Mid-Cliff Tier (top Y = +1.65, cradles Mid-Cliff Pine Deck & NW cliff flank — clear of S-curve stairs!)
	var nw_tier2 := [
		["NW_Tier2_MidBack", KIT + "kit_terrace_cliff_hex.glb",  Vector3(-14.8,  1.65,  -7.5),  26.0, Vector3(1.45, 1.08, 1.35)],
		["NW_Tier2_West",    KIT + "kit_terrace_cliff_rect.glb", Vector3(-25.5,  1.65, -10.5),  16.0, Vector3(1.30, 1.08, 1.25)],
		["NW_Tier2_East",    KIT + "kit_terrace_cliff_hex.glb",  Vector3( -4.2,  1.65, -13.5), -22.0, Vector3(1.35, 1.08, 1.30)],
		["NW_Tier2_MidShld", KIT + "kit_terrace_cliff_hex.glb",  Vector3(-15.6,  1.20,   0.8),  48.0, Vector3(1.00, 1.02, 0.96)],
		["NW_Tier2_FarW",    KIT + "kit_terrace_cliff_hex.glb",  Vector3(-33.0,  1.80, -20.0), -12.0, Vector3(1.80, 1.12, 1.70)],
	]
	for t in nw_tier2:
		_place(g_cliffs, t[1], t[0], t[2], t[3], t[4])

	# Peak Summit Plateau (top Y = +5.15, sits snugly under Peak Plaza Y=+5.40 + forested NW mountain skyline!)
	var nw_tier3 := [
		["NW_Tier3_PeakCore", KIT + "kit_terrace_cliff_rect.glb", Vector3(-16.0,  5.15, -14.0),  28.0, Vector3(1.75, 1.05, 1.65)],
		["NW_Tier3_PeakWest", KIT + "kit_terrace_cliff_hex.glb",  Vector3(-25.8,  5.10, -18.5),  12.0, Vector3(1.45, 1.05, 1.40)],
		["NW_Tier3_PeakEast", KIT + "kit_terrace_cliff_hex.glb",  Vector3( -6.8,  5.05, -18.5), -18.0, Vector3(1.30, 1.05, 1.25)],
		# High dramatic NW backdrop summit crag ridge behind Asking-the-Dao Pavilion
		["NW_SummitCrown_W",  KIT + "kit_terrace_cliff_hex.glb",  Vector3(-31.5,  8.60, -26.5),  38.0, Vector3(1.85, 1.10, 1.65)],
		["NW_SummitCrown_N",  KIT + "kit_terrace_cliff_rect.glb", Vector3(-16.5,  8.40, -29.5),  14.0, Vector3(1.90, 1.10, 1.45)],
		["NW_SummitCrown_NE", KIT + "kit_terrace_cliff_hex.glb",  Vector3( -2.5,  7.60, -26.0), -26.0, Vector3(1.65, 1.15, 1.50)],
		["NW_HorizonFill_E1", KIT + "kit_terrace_cliff_hex.glb",  Vector3(  8.0,  6.20, -25.0),  22.0, Vector3(1.85, 1.15, 1.75)],
		["NW_HorizonFill_E2", KIT + "kit_terrace_cliff_rect.glb", Vector3( 22.0,  6.40, -28.0), -14.0, Vector3(2.10, 1.15, 1.80)],
	]
	for t in nw_tier3:
		_place(g_cliffs, t[1], t[0], t[2], t[3], t[4])

	# 2b. North & NE Dramatic Stratified Cliff Wall behind Zuiyunju Inn (leaves curving NE dirt trail at X≈25 open!)
	var north_backdrop := [
		["NorthCliff_Low_C",  KIT + "kit_terrace_cliff_rect.glb", Vector3( 11.5, -2.10,   2.2),  -8.0, Vector3(1.55, 1.15, 1.10)],
		["NorthCliff_Low_W",  KIT + "kit_terrace_cliff_hex.glb",  Vector3(  3.6, -2.10,   6.0),  22.0, Vector3(1.05, 1.15, 0.95)],
		["NorthCliff_Mid_C",  KIT + "kit_terrace_cliff_rect.glb", Vector3( 11.8,  1.80,  -4.8),  -6.0, Vector3(1.65, 1.10, 1.25)],
		["NorthCliff_High_C", KIT + "kit_terrace_cliff_hex.glb",  Vector3( 12.5,  5.60, -13.5),  15.0, Vector3(1.80, 1.10, 1.55)],
		["NorthCliff_FarNE1", KIT + "kit_terrace_cliff_rect.glb", Vector3( 36.5, -2.00,   6.5), -18.0, Vector3(1.55, 1.15, 1.45)],
		["NorthCliff_FarNE2", KIT + "kit_terrace_cliff_hex.glb",  Vector3( 39.0,  2.10,  -4.5),  24.0, Vector3(1.85, 1.15, 1.65)],
		["NorthCliff_FarNE3", KIT + "kit_terrace_cliff_hex.glb",  Vector3( 31.0,  5.50, -17.5), -32.0, Vector3(1.90, 1.15, 1.65)],
		["NorthCliff_FarNE4", KIT + "kit_terrace_cliff_hex.glb",  Vector3( 46.5, -2.40,  18.5),  12.0, Vector3(1.60, 1.15, 1.55)],
	]
	for t in north_backdrop:
		_place(g_cliffs, t[1], t[0], t[2], t[3], t[4])

	# 2c. West Meadow Low Stepped Grassy Plateaus (EXACT visual signature from left side of world_v2_overview_concept.jpg!)
	var west_ledges := [
		["WestLedge_UpperN",  KIT + "kit_terrace_cliff_low.glb",  Vector3(-26.5, -4.95,  13.5),  18.0, Vector3(1.35, 1.05, 1.20)],
		["WestLedge_MidW",    KIT + "kit_terrace_cliff_low.glb",  Vector3(-34.5, -4.95,  22.0), -24.0, Vector3(1.50, 1.05, 1.35)],
		["WestLedge_South1",  KIT + "kit_terrace_cliff_low.glb",  Vector3(-27.2, -6.55,  39.5),  36.0, Vector3(1.35, 1.05, 1.25)],
		["WestLedge_South2",  KIT + "kit_terrace_cliff_low.glb",  Vector3(-35.5, -5.25,  36.5), -12.0, Vector3(1.45, 1.05, 1.45)],
		["WestLedge_SW",      KIT + "kit_terrace_cliff_low.glb",  Vector3(-28.5, -6.55,  52.5),  52.0, Vector3(1.40, 1.05, 1.30)],
	]
	for t in west_ledges:
		_place(g_cliffs, t[1], t[0], t[2], t[3], t[4])

	# 2d. East Waterwheel Canyon Stepped Cliffs (frames east gorge & waterwheel waterfall!)
	var east_canyon := [
		["EastCanyon_Low1",   KIT + "kit_terrace_cliff_low.glb",  Vector3( 26.8, -6.45,  33.5), -18.0, Vector3(1.25, 1.10, 1.15)],
		["EastCanyon_Low2",   KIT + "kit_terrace_cliff_low.glb",  Vector3( 32.5, -5.00,  29.0),  28.0, Vector3(1.45, 1.10, 1.35)],
		["EastCanyon_South1", KIT + "kit_terrace_cliff_low.glb",  Vector3( 29.5, -6.55,  46.5), -35.0, Vector3(1.35, 1.05, 1.25)],
		["EastCanyon_FarE",   KIT + "kit_terrace_cliff_hex.glb",  Vector3( 41.0, -3.50,  36.0),  15.0, Vector3(1.55, 1.15, 1.65)],
	]
	for t in east_canyon:
		_place(g_cliffs, t[1], t[0], t[2], t[3], t[4])

	# 2e. Sculpted Angular Granite Crags (anchoring cliff faces, stair flanks & waterwheel gorge!)
	var g_crags := _group(g_cliffs, "CliffCrags")
	var crag_specs := [
		["Crag_NWPeak_1",    KIT + "kit_cliff_crag_tall.glb", Vector3(-16.8, -1.8,  -0.5),  18.0, Vector3(1.15, 1.25, 1.10)],
		["Crag_NWPeak_2",    KIT + "kit_cliff_crag_tall.glb", Vector3(-23.2,  1.2,  -4.8), -26.0, Vector3(1.25, 1.20, 1.15)],
		["Crag_NWPeak_3",    KIT + "kit_cliff_crag_wide.glb", Vector3( -3.8,  2.2,  -7.8),  34.0, Vector3(1.15, 1.15, 1.10)],
		["Crag_MidCliff_E",  KIT + "kit_cliff_crag_tall.glb", Vector3(  3.2, -2.5,   4.8), -14.0, Vector3(1.05, 1.15, 1.00)],
		["Crag_MidCliff_S",  KIT + "kit_cliff_crag_wide.glb", Vector3( -1.8, -4.6,   9.6),  22.0, Vector3(0.92, 0.95, 0.90)],
		["Crag_NorthWall_1", KIT + "kit_cliff_crag_tall.glb", Vector3(  7.2, -2.6,   4.8),  12.0, Vector3(1.10, 1.15, 1.05)],
		["Crag_NorthWall_2", KIT + "kit_cliff_crag_tall.glb", Vector3( 17.5, -2.4,   4.2), -32.0, Vector3(1.18, 1.22, 1.10)],
		["Crag_EastGorge_1", KIT + "kit_cliff_crag_tall.glb", Vector3( 21.8, -6.8,  34.2),  14.0, Vector3(1.05, 1.08, 1.05)],
		["Crag_EastGorge_2", KIT + "kit_cliff_crag_wide.glb", Vector3( 23.6, -7.2,  39.2), -28.0, Vector3(1.10, 1.05, 1.05)],
		["Crag_WestCove",    KIT + "kit_cliff_crag_wide.glb", Vector3(-18.2, -7.8,  48.2),  36.0, Vector3(0.95, 0.85, 0.95)],
		["Crag_SWShore",     KIT + "kit_cliff_crag_wide.glb", Vector3( -3.6, -8.2,  48.4),  42.0, Vector3(0.72, 0.65, 0.70)],
		["Crag_SEShore",     KIT + "kit_cliff_crag_wide.glb", Vector3(  9.2, -8.2,  44.0), -18.0, Vector3(0.72, 0.68, 0.72)],
	]
	for c in crag_specs:
		_place(g_crags, c[1], c[0], c[2], c[3], c[4])

	# =====================================================================
	# 3. MODULAR STONE TERRACES, BALUSTRADES, COBBLE WALLS, RIVERBANKS & STAIRS
	# =====================================================================
	var g_stone := _group(_root, "StoneTerracesAndStairs")

	# 3a. NW Peak Plaza, Pavilion Plinth, Dragon Stele Base & Balustrades
	_place(g_stone, KIT + "kit_stone_deck_rect.glb",     "PeakPlaza_Deck",        Vector3(-14.0,  5.40, -12.0),  28.0, Vector3(15.4, 1.20, 14.2))
	_place(g_stone, KIT + "kit_pavilion_plinth_oct.glb", "PeakPavilion_Plinth",   Vector3(-17.4,  6.68, -16.8),  28.0, Vector3.ONE)
	_place(g_stone, KIT + "kit_stone_deck_rect.glb",     "PeakDragonStele_Base",  Vector3( -7.6,  5.76, -12.0), -24.0, Vector3( 1.75, 0.25,  1.45))

	_place_balustrade_run(g_stone, "PeakBalustrade_N",  _peak_pt(-7.5, -6.9), _peak_pt( 7.5, -6.9))
	_place_balustrade_run(g_stone, "PeakBalustrade_W",  _peak_pt(-7.5, -6.9), _peak_pt(-7.5,  6.9))
	_place_balustrade_run(g_stone, "PeakBalustrade_E",  _peak_pt( 7.5, -6.9), _peak_pt( 7.5,  6.9))
	_place_balustrade_run(g_stone, "PeakBalustrade_SW", _peak_pt(-7.5,  6.9), _peak_pt(-2.1,  6.9))
	_place_balustrade_run(g_stone, "PeakBalustrade_SE", _peak_pt( 2.1,  6.9), _peak_pt( 7.5,  6.9))

	# 3b. Cantilevered Mid-Cliff Pine Viewing Deck & Curved Balustrade
	_place(g_stone, KIT + "kit_stone_deck_round.glb",    "MidCliff_ViewingDeck",  Vector3( -2.5,  1.80,   1.4),   0.0, Vector3( 4.42, 1.15,  4.42))
	var deck_angles := [-95.0, -60.0, -25.0, 10.0, 45.0, 80.0, 115.0]
	for i in range(deck_angles.size() - 1):
		var a0 := deg_to_rad(deck_angles[i])
		var a1 := deg_to_rad(deck_angles[i + 1])
		var r := 4.22
		var p0 := Vector3(-2.5 + cos(a0) * r, 1.80, 1.4 + sin(a0) * r)
		var p1 := Vector3(-2.5 + cos(a1) * r, 1.80, 1.4 + sin(a1) * r)
		_place_balustrade_run(g_stone, "MidDeckBal_%d" % (i + 1), p0, p1)

	# 3c. Switchback Landing, NW Mountain Gate Terrace, NE Zuiyunju Inn Terrace & Camphor Curb
	_place(g_stone, KIT + "kit_stone_deck_rect.glb",     "Switchback_Landing",    Vector3( -8.4, -1.70,  10.6),  -6.0, Vector3( 4.6, 1.10,  3.2))
	_place_balustrade_run(g_stone, "SwitchbackBal_W", Vector3(-10.6, -1.70, 9.1), Vector3(-10.4, -1.70, 12.1))

	_place(g_stone, KIT + "kit_stone_deck_rect.glb",     "NWGate_Terrace",        Vector3( -8.5, -5.20,  19.0),   0.0, Vector3( 8.4, 0.72,  3.8))
	_place(g_stone, KIT + "kit_stone_deck_rect.glb",     "NEInn_Terrace",         Vector3( 11.8, -5.20,  14.6), -14.0, Vector3(14.2, 0.72,  8.6))
	_place_balustrade_run(g_stone, "NEInnBal_L", _inn_pt(-6.9, 4.1), _inn_pt(-3.3, 4.1))
	_place_balustrade_run(g_stone, "NEInnBal_R", _inn_pt( 2.2, 4.1), _inn_pt( 6.9, 4.1))

	_place(g_stone, KIT + "kit_camphor_curb.glb",        "Camphor_PlanterCurb",   Vector3( -2.2, -6.40,  24.8),   0.0, Vector3.ONE)

	# 3d. Curved South Town Mossy Cobble Retaining Walls (left & right of South Grand Steps!)
	var wall_idx := 0
	for seg_xs in [[-19.0, -14.5, -10.0, -5.8, -2.3], [3.1, 6.8, 10.8, 14.6, 18.2]]:
		for i in range(seg_xs.size() - 1):
			wall_idx += 1
			var xa: float = seg_xs[i]
			var xb: float = seg_xs[i + 1]
			var za := _river_center_z(xa) - 7.75
			var zb := _river_center_z(xb) - 7.75
			var cx := (xa + xb) * 0.5
			var cz := (za + zb) * 0.5
			var seg_len := Vector2(xb - xa, zb - za).length() + 0.30
			var yaw_deg := rad_to_deg(atan2(-(zb - za), xb - xa))
			_place(g_stone, KIT + "kit_cobble_wall.glb", "SouthCobbleWall_%d" % wall_idx, Vector3(cx, -6.38, cz), yaw_deg, Vector3(seg_len / 4.40, 1.0, 1.0))

	# Bridge abutment cobble wing walls anchoring the 17-deg bridge cleanly into both banks!
	var cb := cos(deg_to_rad(17.0))
	var sb := sin(deg_to_rad(17.0))
	var abut_idx := 0
	for end_z: float in [-5.2, 5.2]:
		for side_x: float in [-2.9, 2.9]:
			abut_idx += 1
			var bx: float = 3.0 + side_x * cb + end_z * sb
			var bz: float = 40.40 - side_x * sb + end_z * cb
			_place(g_stone, KIT + "kit_cobble_wall.glb", "BridgeAbutment_%d" % abut_idx, Vector3(bx, -7.85, bz), 17.0, Vector3(0.52, 0.85, 1.35))

	# 3e. Crisp Organic Faceted Mossy Rock Riverbank Clusters (matching world_v2_valley_concept.jpg!)
	var bank_idx := 0
	for gx: float in [-18.5, -14.2, -5.6, -2.2, 8.6, 12.0]:
		bank_idx += 1
		var rz := _river_center_z(gx)
		var hw := _river_half_width(gx)
		var dz_dx := (_river_center_z(gx + 1.0) - _river_center_z(gx - 1.0)) * 0.5
		var yaw_deg := rad_to_deg(atan2(-dz_dx, 1.0))
		_place(g_stone, KIT + "kit_riverbank_ledge.glb", "RiverbankN_%d" % bank_idx, Vector3(gx, -7.96, rz - hw - 0.15), yaw_deg, Vector3(0.95, 1.0, 0.90))
	for gx: float in [-18.0, -5.2, -1.6, 9.2, 13.8, 18.2]:
		bank_idx += 1
		var rz := _river_center_z(gx)
		var hw := _river_half_width(gx)
		var dz_dx := (_river_center_z(gx + 1.0) - _river_center_z(gx - 1.0)) * 0.5
		var yaw_deg := rad_to_deg(atan2(-dz_dx, 1.0)) + 180.0
		_place(g_stone, KIT + "kit_riverbank_ledge.glb", "RiverbankS_%d" % bank_idx, Vector3(gx, -7.96, rz + hw + 0.15), yaw_deg, Vector3(0.95, 1.0, 0.90))

	# 3f. All 7 Modular Sculpted Carved Stone Staircases
	_place_stairs(g_stone, "Stairs_PeakToPav",     KIT + "kit_stone_stairs_6.glb",  3.8, 3.20, 1.35, Vector3(-14.95,  6.68, -13.15), Vector3(-13.65,  5.40, -11.15), 3.10)
	_place_stairs(g_stone, "Stairs_MtnLeg1",       KIT + "kit_stone_stairs_15.glb", 3.4, 5.60, 3.55, Vector3(-10.62,  5.40,  -5.64), Vector3( -5.20,  1.80,  -1.20), 3.50)
	_place_stairs(g_stone, "Stairs_MtnLeg2a",      KIT + "kit_stone_stairs_15.glb", 3.4, 5.60, 3.55, Vector3( -4.85,  1.80,   5.10), Vector3( -7.80, -1.70,   9.20), 3.30)
	_place_stairs(g_stone, "Stairs_MtnLeg2b",      KIT + "kit_stone_stairs_15.glb", 3.4, 5.60, 3.55, Vector3( -8.45, -1.70,  12.15), Vector3( -8.50, -5.20,  17.20), 3.30)
	_place_stairs(g_stone, "Stairs_GateToPlaza",   KIT + "kit_stone_stairs_6.glb",  3.8, 3.20, 1.35, Vector3( -8.00, -5.20,  20.85), Vector3( -6.80, -6.40,  23.20), 3.90)
	_place_stairs(g_stone, "Stairs_InnGrand",      KIT + "kit_stone_stairs_6.glb",  3.8, 3.20, 1.35, Vector3(  9.80, -5.20,  18.80), Vector3(  8.80, -6.40,  22.00), 4.20)
	_place_stairs(g_stone, "Stairs_PlazaToBridge", KIT + "kit_stone_stairs_6.glb",  3.8, 3.20, 1.35, Vector3(  0.20, -6.40,  31.60), Vector3(  1.38, -7.98,  35.15), 4.40)

	# =====================================================================
	# 4. NW PEAK LANDMARKS (Asking-the-Dao Pavilion & Dragon Stele)
	# =====================================================================
	var g_peak := _group(_root, "PeakLandmarks")
	_place(g_peak, MOD + "pavilion_hero_v1.glb", "AskingTheDaoPavilion", Vector3(-17.40, 6.68, -16.80),  28.0)
	_place(g_peak, MOD + "dragon_stele.glb",     "PeakDragonStele",      Vector3( -7.60, 5.76, -12.00), -24.0)

	# =====================================================================
	# 5. TWO-TIER ASYMMETRIC QINGLAN ANCIENT TOWN (ZERO legacy chibi NPCs!)
	# =====================================================================
	var g_town := _group(_root, "QinglanTown")
	_place(g_town, MOD + "qinglan/market_archway.glb",        "MarketArchway",         Vector3( -8.50, -5.20, 19.00),   0.0)
	_place(g_town, MOD + "market_notice_board.glb",   "TownNoticeBoard",       Vector3( -4.75, -5.20, 19.45), -18.0)
	_place(g_town, MOD + "qinglan/market_inn.glb",            "MarketInn",             Vector3( 12.20, -5.20, 13.60), -14.0)
	_place(g_town, MOD + "qinglan/shop_blacksmith.glb",       "ShopBlacksmith",        Vector3(-15.16, -6.4, 25.36), 2.0)
	_place(g_town, MOD + "qinglan/shop_general.glb",          "ShopGeneral",           Vector3(14.55, -6.4, 24.2), -9.0)
	_place(g_town, MOD + "qinglan/hill_cottage.glb", "TownWestHillCottage",   Vector3(-18.86, -6.365, 18.32), 0.0)
	_place(g_town, MOD + "qinglan/inn_annex.glb",        "TownEastInnAnnex",      Vector3(25.75, -6.4, 17.05), -4.0)
	_place(g_town, MOD + "qinglan/market_courtyard_wall.glb", "TownInnWestGardenWall", Vector3(0.35, -6.4, 18.75), -12.0)
	_place(g_town, MOD + "qinglan/market_woodshed.glb", "MarketWoodshed", Vector3(19.62, -6.40, 23.68), -9.0)
	_place(g_town, MOD + "produce_stall.glb",         "ProduceStall",          Vector3( -7.80, -6.40, 27.60),  12.0)
	_place(g_town, MOD + "tea_stall.glb",             "TeaStall",              Vector3(  6.40, -6.40, 28.40), -16.0)
	_place(g_town, MOD + "market_tea_table.glb",      "TownTeaTableE",         Vector3( 10.60, -6.40, 28.80), -12.0, Vector3.ONE * 0.96)
	_place(g_town, MOD + "market_handcart.glb",       "TownHandcartW",         Vector3(-11.54, -6.4, 29.08), 76.0, Vector3.ONE * 0.92)
	_place(g_town, MOD + "market_lantern_post.glb",   "V2LanternPost_W",       Vector3(-10.20, -6.40, 25.80),   8.0)
	_place(g_town, MOD + "market_lantern_post.glb",   "V2LanternPost_SW",      Vector3( -5.20, -6.40, 30.80), -72.0)
	_place(g_town, MOD + "market_lantern_post.glb",   "V2LanternPost_E",       Vector3(  4.20, -6.40, 26.80),  84.0)
	_place(g_town, MOD + "market_lantern_post.glb",   "V2LanternPost_SE",      Vector3( 11.40, -6.40, 25.20), 166.0)

	# =====================================================================
	# 6. SOUTH VALLEY STREAM LANDMARKS (17° Bridge, Waterwheel Mill, Pier, Boat, Pavilion)
	# =====================================================================
	var g_valley := _group(_root, "ValleyLandmarks")
	_place(g_valley, MOD + "stone_arch_bridge.glb",  "V2AngledArchBridge",   Vector3(  3.00, -7.98, 40.40),  17.0)
	var mill := _place(g_valley, MOD + "waterwheel_mill.glb", "V2EastWaterwheelMill", Vector3(15.20, -7.86, 33.60), -14.0)
	if mill != null:
		_place(mill, MOD + "waterwheel_wheel.glb",   "RotatingWaterwheel",   Vector3(  2.45,  0.58,  2.48),   0.0)
	_place(g_valley, MOD + "river_pier.glb",         "V2WestFerryPier",      Vector3( -9.40, -7.98, 41.20), -14.0)
	_place(g_valley, MOD + "black_awning_boat.glb",  "BlackAwningBoat",      Vector3(-12.10, -8.56, 44.80),  16.0)
	_place(g_valley, MOD + "roadside_pavilion.glb",  "V2RoadsidePavilion",   Vector3( 13.40, -7.98, 49.40), -22.0, Vector3.ONE * 1.06)
	_place(g_valley, MOD + "waymarker_stele.glb",    "V2WaymarkerStele",     Vector3(  9.35, -7.98, 50.00), -18.0, Vector3.ONE * 1.06)

	# =====================================================================
	# 7. HERO PIXEL TREES (Camphor, Crimson Maples, Huangshan Pines, Willows, Bamboo)
	# =====================================================================
	var g_trees := _group(_root, "HeroTrees")
	_place(g_trees, MOD + "camphor_tree.glb", "CenturyCamphor", Vector3(-2.20, -6.40, 24.80), -18.0, Vector3.ONE * 0.78)

	var maples := [
		["Maple_PeakWest",    Vector3(-23.2,  5.10, -11.5),  24.0, 1.02],
		["Maple_PeakCliffE",  Vector3( -6.8,  5.05, -16.8), -36.0, 0.94],
		["Maple_Blacksmith",  Vector3(-21.66, -6.40, 25.74),  18.0, 0.94],
		["Maple_EastBank",    Vector3( 11.9, -7.98,  43.4), -28.0, 0.94], # Frames Waterwheel clearly unobstructed!
		["Maple_EastTown",    Vector3( 22.8, -6.40,  26.5),  52.0, 0.96],
	]
	for m in maples:
		_place(g_trees, MOD + "maple_tree.glb", m[0], m[1], m[2], Vector3.ONE * float(m[3]))

	var pines := [
		["Pine_PeakSkyW",     Vector3(-25.8,  5.10, -21.0),  15.0, 1.12],
		["Pine_PeakSkyN",     Vector3(-18.5,  5.15, -23.5), -42.0, 1.18],
		["Pine_PeakSkyNE",    Vector3( -9.5,  5.05, -21.8),  68.0, 1.14],
		["Pine_PeakRimE",     Vector3( -3.0,  1.65, -14.2), -18.0, 1.08],
		["Pine_MidCliffHero", Vector3( -6.0,  1.80,   1.2),  32.0, 0.96],
		["Pine_InnBackW",     Vector3(  3.8, -2.10,   6.2), -64.0, 1.04],
		["Pine_InnBackC",     Vector3( 11.2, -2.10,   2.8),  42.0, 1.06],
		["Pine_InnBackE",     Vector3( 21.5, -6.40,  11.8),  28.0, 1.08],
		["Pine_WestShoulder", Vector3(-16.2,  1.20,   1.2), 112.0, 1.02],
		["Pine_WestCliff1",   Vector3(-24.8, -2.20,  -3.5), -35.0, 1.06],
		["Pine_WestLedge1",   Vector3(-26.8, -4.95,  14.2),  52.0, 1.02],
		["Pine_WestValley",   Vector3(-24.5, -6.40,  31.5),  44.0, 1.06],
		["Pine_EastCanyon1",  Vector3( 28.5, -5.00,  28.5), -42.0, 1.04],
		["Pine_EastValley",   Vector3( 23.2, -7.98,  48.5), -54.0, 1.04],
		["Pine_RidgeNW",      Vector3(-32.0,  8.60, -26.0),  84.0, 1.24],
		["Pine_RidgeN1",      Vector3( -2.5,  7.60, -25.0), -25.0, 1.20],
		["Pine_RidgeN2",      Vector3( 12.5,  5.60, -14.0),  46.0, 1.22],
		["Pine_RidgeN3",      Vector3(  7.5,  6.20, -22.5), 118.0, 1.22],
		["Pine_RidgeNE1",     Vector3( 31.0,  5.50, -16.5), -72.0, 1.18],
		["Pine_RidgeNE2",     Vector3( 38.5,  2.10,  -4.0),  18.0, 1.16],
		["Pine_RidgeNE3",     Vector3( 35.5, -2.00,   6.5), -58.0, 1.12],
	]
	for p in pines:
		_place(g_trees, MOD + "huangshan_pine.glb", p[0], p[1], p[2], Vector3.ONE * float(p[3]))

	var willows := [
		["Willow_WestCoveBack", Vector3(-16.2, -7.98, 41.0),  22.0, 1.04], # Frames pier cleanly without blocking boat!
		["Willow_SWBridgehead", Vector3( -5.4, -7.98, 49.0), -34.0, 0.98], # Drapes gracefully over stream left of bridge!
		["Willow_EastMill",     Vector3( 10.6, -7.98, 33.4), -48.0, 0.98],
	]
	for w in willows:
		_place(g_trees, MOD + "willow.glb", w[0], w[1], w[2], Vector3.ONE * float(w[3]))

	var bamboos := [
		["Bamboo_SW_1", Vector3(-12.2, -7.98, 53.5),  14.0, 1.02],
		["Bamboo_SW_2", Vector3(-14.8, -7.98, 55.8),  72.0, 1.06],
		["Bamboo_SW_3", Vector3( -9.5, -7.98, 56.8), -35.0, 1.04],
		["Bamboo_SW_4", Vector3(-17.2, -7.98, 52.2), 118.0, 1.04],
		["Bamboo_SW_5", Vector3(-11.4, -7.98, 60.2), -64.0, 1.08],
		["Bamboo_SW_6", Vector3( -6.8, -7.98, 59.4),  28.0, 0.98],
		["Bamboo_SE_1", Vector3( 18.4, -7.98, 56.8), -44.0, 1.04],
	]
	for b in bamboos:
		_place(g_trees, MOD + "bamboo_clump.glb", b[0], b[1], b[2], Vector3.ONE * float(b[3]))

	# =====================================================================
	# 8. TRUE VOLUMETRIC 3D PIXEL SHRUBS (ZERO 2D cardboard grass tufts!)
	# =====================================================================
	var g_shrubs := _group(_root, "VolumetricShrubs")
	var shrubs := [
		["Shrub_PeakE",       MOD + "shrub_leafy_round.glb",  Vector3( -6.2,  5.40, -10.8),  16.0, 0.94],
		["Shrub_PeakW",       MOD + "shrub_white_flower.glb", Vector3(-19.8,  5.15, -10.2), -24.0, 1.05],
		["Shrub_MidDeck",     MOD + "shrub_low_herb.glb",     Vector3( -3.6,  1.80,   4.6),  32.0, 0.92],
		["Shrub_SouthWallW",  MOD + "shrub_leafy_round.glb",  Vector3( -2.8, -7.98,  35.6),  14.0, 0.98],
		["Shrub_SouthWallE",  MOD + "shrub_leafy_round.glb",  Vector3(  5.6, -7.98,  34.2), -22.0, 0.96],
		["Shrub_InnTerrace",  MOD + "shrub_white_flower.glb", Vector3(  5.2, -5.20,  16.2),  28.0, 1.02],
		["Shrub_TownW",       MOD + "shrub_low_herb.glb",     Vector3(-18.3, -6.40, 28.25), -18.0, 0.96],
		["Shrub_TownE",       MOD + "shrub_hedge_wide.glb",   Vector3( 18.4, -6.40,  27.5), -14.0, 1.08],
		["Shrub_BankNW",      MOD + "shrub_white_flower.glb", Vector3( -1.8, -7.98,  37.8), -12.0, 1.18],
		["Shrub_BankPier",    MOD + "shrub_low_herb.glb",     Vector3( -5.2, -7.98,  39.6),  24.0, 1.02],
		["Shrub_BridgeSW",    MOD + "shrub_leafy_round.glb",  Vector3(  0.6, -7.98,  47.2),  18.0, 1.04],
		["Shrub_BridgeSE",    MOD + "shrub_white_flower.glb", Vector3(  6.8, -7.98,  47.8), -20.0, 1.12],
		["Shrub_PavilionN",   MOD + "shrub_hedge_wide.glb",   Vector3( 10.6, -7.98,  47.4), -16.0, 1.14],
		["Shrub_SouthMeadow", MOD + "shrub_leafy_round.glb",  Vector3( -3.6, -7.98,  53.8),  36.0, 1.04],
		["Shrub_SouthEast",   MOD + "shrub_low_herb.glb",     Vector3( 15.8, -7.98,  53.2), -30.0, 0.98],
		["Shrub_WestLedge",   MOD + "shrub_leafy_round.glb",  Vector3(-25.8, -4.95,  15.2),  42.0, 1.10],
		["Shrub_ShelfCamphor",MOD + "shrub_hedge_wide.glb",   Vector3(  3.2, -2.10,   7.2), -14.0, 1.16],
		["Shrub_ShelfInnN",   MOD + "shrub_white_flower.glb", Vector3(  6.4, -2.10,   4.8),  22.0, 1.12],
		["Shrub_WestShelf2",  MOD + "shrub_leafy_round.glb",  Vector3(-19.2, -2.20,   5.2), -28.0, 1.14],
		["Shrub_EastShelf",   MOD + "shrub_hedge_wide.glb",   Vector3( 26.2, -6.45,  33.2),  18.0, 1.15],
	]
	for sp in shrubs:
		_place(g_shrubs, sp[1], sp[0], sp[2], sp[3], Vector3.ONE * float(sp[4]))

	# Pack & save native Godot 4.7 scene!
	var packed := PackedScene.new()
	var err := packed.pack(_root)
	if err != OK:
		push_error("PackedScene.pack failed: %d" % err)
		quit(1)
		return
	err = ResourceSaver.save(packed, "res://scenes/world_v2.tscn")
	if err != OK:
		push_error("ResourceSaver.save failed: %d" % err)
		quit(1)
		return
	print("SAVED_EDITABLE_SCENE res://scenes/world_v2.tscn OK! (total_children=%d)" % _root.get_child_count())
	_root.free()
	_cache.clear()
	quit(0)
