class_name CoinIcon
extends Control

## Монетка, нарисованная кодом (чтобы не нужна была отдельная картинка).

func _init(px := 40.0) -> void:
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	draw_circle(c, r, UIKit.DARK)
	draw_circle(c, r - 3.0, Color("#ffb000"))
	draw_circle(c - Vector2(0, 1.5), r - 5.0, UIKit.GOLD)
	draw_arc(c, r * 0.58, 0.0, TAU, 32, Color("#ffb000"), maxf(2.0, r * 0.12))
	draw_circle(c + Vector2(-r * 0.35, -r * 0.4), r * 0.16, Color(1, 1, 0.85, 0.9))
