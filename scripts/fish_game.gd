class_name FishGame
extends CanvasLayer

## Мини-игра «Рыбный дождь»: Белла ловит падающих рыбок, огурцов надо избегать.
## Управление: мышь или стрелки / A и D.

signal closed

const VIEW := Vector2(1600, 900)
const GAME_TIME := 40.0
const CATCH_RADIUS := 90.0
const CATCHER_H := 240.0

var root: Control
var field: Field
var catcher: Sprite2D
var score_label: Label
var time_label: Label
var combo_label: Label
var center_label: Label

var state := "countdown"
var items: Array = []
var sparkles: Array = []
var stars: Array = []
var skyline: Array = []
var windows: Array = []
var time_left := GAME_TIME
var spawn_timer := 0.0
var score := 0
var combo := 0
var caught := 0
var target_x := VIEW.x / 2.0
var last_mouse := Vector2.ZERO
var hurt_timer := 0.0
var t := 0.0
var tex_normal: Texture2D
var tex_hurt: Texture2D
var tex_happy: Texture2D


class Field extends Node2D:
	var game: FishGame

	func _draw() -> void:
		var tt := game.t
		# луна
		draw_circle(Vector2(1300, 170), 120, Color(1, 0.9, 0.7, 0.08))
		draw_circle(Vector2(1300, 170), 90, Color(1, 0.92, 0.75, 0.12))
		draw_circle(Vector2(1300, 170), 70, Color("#ffe9b8"))
		draw_circle(Vector2(1275, 150), 12, Color("#f3d39a"))
		draw_circle(Vector2(1322, 192), 17, Color("#f3d39a"))
		draw_circle(Vector2(1318, 140), 7, Color("#f3d39a"))
		# силуэт города
		for b in game.skyline:
			draw_rect(b, Color("#1f0b40"))
		for w in game.windows:
			draw_rect(w, Color(1, 0.75, 0.4, 0.35 + 0.2 * sin(tt * 0.7 + w.position.x)))
		draw_rect(Rect2(0, 860, 1600, 40), Color("#1f0b40"))
		for s in game.stars:
			var a: float = 0.35 + 0.35 * sin(tt * float(s["sp"]) + float(s["ph"]))
			draw_circle(s["p"], s["r"], Color(1, 0.95, 1, a))
		for it in game.items:
			draw_set_transform(it["p"], it["rot"], Vector2.ONE * float(it["scale"]))
			match it["kind"]:
				"fish":
					_fish(Color("#ff9d5c"), Color("#ffd2a8"))
				"gold":
					_fish(Color("#ffd23f"), Color("#fff3b0"))
					_star(Vector2(10, -30), 9.0, 0.5 + 0.5 * sin(tt * 10.0))
					_star(Vector2(-30, 20), 6.0, 0.5 + 0.5 * cos(tt * 8.0))
				"cucumber":
					_cucumber()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for sp in game.sparkles:
			var c: Color = sp["c"]
			c.a = clampf(float(sp["life"]) * 2.0, 0.0, 1.0)
			draw_circle(sp["p"], float(sp["r"]) * (0.5 + float(sp["life"])), c)

	func _ellipse(rx: float, ry: float, off := Vector2.ZERO, n := 28) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in n:
			var a := TAU * i / n
			pts.append(off + Vector2(cos(a) * rx, sin(a) * ry))
		return pts

	func _outline(pts: PackedVector2Array, w := 4.0) -> void:
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, UIKit.DARK, w, true)

	func _fish(body: Color, belly: Color) -> void:
		var tail := PackedVector2Array([Vector2(-24, 0), Vector2(-52, -22), Vector2(-44, 0), Vector2(-52, 22)])
		draw_colored_polygon(tail, body.darkened(0.15))
		_outline(tail)
		var fin := PackedVector2Array([Vector2(-6, -16), Vector2(8, -30), Vector2(14, -15)])
		draw_colored_polygon(fin, body.darkened(0.15))
		_outline(fin, 3.0)
		var b := _ellipse(34, 19)
		draw_colored_polygon(b, body)
		draw_colored_polygon(_ellipse(24, 8, Vector2(2, 8)), belly)
		draw_arc(Vector2(10, 0), 12, -1.2, 1.2, 10, UIKit.DARK, 3.0, true)
		_outline(b)
		draw_circle(Vector2(20, -5), 6.5, Color.WHITE)
		draw_circle(Vector2(21.5, -5), 3.2, UIKit.DARK)

	func _cucumber() -> void:
		var pts := PackedVector2Array()
		for i in 13:
			var a := -PI / 2 + PI * i / 12.0
			pts.append(Vector2(30 + cos(a) * 17, sin(a) * 17))
		for i in 13:
			var a := PI / 2 + PI * i / 12.0
			pts.append(Vector2(-30 + cos(a) * 17, sin(a) * 17))
		draw_colored_polygon(pts, Color("#4caf50"))
		draw_line(Vector2(-30, -7), Vector2(30, -7), Color("#8fdc6e"), 4.0, true)
		for p in [Vector2(-22, 6), Vector2(-6, 9), Vector2(10, 5), Vector2(25, 9), Vector2(0, -2)]:
			draw_circle(p, 2.5, Color("#2e7d32"))
		_outline(pts)

	func _star(p: Vector2, r: float, a: float) -> void:
		var c := Color(1, 1, 0.85, a)
		draw_line(p - Vector2(r, 0), p + Vector2(r, 0), c, 3.0)
		draw_line(p - Vector2(0, r), p + Vector2(0, r), c, 3.0)


