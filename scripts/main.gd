extends Node2D

## Дом Беллы — главная комната.
## Состояние игры (потребности, монеты, покупки) хранится в GS (scripts/game_state.gd).

const VIEW := Vector2(1600, 900)

# --- Где стоит Белла (точка — её лапы) и поправка размера позы. ---
# Позы нарисованы в разном масштабе, поэтому у каждой свой "size":
# чем больше число, тем мельче поза на экране. Цифры можно двигать.
const POSES := {
	"idle":    {"tex": "bella_idle",    "pos": Vector2(800, 712),  "size": 1.0},
	"eat":     {"tex": "bella_eat",     "pos": Vector2(1190, 790), "size": 1.4},
	"sleep":   {"tex": "bella_sleep",   "pos": Vector2(1450, 688), "size": 1.4},
	"play":    {"tex": "bella_play",    "pos": Vector2(760, 718),  "size": 1.13},
	"wash":    {"tex": "bella_wash",    "pos": Vector2(800, 716),  "size": 1.12},
	"stretch": {"tex": "bella_stretch", "pos": Vector2(800, 716),  "size": 1.18},
}
const BELLA_HEIGHT := 380.0  # рост Беллы в позе «сидит», в пикселях

const NEED_INFO := {
	"hunger": {"icon": "icon_food",  "color": Color("#ff9d5c"), "name": "Сытость"},
	"clean":  {"icon": "icon_wash",  "color": Color("#8fd3ff"), "name": "Чистота"},
	"fun":    {"icon": "icon_play",  "color": Color("#ff5fc8"), "name": "Веселье"},
	"energy": {"icon": "icon_sleep", "color": Color("#ffe066"), "name": "Энергия"},
}
const ACTIONS := [
	{"id": "food",  "icon": "icon_food",  "label": "Покормить"},
	{"id": "wash",  "icon": "icon_wash",  "label": "Помыть"},
	{"id": "play",  "icon": "icon_play",  "label": "Поиграть"},
	{"id": "sleep", "icon": "icon_sleep", "label": "Уложить спать"},
	{"id": "game",  "icon": "icon_game",  "label": "Мини-игра"},
	{"id": "shop",  "icon": "icon_shop",  "label": "Магазин"},
]

# --- Что говорит Белла ---
const LINES := {
	"hungry": ["Где моя рыбка?..", "Миска пустая. Это возмутительно.", "Я сейчас кого-нибудь съем...", "Кормить будут сегодня?"],
	"dirty": ["Я вся липкая...", "Помой меня. Но только тёплой водой!", "Фу, что это на мне?"],
	"sad": ["Скууучно...", "Поиграй со мной!", "Никто меня не развлекает...", "Может, порыбачим?"],
	"sleepy": ["Глаза закрываются...", "Пора баиньки...", "Уложи меня спать, а?"],
	"happy": ["Жизнь удалась.", "Я самая красивая кошка в этом доме.", "Мур.", "Обожаю такие вечера.", "Ты молодец. Иногда."],
	"playful": ["Давай играть!", "Где мой клубок?", "Я полна сил!"],
	"pet": ["Мурр...", "Ещё!", "Ладно, можно.", "Только за ушком!", "Мррр-мяу."],
	"wash": ["Брр... ну ладно.", "Вода — это предательство.", "Теперь я сияю."],
	"wash_soap": ["Ммм, пахнет розами!", "С этим мылом даже приятно."],
	"play": ["Поймала!", "Ещё, ещё!", "Я охотница!"],
	"tired": ["Я слишком устала для игр...", "Дай поспать сначала."],
	"wake": ["Мяу... уже утро?", "Я не спала. Я думала."],
}

var tex := {}
var bella: Sprite2D
var night: CanvasModulate
var ui: Control
var mood_icon: TextureRect
var mood_label: Label
var sleep_label: Label
var coins_label: Label
var level_label: Label
var xp_bar: ProgressBar
var bars := {}
var fills := {}
var bubble: PanelContainer

var pose := "idle"
var busy := false
var overlay_open := false
var base_scale := 1.0
var cur_scale := 1.0
var pose_tween: Tween
var save_timer := 0.0
var idle_timer := 0.0
var talk_timer := 12.0
var pet_cooldown := 0.0
var pending_level := 0
var shop_dim: Control
var shop_col: VBoxContainer
var shop_tab := "outfits"
var pending_line := ""


