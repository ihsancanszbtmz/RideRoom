class_name ChatBox
extends PanelContainer
## Live chat of the co-op room, with the game's own notes (gifts, gold, early
## waves, fallen walls) in the same log. Compact in battle: the last lines
## stay readable over the map and a tap on "Yaz" opens the input.

var log_box: RichTextLabel
var input: LineEdit
var send_btn: Button
var toggle_btn: Button
var _row: HBoxContainer
var compact := false
var _open := true


func setup(p_compact: bool, w: float, h: float) -> ChatBox:
	compact = p_compact
	name = "Chat"
	custom_minimum_size = Vector2(w, 0)
	add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.05, 0.04, 0.55 if compact else 0.9), UiTheme.BRONZE, 2, 8, 8))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UiTheme.label("SOHBET", 18, UiTheme.GOLD, UiTheme.bold_font())
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	if compact:
		toggle_btn = Button.new()
		toggle_btn.name = "ChatToggle"
		toggle_btn.text = "Yaz"
		toggle_btn.custom_minimum_size = Vector2(70, 36)
		toggle_btn.add_theme_font_size_override("font_size", 18)
		toggle_btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS   # lets the page open the keyboard with this touch
		toggle_btn.pressed.connect(func(): _set_open(not _open, true))
		head.add_child(toggle_btn)
	log_box = RichTextLabel.new()
	log_box.name = "ChatLog"
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.fit_content = false
	log_box.custom_minimum_size = Vector2(w - 20, h)
	log_box.add_theme_font_override("normal_font", UiTheme.body_font())
	log_box.add_theme_font_override("bold_font", UiTheme.bold_font())
	log_box.add_theme_font_size_override("normal_font_size", 18 if compact else 20)
	log_box.add_theme_font_size_override("bold_font_size", 18 if compact else 20)
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE if compact else Control.MOUSE_FILTER_STOP
	# the box may be see-through over the map, the words never are
	log_box.add_theme_constant_override("outline_size", 6)
	log_box.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	log_box.add_theme_color_override("default_color", Color("#fff6e2"))
	v.add_child(log_box)
	var row := HBoxContainer.new()
	_row = row
	row.name = "ChatRow"
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	input = LineEdit.new()
	input.name = "ChatInput"
	input.set_meta("web_send", true)   # a phone's web text box sends at once
	input.max_length = 140
	input.placeholder_text = "Mesaj yaz..."
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size = Vector2(0, 46)
	input.add_theme_font_size_override("font_size", 20)
	input.text_submitted.connect(func(_t): _send())
	row.add_child(input)
	send_btn = Button.new()
	send_btn.name = "ChatSend"
	send_btn.text = "Gönder"
	send_btn.custom_minimum_size = Vector2(96, 46)
	send_btn.add_theme_font_size_override("font_size", 18)
	send_btn.pressed.connect(_send)
	row.add_child(send_btn)
	for line in Online.chat_log:
		_add(line)
	Online.chat_line.connect(_add)
	if compact:
		_set_open(false, false)
	return self


func _exit_tree() -> void:
	if Online.chat_line.is_connected(_add):
		Online.chat_line.disconnect(_add)


func _set_open(on: bool, focus: bool) -> void:
	_open = on
	_row.visible = on
	if toggle_btn != null:
		toggle_btn.text = "Kapat" if on else "Yaz"
	if not input.is_inside_tree():
		return
	if on and focus:
		input.grab_focus()
	elif not on:
		input.release_focus()


func _send() -> void:
	var t := input.text.strip_edges()
	if t == "":
		return
	Online.say(t)
	input.text = ""
	Sfx.play("click")
	if compact:
		_set_open(false, false)


func _add(line: Dictionary) -> void:
	var col: Color = line.get("color", UiTheme.TEXT)
	col = Color(col, 1.0).lightened(0.15 if col.get_luminance() < 0.55 else 0.0)   # no faded lines
	var text := _esc(String(line.get("text", "")))
	if bool(line.get("sys", false)):
		log_box.append_text("[color=#%s]• %s[/color]\n" % [col.to_html(false), text])
	else:
		log_box.append_text("[b][color=#%s]%s:[/color][/b] %s\n" % [col.to_html(false), _esc(String(line.get("name", ""))), text])


func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
