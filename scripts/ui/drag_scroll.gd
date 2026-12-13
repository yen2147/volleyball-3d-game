class_name DragScroll
extends ScrollContainer
## ScrollContainer that also scrolls when a finger drags anywhere over it,
## even when the drag starts on a button or panel (those swallow the events
## before the stock container sees them). Vertical drags only, so sliders
## and horizontal gestures keep working.

const START_PX := 12.0

var _idx := -1
var _start := Vector2.ZERO
var _start_scroll := 0
var _dragging := false

func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed:
			if _idx == -1 and get_global_rect().has_point(t.position):
				_idx = t.index
				_start = t.position
				_start_scroll = scroll_vertical
				_dragging = false
		elif t.index == _idx:
			_idx = -1
			if _dragging:
				_dragging = false
				# swallow the release so the button under the finger does not fire
				get_viewport().set_input_as_handled()
	elif ev is InputEventScreenDrag:
		var d := ev as InputEventScreenDrag
		if d.index != _idx:
			return
		var off := d.position - _start
		if not _dragging and absf(off.y) > START_PX and absf(off.y) > absf(off.x):
			_dragging = true
			_release_buttons(self)
		if _dragging:
			scroll_vertical = int(_start_scroll - off.y)
			get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and _dragging and ev.device == InputEvent.DEVICE_ID_EMULATION:
		# emulated mouse click from the same finger
		get_viewport().set_input_as_handled()

## Cancel the press of any button that the drag started on.
func _release_buttons(n: Node) -> void:
	for c in n.get_children():
		if c is BaseButton and (c as BaseButton).button_pressed and not (c as BaseButton).toggle_mode:
			(c as BaseButton).set_pressed_no_signal(false)
		_release_buttons(c)
