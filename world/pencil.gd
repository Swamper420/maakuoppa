extends RefCounted
## The map as Pekka would draw it. 512 x 512, north up, the playable area of 480 m. L8 pencil on white paper is up to the notebook:
## R relief shading with contour lines (1 = bare paper), G forest cover, B lake, A = 1.

const Land := preload("land.gd")


static func draw(world: Node3D) -> Image:
	var land: Node3D = world.land
	var bytes := PackedByteArray()
	bytes.resize(512 * 512 * 4)
	var step := Defs.MAP_HALF * 2 / 512.0
	for j in 512:
		var z := (j + .5) * step - Defs.MAP_HALF
		for i in 512:
			var x := (i + .5) * step - Defs.MAP_HALF
			var h: float = land.height(x, z)
			var hx: float = land.height(x + 1.5, z)
			var hz: float = land.height(x, z + 1.5)
			var shade := clampf(1.0 - absf(hx - h) * .30 + (hx - h) * .18 + (hz - h) * .18, .45, 1)
			var line := floorf(h / 2.5)
			if line != floorf(hx / 2.5) or line != floorf(hz / 2.5):
				shade -= .32
			var k := (j * 512 + i) * 4
			var wet: bool = land.on_lake(x, z)
			bytes[k] = int(clampf(1.0 if wet else shade, 0, 1) * 255)
			bytes[k + 1] = int(land.cover(x, z) * 255)
			bytes[k + 2] = 255 if wet else 0
			bytes[k + 3] = 255
	return Image.create_from_data(512, 512, false, Image.FORMAT_RGBA8, bytes)
