extends Node

## Всё состояние игры в одном месте: потребности, монеты, дружба, покупки, сохранение.
## Доступно из любого скрипта как GS.

signal coins_changed(value: int)
signal xp_changed
signal level_up(level: int)

const SAVE_PATH := "user://save.json"

# --- Баланс потребностей ---
const DECAY := {"hunger": 1.2, "clean": 0.6, "fun": 1.0, "energy": 0.8}  # единиц в минуту
const SLEEP_RESTORE := 6.0     # энергии в минуту во сне
const OFFLINE_FACTOR := 0.1    # пока игра закрыта, всё убывает в 10 раз медленнее
const MAX_OFFLINE_MIN := 60.0 * 24.0

# --- Еда: цена в монетах и что даёт ---
const FOODS := [
	{"id": "kibble", "name": "Сухой корм", "price": 0, "hunger": 25, "fun": 0, "xp": 2,
		"img": "food_bowl", "tint": Color(1, 1, 1), "line": "Ну... сойдёт."},
	{"id": "fish", "name": "Рыбка", "price": 5, "hunger": 45, "fun": 5, "xp": 4,
		"img": "icon_food", "tint": Color(1, 1, 1), "line": "Рыбка! Другое дело."},
	{"id": "royal", "name": "Королевская рыбка", "price": 15, "hunger": 70, "fun": 15, "xp": 8,
		"img": "icon_food", "tint": Color(1.25, 1.05, 0.45), "line": "Вот это я понимаю — уважение."},
]

# --- Улучшения из магазина ---
const UPGRADES := {
	"laser": {"name": "Лазерная указка", "price": 50, "img": "icon_play",
		"desc": "Игра с Беллой даёт больше веселья (+15)"},
	"soap": {"name": "Ароматное мыло", "price": 30, "img": "icon_wash",
		"desc": "Белла не обижается на мытьё: +10 веселья"},
	"blanket": {"name": "Мягкий плед", "price": 60, "img": "icon_sleep",
		"desc": "Во сне энергия восстанавливается в 1,5 раза быстрее"},
}

# --- Гардероб: одежда видна, когда Белла сидит в комнате ---
# "h" — рост Беллы на картинке (от лап до кончиков ушей), чтобы она была одного размера в любой одежде.
const OUTFITS := {
	"bow":       {"name": "Бантик", "price": 25,  "tex": "bella_outfit_bow",       "h": 1359.0,
		"line": "Динь-динь. Я — праздник."},
	"glasses":   {"name": "Неоновые очки",        "price": 40,  "tex": "bella_outfit_glasses",   "h": 1384.0,
		"line": "Не смотри так. Я в образе."},
	"sweater":   {"name": "Розовый свитер",       "price": 60,  "tex": "bella_outfit_sweater",   "h": 1400.0,
		"line": "Тепло и мило. Как я."},
	"flowerhat": {"name": "Шапочка с цветком",    "price": 80,  "tex": "bella_outfit_flowerhat", "h": 1375.0,
		"line": "Ромашка — мой стиль."},
	"hoodie":    {"name": "Пушистая кофта", "price": 100, "tex": "bella_outfit_hoodie",    "h": 1374.0,
		"line": "Самая уютная кофта на свете!"},
	"crown":     {"name": "Корона",               "price": 200, "tex": "bella_outfit_crown",     "h": 1350.0,
		"line": "Наконец-то все видят, кто здесь главная."},
}

# --- Атмосфера комнаты (цвет освещения) ---
const THEMES := {
	"night":  {"name": "Лунная ночь", "price": 0,   "color": Color(1.0, 1.0, 1.0)},
	"sunset": {"name": "Закат",       "price": 40,  "color": Color(1.18, 0.86, 0.72)},
	"neon":   {"name": "Неон",        "price": 80,  "color": Color(0.78, 1.0, 1.22)},
	"dawn":   {"name": "Рассвет",     "price": 120, "color": Color(1.2, 1.12, 1.05)},
}