func _ready() -> void:
	randomize()
	_build_scene()
	_build_ui()
	GS.coins_changed.connect(func(_v): _update_header())
	GS.xp_changed.connect(_update_header)
	GS.level_up.connect(_on_level_up)
	if GS.sleeping:
		_set_sleeping(true, true)
	else:
		_set_pose("idle")
	_apply_light(true)
	_update_ui()
	_update_header()
	_show_daily_gift.call_deferred()


func _tex(name: String) -> Texture2D:
	if not tex.has(name):
		tex[name] = load("res://assets/%s.png" % name)
	return tex[name]


# ================= Сцена =================

func _build_scene() -> void:
	var bg := Sprite2D.new()
	bg.texture = _tex("room_living")
	bg.centered = false
	bg.scale = VIEW / bg.texture.get_size()
	add_child(bg)

	bella = Sprite2D.new()
	add_child(bella)
	base_scale = BELLA_HEIGHT / _tex("bella_idle").get_size().y

	night = CanvasModulate.new()
	add_child(night)


func _hide_bubble() -> void:
	if bubble and is_instance_valid(bubble):
		bubble.queue_free()


func _set_pose(p: String) -> void:
	if bella.texture and bella.position.distance_to(POSES[p]["pos"]) > 40.0:
		_hide_bubble()  # Белла переходит в другое место — облачко не должно висеть в воздухе
	pose = p
	var info: Dictionary = POSES[p]
	var t := _tex(info["tex"])
	cur_scale = base_scale / float(info["size"])
	if p == "idle" and GS.outfit != "":
		# в одежде: своя картинка, масштаб — чтобы рост совпал с обычной Беллой
		var o: Dictionary = GS.OUTFITS[GS.outfit]
		t = _tex(o["tex"])
		cur_scale = BELLA_HEIGHT / float(o["h"])
	bella.texture = t
	bella.offset = Vector2(0, -t.get_size().y / 2.0)  # точка привязки — лапы
	bella.position = info["pos"]
	if pose_tween:
		pose_tween.kill()
	# маленький «пружинящий» эффект при смене позы
	bella.scale = Vector2(cur_scale * 1.06, cur_scale * 0.94)
	pose_tween = create_tween()
	pose_tween.tween_property(bella, "scale", Vector2.ONE * cur_scale, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if p == "idle" or p == "sleep":
		pose_tween.tween_callback(_start_breathing)


func _start_breathing() -> void:
	if pose_tween:
		pose_tween.kill()
	var amp := 1.015 if pose == "idle" else 1.03
	pose_tween = create_tween().set_loops()
	pose_tween.tween_property(bella, "scale", Vector2(cur_scale, cur_scale * amp), 1.5).set_trans(Tween.TRANS_SINE)
	pose_tween.tween_property(bella, "scale", Vector2.ONE * cur_scale, 1.5).set_trans(Tween.TRANS_SINE)


func _bella_top() -> Vector2:
	return bella.position - Vector2(0, bella.texture.get_size().y * cur_scale)


## Освещение = цвет выбранной атмосферы, а во сне ещё и приглушённый свет.
func _apply_light(instant := false) -> void:
	var c: Color = GS.THEMES[GS.theme]["color"]
	if GS.sleeping:
		c = c * Color(0.45, 0.42, 0.75)
	if instant:
		night.color = c
	else:
		create_tween().tween_property(night, "color", c, 1.0)


# ================= Интерфейс =================

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)

	# --- Шкалы потребностей (вверху слева) ---
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.box(Color(0.12, 0.05, 0.25, 0.8), UIKit.PINK, 20))
	ui.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)
	for k in NEED_INFO:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 8)
		item.tooltip_text = NEED_INFO[k]["name"]
		var icon := TextureRect.new()
		icon.texture = _tex(NEED_INFO[k]["icon"])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(54, 54)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(160, 24)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var back := UIKit.box(Color(0.05, 0.02, 0.12, 0.9), UIKit.DARK, 12, 3, 0)
		var fill := UIKit.box(NEED_INFO[k]["color"], UIKit.DARK, 12, 3, 0)
		bar.add_theme_stylebox_override("background", back)
		bar.add_theme_stylebox_override("fill", fill)
		item.add_child(icon)
		item.add_child(bar)
		row.add_child(item)
		bars[k] = bar
		fills[k] = fill
	panel.position = Vector2(20, 20)

	# --- Монеты и дружба ---
	var hdr := PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", UIKit.box(Color(0.12, 0.05, 0.25, 0.8), UIKit.PINK, 20))
	ui.add_child(hdr)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	hdr.add_child(hrow)
	var coin := CoinIcon.new(42)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(coin)
	coins_label = UIKit.label("0", 30, UIKit.GOLD)
	coins_label.custom_minimum_size = Vector2(70, 0)
	hrow.add_child(coins_label)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 2)
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_label = UIKit.label("Дружба · 1", 20)
	xp_bar = ProgressBar.new()
	xp_bar.show_percentage = false
	xp_bar.custom_minimum_size = Vector2(130, 12)
	xp_bar.add_theme_stylebox_override("background", UIKit.box(Color(0.05, 0.02, 0.12, 0.9), UIKit.DARK, 6, 2, 0))
	xp_bar.add_theme_stylebox_override("fill", UIKit.box(UIKit.MINT, UIKit.DARK, 6, 2, 0))
	lv.add_child(level_label)
	lv.add_child(xp_bar)
	hrow.add_child(lv)
	hdr.position = Vector2(1062, 20)
	hdr.tooltip_text = "Дружба растёт, когда ты заботишься о Белле"

	# --- Портрет настроения (вверху справа) ---
	var mood_panel := PanelContainer.new()
	mood_panel.add_theme_stylebox_override("panel", UIKit.box(Color(0.12, 0.05, 0.25, 0.8), UIKit.PINK, 24))
	ui.add_child(mood_panel)
	var mood_box := VBoxContainer.new()
	mood_panel.add_child(mood_box)
	mood_icon = TextureRect.new()
	mood_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mood_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mood_icon.custom_minimum_size = Vector2(150, 150)
	mood_label = UIKit.label("", 22, Color.WHITE, true)
	mood_box.add_child(mood_icon)
	mood_box.add_child(mood_label)
	mood_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)

	# --- Кнопки действий (внизу по центру) ---
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 30)
	ui.add_child(buttons)
	for a in ACTIONS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		var b := TextureButton.new()
		b.texture_normal = _tex(a["icon"])
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(112, 112)
		b.pivot_offset = Vector2(56, 56)
		b.pressed.connect(_on_button.bind(a["id"], b))
		b.mouse_entered.connect(func(): b.modulate = Color(1.25, 1.25, 1.25))
		b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
		var l := UIKit.label(a["label"], 21, Color.WHITE, true)
		l.custom_minimum_size = Vector2(150, 0)
		col.add_child(b)
		col.add_child(l)
		buttons.add_child(col)
		if a["id"] == "sleep":
			sleep_label = l
	buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)