func _ready() -> void:
	layer = 10
	tex_normal = load("res://assets/mood_hungry.png")
	tex_hurt = load("res://assets/mood_dirty.png")
	tex_happy = load("res://assets/mood_happy.png")

	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	# ночное небо (непрозрачный фон, чтобы комната не мешала)
	var sky := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color("#140830"))
	grad.set_color(1, Color("#4a1d6b"))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 16
	gt.height = 256
	sky.texture = gt
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(sky)

	for i in 70:
		stars.append({"p": Vector2(randf() * VIEW.x, randf() * VIEW.y * 0.8), "r": randf_range(1.0, 2.6),
			"sp": randf_range(1.0, 3.0), "ph": randf() * TAU})

	var x := 0.0
	while x < VIEW.x:
		var w := randf_range(60.0, 140.0)
		var h := randf_range(90.0, 260.0)
		var r := Rect2(x, 880.0 - h, w, h + 20.0)
		skyline.append(r)
		for wy in range(int(r.position.y) + 18, 840, 34):
			for wx in range(int(x) + 12, int(x + w) - 16, 26):
				if randf() < 0.3:
					windows.append(Rect2(wx, wy, 10, 14))
		x += w + randf_range(0.0, 20.0)

	field = Field.new()
	field.game = self
	add_child(field)

	catcher = Sprite2D.new()
	catcher.texture = tex_normal
	_fit_catcher()
	catcher.position = Vector2(target_x, VIEW.y - 10)
	add_child(catcher)

	var hud := HBoxContainer.new()
	hud.add_theme_constant_override("separation", 60)
	root.add_child(hud)
	score_label = UIKit.label("Очки: 0", 36, UIKit.GOLD)
	time_label = UIKit.label("40", 44, Color.WHITE)
	combo_label = UIKit.label("", 32, UIKit.MINT)
	combo_label.custom_minimum_size = Vector2(220, 0)
	score_label.custom_minimum_size = Vector2(220, 0)
	hud.add_child(score_label)
	hud.add_child(time_label)
	hud.add_child(combo_label)
	hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)

	center_label = UIKit.label("", 96, Color.WHITE, true)
	center_label.custom_minimum_size = Vector2(VIEW.x, 0)
	center_label.position = Vector2(0, 300)
	root.add_child(center_label)

	var hint := UIKit.label("Двигай Беллу мышкой или стрелками. Лови рыбок, золотые — по 5 очков. Огурцы отнимают время!", 24, Color(1, 1, 1, 0.85), true)
	hint.custom_minimum_size = Vector2(VIEW.x, 0)
	hint.position = Vector2(0, 470)
	root.add_child(hint)
	var ht := hint.create_tween()
	ht.tween_interval(3.5)
	ht.tween_property(hint, "modulate:a", 0.0, 0.6)
	ht.tween_callback(hint.queue_free)

	_start_round()


