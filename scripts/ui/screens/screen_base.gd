class_name ScreenBase
extends Control
## Common layout for menu screens: header with back button, title and coins.

var body: VBoxContainer
var header: HBoxContainer
var coin_lbl: Label
var backdrop: Node3D

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func build_frame(title_text: String, back: Callable = Callable(), with_backdrop := true) -> void:
	if with_backdrop:
		backdrop = MenuBackdrop.new()
		Game.main.add_child(backdrop)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.12, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sl := int(maxf(28.0, Game.safe_left))
	margin.add_theme_constant_override("margin_left", sl)
	margin.add_theme_constant_override("margin_right", sl)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	var v := UIKit.vbox(14)
	margin.add_child(v)
	header = UIKit.hbox(18)
	v.add_child(header)
	if back.is_valid():
		header.add_child(UIKit.button("◀ 返回", back, 24, 150))
	header.add_child(UIKit.title(title_text, 44))
	header.add_child(UIKit.expand(UIKit.spacer()))
	coin_lbl = UIKit.label("", 28, UIKit.GOLD, true)
	header.add_child(coin_lbl)
	refresh_coins()
	body = UIKit.vbox(14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)

func refresh_coins() -> void:
	if coin_lbl:
		coin_lbl.text = "● %d 金幣" % Save.coins()

func _exit_tree() -> void:
	if backdrop and is_instance_valid(backdrop):
		backdrop.queue_free()