func _update_ui() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for k in GS.needs:
		var v: float = GS.needs[k]
		bars[k].value = v
		var low := v < 25.0
		fills[k].bg_color = Color("#ff3355") if low else NEED_INFO[k]["color"]
		bars[k].modulate.a = (0.65 + 0.35 * sin(t * 6.0)) if low else 1.0
	var m := _mood()
	mood_icon.texture = _tex("mood_" + m[0])
	mood_label.text = m[1]


func _update_header() -> void:
	coins_label.text = str(GS.coins)
	level_label.text = "Дружба · %d" % GS.level
	xp_bar.max_value = GS.xp_to_next()
	xp_bar.value = GS.xp


## [картинка, подпись, ключ реплик]
func _mood() -> Array:
	if GS.sleeping:
		return ["sleepy", "Спит", ""]
	var lowest := "hunger"
	for k in GS.needs:
		if GS.needs[k] < GS.needs[lowest]:
			lowest = k
	if GS.needs[lowest] < 30.0:
		match lowest:
			"hunger": return ["hungry", "Голодная", "hungry"]
			"clean": return ["dirty", "Грязнуля", "dirty"]
			"fun": return ["sad", "Скучает", "sad"]
			"energy": return ["sleepy", "Устала", "sleepy"]
	if GS.needs[lowest] > 70.0:
		return ["happy", "Довольная", "happy"]
	if GS.needs["fun"] > 60.0:
		return ["playful", "Игривая", "playful"]
	return ["sad", "Скучает", "sad"]