var needs := {"hunger": 80.0, "clean": 80.0, "fun": 80.0, "energy": 80.0}
var sleeping := false
var coins := 20
var xp := 0
var level := 1
var owned := []            # купленные улучшения и темы
var theme := "night"
var outfit := ""           # надетая одежда ("" — без одежды)
var best_fish := 0
var games_played := 0
var last_daily := ""       # дата последнего ежедневного подарка, "ГГГГ-ММ-ДД"
var daily_streak := 0
var is_new_player := true

var _loaded_elapsed := 0.0


func _ready() -> void:
	load_game()


# ---------------- Звуки ----------------

var _sfx_cache := {}

func sfx(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not _sfx_cache.has(name):
		_sfx_cache[name] = load("res://sounds/%s.wav" % name)
	var st: AudioStream = _sfx_cache[name]
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = vol_db - 8.0
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# ---------------- Монеты и дружба ----------------

func add_coins(n: int) -> void:
	coins = max(0, coins + n)
	if n > 0:
		sfx("coin")
	coins_changed.emit(coins)


func spend(n: int) -> bool:
	if coins < n:
		return false
	add_coins(-n)
	return true


func xp_to_next() -> int:
	return 40 + (level - 1) * 25


func add_xp(n: int) -> void:
	xp += n
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		sfx("levelup")
		level_up.emit(level)
	xp_changed.emit()


func has(item: String) -> bool:
	return item in owned


func buy(item: String, price: int) -> bool:
	if has(item) or not spend(price):
		return false
	owned.append(item)
	save_game()
	return true


func change_need(k: String, amount: float) -> void:
	needs[k] = clampf(needs[k] + amount, 0.0, 100.0)


# ---------------- Ежедневный подарок ----------------

func today() -> String:
	return Time.get_date_string_from_system()


## Возвращает размер подарка, если сегодня он ещё не получен, иначе 0.
func claim_daily() -> int:
	var t := today()
	if last_daily == t:
		return 0
	var yesterday := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 86400)
	daily_streak = daily_streak + 1 if last_daily == yesterday else 1
	last_daily = t
	var gift: int = mini(10 + daily_streak * 5, 50)
	add_coins(gift)
	save_game()
	return gift


# ---------------- Время ----------------

func tick(minutes: float, offline := false) -> void:
	var factor := OFFLINE_FACTOR if offline else 1.0
	for k in needs:
		if k == "energy" and sleeping:
			var restore := SLEEP_RESTORE * (1.5 if has("blanket") else 1.0)
			needs[k] = minf(100.0, needs[k] + restore * minutes)
		else:
			needs[k] = maxf(0.0, needs[k] - DECAY[k] * minutes * factor)


# ---------------- Сохранение ----------------

func save_game() -> void:
	var data := {
		"needs": needs, "sleeping": sleeping, "coins": coins, "xp": xp, "level": level,
		"owned": owned, "theme": theme, "outfit": outfit, "best_fish": best_fish, "games_played": games_played,
		"last_daily": last_daily, "daily_streak": daily_streak,
		"time": Time.get_unix_time_from_system(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	is_new_player = false
	var saved: Dictionary = data.get("needs", {})
	for k in needs:
		if saved.has(k):
			needs[k] = float(saved[k])
	sleeping = bool(data.get("sleeping", false))
	coins = int(data.get("coins", coins))
	xp = int(data.get("xp", 0))
	level = int(data.get("level", 1))
	owned = Array(data.get("owned", []))
	theme = str(data.get("theme", "night"))
	if not THEMES.has(theme):
		theme = "night"
	outfit = str(data.get("outfit", ""))
	if outfit != "" and not OUTFITS.has(outfit):
		outfit = ""
	best_fish = int(data.get("best_fish", 0))
	games_played = int(data.get("games_played", 0))
	last_daily = str(data.get("last_daily", ""))
	daily_streak = int(data.get("daily_streak", 0))
	var now := Time.get_unix_time_from_system()
	_loaded_elapsed = clampf((now - float(data.get("time", now))) / 60.0, 0.0, MAX_OFFLINE_MIN)
	tick(_loaded_elapsed, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
