class_name Signs
## Draws sixteen invented shop signs into one atlas at start-up, and the sign of the hospital.

const SHOPS := [
	["SEA CAFÉ", "Coffee, cakes and the view", "17474d", "f2d9a0"], ["DAWN BAKERY", "Fresh bread from five", "7a2e1d", "f6e3bd"],
	["HARBOUR PHARMACY", "Open day and night", "e9e4d6", "1d6b45"], ["BEACON BOOKS", "New and second-hand", "22304f", "e8d9b2"],
	["HARBOUR FISH", "This morning's catch", "e6dcc4", "1c4f7a"], ["CAPTAIN'S WATCHES", "Sale and repair", "15130f", "d8b25a"],
	["SHORE BARBER", "Cuts and shaves", "f0e9da", "a3261c"], ["MANGO JUICE", "Pressed while you wait", "e08a1a", "3a1c08"],
	["HOTEL ASAL", "Rooms with a sea view", "5a1631", "f3cf8a"], ["MOON OPTICS", "Eye tests and glasses", "dfe5e2", "1e2a33"],
	["SILK & LINEN", "Fabrics by the metre", "3b1f4a", "efd7b0"], ["CITY PHONES", "Repairs in an hour", "0f5c78", "f5f1e4"],
	["UNCLE'S KITCHEN", "Lentils, rice and gossip", "b5301c", "ffe9b8"], ["CORNICHE CINEMA", "Tonight at nine", "101418", "ff6a4d"],
	["SPRING FLOWERS", "For every excuse", "2d5a34", "f4d6d2"], ["FAST TYRES", "Fitted in ten minutes", "e2b21c", "17140f"],
]
const CELL := Vector2i(1024, 192)
const FONTS := ["Lalezar-Regular", "Rakkas-Regular", "Cairo"]


static func atlas(parent: Node) -> ViewportTexture:
	var vp := _canvas(parent, CELL * 4)
	for i in SHOPS.size():
		var s: Array = SHOPS[i]
		var back := ColorRect.new()
		back.color = Color(s[2])
		back.position = Vector2((i % 4) * CELL.x, (i / 4) * CELL.y)
		back.size = CELL
		vp.add_child(back)
		var trim := ReferenceRect.new()
		trim.border_color = Color(s[3], 0.75)
		trim.border_width = 5.0
		trim.editor_only = false
		trim.position = Vector2(12, 12)
		trim.size = Vector2(CELL) - Vector2(24, 24)
		back.add_child(trim)
		_write(back, s[0], i % 2, 108, Color(s[3]), Rect2(24, 10, CELL.x - 48, 112))
		_write(back, s[1], 2, 34, Color(s[3], 0.9), Rect2(24, 118, CELL.x - 48, 60))
	return vp.get_texture()


## White on blue, like the road signs that lead there.
static func hospital(parent: Node) -> ViewportTexture:
	var vp := _canvas(parent, Vector2i(384, 640))
	var back := ColorRect.new()
	back.color = Color("134f8c")
	back.size = vp.size
	vp.add_child(back)
	_write(back, "H", 2, 400, Color.WHITE, Rect2(0, -10, 384, 440))
	_write(back, "HOSPITAL", 2, 76, Color.WHITE, Rect2(0, 420, 384, 90))
	_write(back, "PORT ASAL", 2, 48, Color("bcd9f2"), Rect2(0, 505, 384, 70))
	return vp.get_texture()


static func _canvas(parent: Node, size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(vp)
	return vp


static func _write(on: Control, text: String, font: int, size: int, color: Color, where: Rect2) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", load("res://assets/fonts/%s.ttf" % FONTS[font]))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = where.position
	l.size = where.size
	on.add_child(l)