func _fit_catcher() -> void:
	var s := CATCHER_H / catcher.texture.get_size().y
	catcher.scale = Vector2(s, s)
	catcher.offset = Vector2(0, -catcher.texture.get_size().y / 2.0)


func _start_round() -> void:
	GS.change_need("energy", -10.0)
	GS.change_need("hunger", -5.0)
	items.clear()
	sparkles.clear()
	score = 0
	combo = 0
	caught = 0
	time_left = GAME_TIME
	spawn_timer = 0.0
	hurt_timer = 0.0
	catcher.texture = tex_normal
	_fit_catcher()
	_update_hud()
	state = "countdown"
	for n in ["3", "2", "1", "Лови!"]:
		_pop_center(n)
		await get_tree().create_timer(0.7).timeout
	center_label.text = ""
	state = "play"


func _pop_center(text: String) -> void:
	center_label.text = text
	center_label.pivot_offset = Vector2(VIEW.x / 2.0, 60)
	center_label.scale = Vector2(1.6, 1.6)
	center_label.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(center_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	t += delta
	# управление
	var m := field.get_global_mouse_position()
	if m.distance_to(last_mouse) > 1.0:
		target_x = m.x
		last_mouse = m
	var dir := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir += 1.0
	target_x += dir * 900.0 * delta
	target_x = clampf(target_x, 90.0, VIEW.x - 90.0)
	if state != "result":
		var old_x := catcher.position.x
		catcher.position.x = lerpf(catcher.position.x, target_x, minf(1.0, 14.0 * delta))
		catcher.rotation = lerpf(catcher.rotation, clampf((catcher.position.x - old_x) * 0.01, -0.25, 0.25), 0.2)

	if hurt_timer > 0.0:
		hurt_timer -= delta
		if hurt_timer <= 0.0:
			catcher.texture = tex_normal
			_fit_catcher()

	if state == "play":
		time_left -= delta
		_spawn(delta)
		_move_items(delta)
		if time_left <= 0.0:
			time_left = 0.0
			_finish()
		_update_hud()

	for sp in sparkles:
		sp["p"] += sp["v"] * delta
		sp["v"].y += 500.0 * delta
		sp["life"] -= delta
	sparkles = sparkles.filter(func(s): return s["life"] > 0.0)
	field.queue_redraw()


func _spawn(delta: float) -> void:
	var progress := 1.0 - time_left / GAME_TIME
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	spawn_timer = lerpf(0.72, 0.3, progress) * randf_range(0.8, 1.2)
	var r := randf()
	var kind := "fish"
	if r < 0.07:
		kind = "gold"
	elif r < 0.07 + 0.16 + 0.14 * progress:
		kind = "cucumber"
	items.append({
		"p": Vector2(randf_range(80.0, VIEW.x - 80.0), -60.0),
		"v": lerpf(250.0, 520.0, progress) + randf() * 70.0,
		"kind": kind,
		"rot": randf() * TAU,
		"spin": randf_range(-2.5, 2.5),
		"ph": randf() * TAU,
		"scale": 1.7 if kind == "gold" else 1.5,
	})


func _move_items(delta: float) -> void:
	var mouth := catcher.position - Vector2(0, CATCHER_H * 0.55)
	var keep: Array = []
	for it in items:
		it["p"].y += float(it["v"]) * delta
		it["p"].x += sin(t * 2.0 + float(it["ph"])) * 40.0 * delta
		it["rot"] += float(it["spin"]) * delta
		if it["p"].distance_to(mouth) < CATCH_RADIUS:
			_on_catch(it)
			continue
		if it["p"].y > VIEW.y + 60.0:
			if it["kind"] == "fish":
				combo = 0
			continue
		keep.append(it)
	items = keep


func _mult() -> int:
	return mini(1 + combo / 8, 4)


func _on_catch(it: Dictionary) -> void:
	var p: Vector2 = it["p"]
	match it["kind"]:
		"fish":
			combo += 1
			var gain := _mult()
			score += gain
			caught += 1
			_burst(p, Color("#ff9d5c"), 10)
			GS.sfx("catch", 0.0, 1.0 + minf(combo, 20) * 0.03)
			_float("+%d" % gain, p, UIKit.GOLD)
			_bounce_catcher()
		"gold":
			combo += 1
			var gain := 5 * _mult()
			score += gain
			caught += 1
			_burst(p, UIKit.GOLD, 22)
			GS.sfx("coin", 2.0)
			_float("+%d!" % gain, p, UIKit.GOLD)
			catcher.texture = tex_happy
			_fit_catcher()
			hurt_timer = 0.6
			_bounce_catcher()
		"cucumber":
			combo = 0
			time_left = maxf(0.0, time_left - 3.0)
			_burst(p, Color("#4caf50"), 14)
			GS.sfx("bad")
			_float("Огурец! −3 сек", p, Color("#ff6b6b"))
			catcher.texture = tex_hurt
			_fit_catcher()
			hurt_timer = 0.7
			_shake()


func _burst(p: Vector2, c: Color, n: int) -> void:
	for i in n:
		var a := randf() * TAU
		sparkles.append({"p": p, "v": Vector2(cos(a), sin(a)) * randf_range(120.0, 380.0) - Vector2(0, 150),
			"life": randf_range(0.4, 0.8), "c": c, "r": randf_range(3.0, 6.0)})


func _float(text: String, p: Vector2, c: Color) -> void:
	var l := UIKit.label(text, 34, c)
	l.position = p + Vector2(-40, -60)
	root.add_child(l)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 80, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func _bounce_catcher() -> void:
	var s := catcher.scale
	var tw := create_tween()
	tw.tween_property(catcher, "scale", s * Vector2(1.12, 0.9), 0.06)
	tw.tween_property(catcher, "scale", s, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shake() -> void:
	var tw := create_tween()
	for i in 6:
		tw.tween_property(self, "offset", Vector2(randf_range(-14, 14), randf_range(-10, 10)), 0.04)
	tw.tween_property(self, "offset", Vector2.ZERO, 0.05)


func _update_hud() -> void:
	score_label.text = "Очки: %d" % score
	time_label.text = str(ceili(time_left))
	time_label.add_theme_color_override("font_color", Color("#ff6b6b") if time_left < 6.0 else Color.WHITE)
	combo_label.text = ("Комбо x%d" % _mult()) if _mult() > 1 else (("Серия: %d" % combo) if combo >= 3 else "")


func _finish() -> void:
	state = "result"
	items.clear()
	var new_record := score > GS.best_fish
	if new_record:
		GS.best_fish = score
	GS.games_played += 1
	GS.add_coins(score)
	GS.change_need("fun", 20.0)
	GS.add_xp(maxi(2, score / 2))
	GS.save_game()
	catcher.texture = tex_happy
	_fit_catcher()

	var m := UIKit.modal(root, "Время вышло!", 640)
	var dim: Control = m[0]
	var col: VBoxContainer = m[1]
	col.add_child(UIKit.label("Поймано рыбок: %d" % caught, 28, Color.WHITE, true))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	var ci := CoinIcon.new(44)
	ci.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ci)
	h.add_child(UIKit.label("+%d монет" % score, 40, UIKit.GOLD))
	col.add_child(h)
	if new_record and score > 0:
		col.add_child(UIKit.label("Новый рекорд!", 32, UIKit.MINT, true))
	else:
		col.add_child(UIKit.label("Рекорд: %d" % GS.best_fish, 24, Color(1, 1, 1, 0.8), true))
	col.add_child(UIKit.label("+20 веселья", 22, Color("#ff5fc8"), true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	var again := UIKit.button("Ещё раз", 26, UIKit.PINK)
	var tired: bool = GS.needs["energy"] < 15.0
	again.disabled = tired
	again.pressed.connect(func():
		UIKit.close_modal(dim)
		_start_round())
	var home := UIKit.button("Домой", 26, Color("#6a4c93"))
	home.pressed.connect(func():
		closed.emit()
		queue_free())
	row.add_child(again)
	row.add_child(home)
	col.add_child(row)
	if tired:
		col.add_child(UIKit.label("Белла устала — ей нужно поспать", 20, Color(1, 1, 1, 0.7), true))
