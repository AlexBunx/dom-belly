class_name UIKit
extends RefCounted

## Общий стиль интерфейса: панели, надписи, кнопки, всплывающие окна.

const PINK := Color("#ff5fc8")
const DARK := Color("#2a0f4a")
const PANEL := Color(0.12, 0.05, 0.25, 0.9)
const GOLD := Color("#ffd23f")
const MINT := Color("#7dffb0")


static func box(bg: Color, border: Color = PINK, radius: int = 20, border_w: int = 3, margin: float = 12.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func style_label(l: Label, size: int, color: Color = Color.WHITE, outline := 8) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", DARK)
	l.add_theme_constant_override("outline_size", outline)


static func label(text: String, size := 22, color: Color = Color.WHITE, center := false) -> Label:
	var l := Label.new()
	l.text = text
	style_label(l, size, color)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func button(text: String, size := 24, bg: Color = PINK) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	b.add_theme_color_override("font_outline_color", DARK)
	b.add_theme_constant_override("outline_size", 6)
	var n := box(bg, DARK, 16, 3, 10)
	n.content_margin_left = 22
	n.content_margin_right = 22
	var h := n.duplicate()
	h.bg_color = bg.lightened(0.2)
	var p := n.duplicate()
	p.bg_color = bg.darkened(0.2)
	var d := n.duplicate()
	d.bg_color = Color(0.35, 0.3, 0.45)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("disabled", d)
	return b


## Затемнение на весь экран + панель по центру. Возвращает [затемнение, содержимое панели].
static func modal(parent: Node, title: String, width := 900) -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.0, 0.12, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", box(PANEL, PINK, 28, 4, 26))
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	panel.add_child(col)
	col.add_child(label(title, 40, Color.WHITE, true))
	# появление
	panel.pivot_offset = Vector2(width / 2.0, 200)
	panel.scale = Vector2(0.85, 0.85)
	dim.modulate.a = 0.0
	var t := dim.create_tween().set_parallel()
	t.tween_property(dim, "modulate:a", 1.0, 0.18)
	t.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return [dim, col]


static func close_modal(dim: Control) -> void:
	var t := dim.create_tween()
	t.tween_property(dim, "modulate:a", 0.0, 0.15)
	t.tween_callback(dim.queue_free)