func _float_text(txt: String, color: Color, at := Vector2.ZERO) -> void:
	var l := UIKit.label(txt, 32, color)
	ui.add_child(l)
	var p := at if at != Vector2.ZERO else _bella_top() + Vector2(-70, -10)
	l.position = p
	var t := create_tween().set_parallel()
	t.tween_property(l, "position:y", p.y - 90, 1.4)
	t.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.4)
	t.chain().tween_callback(l.queue_free)


## Белла что-то говорит (облачко над головой).
func say(text: String, dur := 3.5) -> void:
	if bubble and is_instance_valid(bubble):
		bubble.queue_free()
	bubble = PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", UIKit.box(Color("#fff2fb"), UIKit.DARK, 18, 3, 12))
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 21)
	l.add_theme_color_override("font_color", UIKit.DARK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(clampf(text.length() * 11.0 + 10.0, 90.0, 300.0), 0)
	bubble.add_child(l)
	ui.add_child(bubble)
	bubble.modulate.a = 0.0
	var b := bubble
	await get_tree().process_frame
	if not is_instance_valid(b):
		return
	var top := _bella_top()
	var pos := Vector2(top.x + 30, top.y - b.size.y - 4)
	pos.x = clampf(pos.x, 10, VIEW.x - b.size.x - 10)
	pos.y = clampf(pos.y, 110, VIEW.y - b.size.y - 10)
	b.position = pos + Vector2(0, 10)
	var t := b.create_tween()
	t.set_parallel()
	t.tween_property(b, "modulate:a", 1.0, 0.2)
	t.tween_property(b, "position:y", pos.y, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.chain().tween_interval(dur)
	t.chain().tween_property(b, "modulate:a", 0.0, 0.3)
	t.chain().tween_callback(b.queue_free)


func _say_random(key: String) -> void:
	if LINES.has(key):
		say(LINES[key].pick_random())


func _banner(text: String, color: Color) -> void:
	var l := UIKit.label(text, 44, color, true)
	l.custom_minimum_size = Vector2(VIEW.x, 0)
	l.position = Vector2(0, 150)
	ui.add_child(l)
	l.pivot_offset = Vector2(VIEW.x / 2.0, 30)
	l.scale = Vector2(0.6, 0.6)
	var t := create_tween()
	t.tween_property(l, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(1.6)
	t.tween_property(l, "modulate:a", 0.0, 0.5)
	t.tween_callback(l.queue_free)


# ================= Действия =================

func _on_button(id: String, b: TextureButton) -> void:
	GS.sfx("pop")
	var t := create_tween()
	t.tween_property(b, "scale", Vector2(0.88, 0.88), 0.06)
	t.tween_property(b, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if overlay_open:
		return
	match id:
		"sleep":
			_set_sleeping(not GS.sleeping)
		"food":
			_open_food_menu()
		"shop":
			_open_shop()
		"game":
			_start_minigame()
		_:
			_do_action(id)


func _do_action(id: String) -> void:
	if busy:
		return
	if id == "play" and GS.needs["energy"] < 15.0:
		_say_random("tired")
		return
	if GS.sleeping:
		_set_sleeping(false, false, true)
	busy = true
	match id:
		"wash":
			GS.needs["clean"] = 100.0
			GS.sfx("splash")
			_set_pose("wash")
			_float_text("чистенькая!", NEED_INFO["clean"]["color"])
			if GS.has("soap"):
				GS.change_need("fun", 10.0)
				_say_random("wash_soap")
			else:
				_say_random("wash")
			GS.add_xp(3)
		"play":
			var bonus := 15.0 if GS.has("laser") else 0.0
			GS.change_need("fun", 30.0 + bonus)
			GS.change_need("energy", -8.0)
			_set_pose("play")
			_float_text("+%d веселье" % int(30 + bonus), NEED_INFO["fun"]["color"])
			_say_random("play")
			GS.add_xp(3)
	_update_ui()
	await get_tree().create_timer(2.6).timeout
	if not GS.sleeping:
		_set_pose("idle")
	busy = false
	GS.save_game()


func _feed(food: Dictionary) -> void:
	if busy or not GS.spend(int(food["price"])):
		return
	if GS.sleeping:
		_set_sleeping(false, false, true)
	busy = true
	GS.change_need("hunger", float(food["hunger"]))
	GS.change_need("fun", float(food["fun"]))
	GS.add_xp(int(food["xp"]))
	_set_pose("eat")
	_float_text("+%d сытость" % int(food["hunger"]), NEED_INFO["hunger"]["color"])
	_update_ui()
	await get_tree().create_timer(2.6).timeout
	if not GS.sleeping:
		_set_pose("idle")
		say(food["line"])
	busy = false
	GS.save_game()


func _set_sleeping(on: bool, instant := false, silent := false) -> void:
	GS.sleeping = on
	_apply_light(instant)
	sleep_label.text = "Разбудить" if on else "Уложить спать"
	if bubble and is_instance_valid(bubble):
		bubble.queue_free()
	if on:
		_set_pose("sleep")
	else:
		_set_pose("stretch")
		if not silent:
			_say_random("wake")
		await get_tree().create_timer(1.6).timeout
		if not GS.sleeping and pose == "stretch":
			_set_pose("idle")
	_update_ui()


func _pet() -> void:
	if GS.sleeping:
		_float_text("тсс... спит", Color.WHITE)
		return
	if pet_cooldown > 0.0:
		return
	pet_cooldown = 1.2
	GS.change_need("fun", 3.0)
	GS.add_xp(1)
	_float_text("мур!", NEED_INFO["fun"]["color"])
	GS.sfx("purr", -2.0, randf_range(0.9, 1.1))
	if randf() < 0.5:
		_say_random("pet")
	if pose == "idle":
		_set_pose("idle")  # пружинка


func _unhandled_input(event: InputEvent) -> void:
	if overlay_open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local := bella.to_local(get_global_mouse_position())
		if bella.get_rect().has_point(local):
			_pet()


func _on_level_up(lv: int) -> void:
	GS.add_coins(10)
	if overlay_open:
		pending_level = lv  # покажем, когда закроется окно / мини-игра
		return
	_banner("Дружба: уровень %d!  +10 монет" % lv, UIKit.MINT)
	if not GS.sleeping and not overlay_open:
		say("Ты мне нравишься всё больше.")


# ================= Окна: еда, магазин, подарок =================

func _open_food_menu() -> void:
	if busy:
		return
	overlay_open = true
	var m := UIKit.modal(ui, "Чем покормить Беллу?", 980)
	var dim: Control = m[0]
	var col: VBoxContainer = m[1]
	col.add_child(_coins_line())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	for f in GS.FOODS:
		var eff := "+%d сытость" % int(f["hunger"])
		if int(f["fun"]) > 0:
			eff += "\n+%d веселье" % int(f["fun"])
		var price := int(f["price"])
		var btn_text := "Бесплатно" if price == 0 else "%d монет" % price
		var card := _card(f["img"], f["tint"], f["name"], eff, btn_text, GS.coins >= price)
		row.add_child(card[0])
		var btn: Button = card[1]
		btn.pressed.connect(func():
			UIKit.close_modal(dim)
			overlay_open = false
			_feed(f))
	col.add_child(_close_button(dim))


func _open_shop() -> void:
	overlay_open = true
	var m := UIKit.modal(ui, "Магазин", 1240)
	shop_dim = m[0]
	shop_col = m[1]
	shop_col.add_theme_constant_override("separation", 14)
	_fill_shop(shop_tab)


## Перерисовать содержимое магазина (после покупки или смены вкладки).
func _fill_shop(tab: String) -> void:
	shop_tab = tab
	for i in range(shop_col.get_child_count() - 1, 0, -1):  # всё, кроме заголовка
		var c := shop_col.get_child(i)
		shop_col.remove_child(c)
		c.queue_free()
	shop_col.add_child(_coins_line())

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 12)
	for tdef in [["outfits", "Гардероб"], ["upgrades", "Для Беллы"], ["themes", "Комната"]]:
		var active: bool = tdef[0] == tab
		var tb := UIKit.button(tdef[1], 24, UIKit.PINK if active else Color("#4a2a78"))
		tb.pressed.connect(func():
			GS.sfx("pop")
			_fill_shop(tdef[0]))
		tabs.add_child(tb)
	shop_col.add_child(tabs)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	shop_col.add_child(row)

	match tab:
		"outfits":
			for id in GS.OUTFITS:
				var o: Dictionary = GS.OUTFITS[id]
				var owned := GS.has("outfit_" + id)
				var worn: bool = GS.outfit == id
				var text := "Снять" if worn else ("Надеть" if owned else "%d монет" % int(o["price"]))
				var card := _card(o["tex"], Color.WHITE, o["name"], "", text,
					owned or GS.coins >= int(o["price"]), 188, Vector2(120, 190))
				row.add_child(card[0])
				var btn: Button = card[1]
				btn.pressed.connect(func():
					if worn:
						_wear("")
					elif owned or GS.buy("outfit_" + id, int(o["price"])):
						_wear(id)
					_fill_shop("outfits"))
		"upgrades":
			for id in GS.UPGRADES:
				var u: Dictionary = GS.UPGRADES[id]
				var owned := GS.has(id)
				var card := _card_h(u["img"], u["name"], u["desc"],
					"Куплено" if owned else "%d монет" % int(u["price"]), not owned and GS.coins >= int(u["price"]))
				row.add_child(card[0])
				var btn: Button = card[1]
				btn.pressed.connect(func():
					if GS.buy(id, int(u["price"])):
						_banner("Куплено: " + u["name"], UIKit.GOLD)
						_fill_shop("upgrades"))
		"themes":
			for id in GS.THEMES:
				var th: Dictionary = GS.THEMES[id]
				var owned: bool = int(th["price"]) == 0 or GS.has("theme_" + id)
				var active: bool = GS.theme == id
				var text := "Выбрано" if active else ("Выбрать" if owned else "%d монет" % int(th["price"]))
				var enabled := not active and (owned or GS.coins >= int(th["price"]))
				var card := _card("room_living", th["color"], th["name"], "", text, enabled, 250, Vector2(210, 118))
				row.add_child(card[0])
				var btn: Button = card[1]
				btn.pressed.connect(func():
					if not owned and not GS.buy("theme_" + id, int(th["price"])):
						return
					GS.theme = id
					GS.save_game()
					_apply_light()
					_fill_shop("themes"))

	var close := UIKit.button("Закрыть", 24, Color("#6a4c93"))
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func():
		UIKit.close_modal(shop_dim)
		overlay_open = false
		if pending_line != "":
			say(pending_line)
			pending_line = "")
	shop_col.add_child(close)


## Надеть одежду (id) или снять (""). Одежда видна, когда Белла сидит.
func _wear(id: String) -> void:
	GS.outfit = id
	GS.save_game()
	if pose == "idle":
		_set_pose("idle")
	if id != "" and not GS.sleeping:
		pending_line = GS.OUTFITS[id]["line"]  # скажет, когда закроется магазин


func _show_daily_gift() -> void:
	var gift := GS.claim_daily()
	if gift <= 0:
		return
	overlay_open = true
	var title := "Добро пожаловать в Дом Беллы!" if GS.is_new_player else "Ежедневный подарок"
	var m := UIKit.modal(ui, title, 640)
	var dim: Control = m[0]
	var col: VBoxContainer = m[1]
	var c := CenterContainer.new()
	c.add_child(CoinIcon.new(110))
	col.add_child(c)
	col.add_child(UIKit.label("+%d монет" % gift, 44, UIKit.GOLD, true))
	if GS.daily_streak > 1:
		col.add_child(UIKit.label("Заходишь %d дн. подряд — подарок растёт!" % GS.daily_streak, 22, Color.WHITE, true))
	else:
		col.add_child(UIKit.label("Заходи каждый день — подарок будет расти.", 22, Color.WHITE, true))
	var b := UIKit.button("Забрать", 28, UIKit.PINK)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		UIKit.close_modal(dim)
		overlay_open = false
		_update_header()
		if not GS.sleeping:
			say("Привет! Я скучала. Немножко."))
	col.add_child(b)


func _coins_line() -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	h.add_child(UIKit.label("У тебя:", 24))
	var ci := CoinIcon.new(32)
	ci.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ci)
	h.add_child(UIKit.label(str(GS.coins), 26, UIKit.GOLD))
	return h


