extends Control
class_name AchievementToast

## Non-blocking slanted trophy banner that slides in cleanly for ~3.5s
## when an achievement unlocks, without pausing or interrupting driving.

@onready var banner: Control = %Banner
@onready var title_label: Label = %TitleLabel
@onready var desc_label: Label = %DescLabel
@onready var chrome: Control = %Chrome

var _queue: Array[Dictionary] = []
var _is_showing: bool = false
var _tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	chrome.draw.connect(_draw_chrome)
	var head_font := ShowroomStyle.make_font(0.75, -0.12, 2)
	var body_font := ShowroomStyle.make_font(0.45, -0.06, 1)
	title_label.add_theme_font_override("font", head_font)
	desc_label.add_theme_font_override("font", body_font)


func show_achievement(title_text: String, desc_text: String) -> void:
	_queue.append({"title": title_text, "desc": desc_text})
	if not _is_showing:
		_play_next()


func _play_next() -> void:
	if _queue.is_empty():
		_is_showing = false
		visible = false
		return

	_is_showing = true
	var item: Dictionary = _queue.pop_front()
	title_label.text = String(item["title"]).to_upper()
	desc_label.text = String(item["desc"])
	visible = true
	chrome.queue_redraw()

	if _tween != null and _tween.is_valid():
		_tween.kill()
	banner.modulate.a = 0.0
	banner.position = Vector2(36.0, 0.0)
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(banner, "modulate:a", 1.0, 0.24)
	_tween.tween_property(banner, "position:x", 0.0, 0.24)
	_tween.set_parallel(false)
	_tween.tween_interval(3.1)
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_IN)
	_tween.tween_property(banner, "modulate:a", 0.0, 0.28)
	_tween.tween_property(banner, "position:x", 28.0, 0.28)
	_tween.set_parallel(false)
	_tween.finished.connect(_play_next)


func _draw_chrome() -> void:
	var w := chrome.size.x
	var h := chrome.size.y
	if w <= 10.0 or h <= 10.0:
		return
	var sl := 12.0
	var poly := PackedVector2Array([
		Vector2(sl, 0.0),
		Vector2(w, 0.0),
		Vector2(w - sl, h),
		Vector2(0.0, h),
	])
	var closed := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])
	chrome.draw_polyline(closed, Color(0.98, 0.80, 0.08, 0.32), 6.0, true)
	chrome.draw_colored_polygon(poly, Color(0.055, 0.043, 0.125, 0.94))
	chrome.draw_polyline(closed, Color("#FACC15"), 1.6, true)
	# Gold left accent rail
	chrome.draw_colored_polygon(PackedVector2Array([
		Vector2(sl, 0.0), Vector2(sl + 5.0, 0.0), Vector2(5.0, h), Vector2(0.0, h)
	]), Color("#FACC15"))
