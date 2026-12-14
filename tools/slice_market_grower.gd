extends SceneTree

# Import the five source poses at one sample per eight source pixels.
const COLORS := [
	0x281724,0x3a1e23,0x502b2b,0x663938,0x805047,0x915849,
	0x394346,0x50615f,0x657a75,0x80938a,0x95a59c,
	0x382e47,0x4b405a,0x5e5069,0x765140,0xa35c36,0xbb683c,
	0xb79372,0xd5b18d,0xecd0aa,0xf7dfbd,0xd18a61,0xf7b887,0xffcd9b,
	0xb75616,0xe5821c,0xffab2a,0x425f2a
]

func _init() -> void:
	var src := Image.load_from_file("res://assets/refs/market_grower_ref.png")
	var folder := "res://assets/sprites/market_grower"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var strip := Image.create(384,192,false,Image.FORMAT_RGBA8)
	var palette := Image.create(COLORS.size(),1,false,Image.FORMAT_RGB8)
	for i in COLORS.size():
		palette.set_pixel(i,0,Color.hex((COLORS[i]<<8)|255))
	palette.save_png("res://assets/refs/market_grower_palette.png")
	for d in 8:
		var pose := mini(d,8-d)
		var frame := Image.create(96,96,false,Image.FORMAT_RGBA8)
		for y in 72:
			for x in 40:
				var col := src.get_pixel([204,588,976,1371,1772][pose]+x*8-156,117+y*8)
				if col.a8<160 or (minf(col.r,col.b)-col.g)>0.24:
					continue
				var best := 10.0
				var idx := 0
				for k in COLORS.size():
					var c := palette.get_pixel(k,0)
					var err := Vector3(col.r-c.r,col.g-c.g,col.b-c.b).length_squared()
					if err<best:
						best=err
						idx=k
				frame.set_pixel(28+x,y+12,palette.get_pixel(idx,0))
		if d>4:
			frame.flip_x()
		var rect := frame.get_used_rect()
		var dst := Image.create(96,96,false,Image.FORMAT_RGBA8)
		dst.blit_rect(frame,rect,Vector2i(48-rect.size.x/2,89-rect.size.y))
		assert(dst.get_used_rect().end.y==89)
		assert(dst.save_png(folder+"/idle_d%d.png"%d)==OK)
		strip.blit_rect(dst,Rect2i(0,0,96,96),Vector2i(d%4,d/4)*96)
	strip.resize(1536,768,Image.INTERPOLATE_NEAREST)
	strip.save_png("res://blender_assets/market_review/grower_review.png")
	quit()