func _close_button(dim: Control) -> Control:
	var b := UIKit.button("Закрыть", 24, Color("#6a4c93"))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		UIKit.close_modal(dim)
		overlay_open = false)
	return b


## Карточка товара. Возвращает [карточка, кнопка].
func _card(img: String, tint: Color, title: String, desc: String, btn_text: String, enabled: bool,
		width := 280, img_size := Vector2(130, 130)) -> Array:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.box(Color(0.22, 0.1, 0.38, 0.95), UIKit.DARK, 20, 3, 14))
	card.custom_minimum_size = Vector2(width, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var tr := TextureRect.new()
	tr.texture = _tex(img)
	tr.modulate = tint
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = img_size
	v.add_child(tr)
	var tl := UIKit.label(title, 20 if width < 220 else 24, Color.WHITE, true)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size = Vector2(width - 30, 0)
	v.add_child(tl)
	if desc != "":
		var d := UIKit.label(desc, 18, Color(1, 1, 1, 0.85), true)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(width - 30, 0)
		v.add_child(d)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	var b := UIKit.button(btn_text, 22, UIKit.PINK)
	b.disabled = not enabled
	v.add_child(b)
	return [card, b]


## Горизонтальная карточка: картинка слева, текст и кнопка справа.
func _card_h(img: String, title: String, desc: String, btn_text: String, enabled: bool) -> Array:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.box(Color(0.22, 0.1, 0.38, 0.95), UIKit.DARK, 20, 3, 12))
	card.custom_minimum_size = Vector2(380, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var tr := TextureRect.new()
	tr.texture = _tex(img)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(90, 90)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tr)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UIKit.label(title, 22))
	var d := UIKit.label(desc, 17, Color(1, 1, 1, 0.85))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(240, 0)
	v.add_child(d)
	var b := UIKit.button(btn_text, 20, UIKit.PINK)
	b.disabled = not enabled
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(b)
	return [card, b]


# ================= Мини-игра =================

func _start_minigame() -> void:
	if busy:
		return
	if GS.needs["energy"] < 15.0:
		_say_random("tired")
		return
	if GS.sleeping:
		_set_sleeping(false, true, true)
	overlay_open = true
	if bubble and is_instance_valid(bubble):
		bubble.queue_free()
	var g := FishGame.new()
	add_child(g)
	g.closed.connect(func():
		overlay_open = false
		_update_ui()
		_update_header()
		if GS.needs["fun"] > 60.0:
			say("Это было весело!"))


# ================= Время =================

func _process(delta: float) -> void:
	GS.tick(delta / 60.0)
	if GS.sleeping and GS.needs["energy"] >= 100.0:
		_set_sleeping(false)
	_update_ui()
	pet_cooldown = maxf(0.0, pet_cooldown - delta)

	if not overlay_open and pending_level > 0:
		var lv := pending_level
		pending_level = 0
		_banner("Дружба: уровень %d!  +10 монет" % lv, UIKit.MINT)
		say("Ты мне нравишься всё больше.")

	if not overlay_open:
		# иногда Белла сама потягивается
		idle_timer += delta
		if idle_timer > 25.0:
			idle_timer = 0.0
			if pose == "idle" and not busy and not GS.sleeping:
				_idle_stretch()
		# иногда Белла что-то говорит
		talk_timer -= delta
		if talk_timer <= 0.0:
			talk_timer = randf_range(18.0, 35.0)
			if not busy:
				if GS.sleeping:
					say("Zzz...", 2.5)
				else:
					_say_random(_mood()[2])

	save_timer += delta
	if save_timer > 10.0:
		save_timer = 0.0
		GS.save_game()


func _idle_stretch() -> void:
	busy = true
	_set_pose("stretch")
	await get_tree().create_timer(2.0).timeout
	if pose == "stretch" and not GS.sleeping:
		_set_pose("idle")
	busy = false
