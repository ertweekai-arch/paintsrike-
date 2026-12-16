class_name GameUI
extends CanvasLayer
## Весь интерфейс игры: главное меню, настройки, HUD и экран результатов.

signal start_requested(match_config: Dictionary)
signal rematch_requested
signal menu_requested
signal quit_requested

var match_config := {
	"mode": GameConfig.GameMode.TEAM_DEATHMATCH,
	"team": GameConfig.TEAM_BLUE,
	"bots": 4,
	"difficulty": GameConfig.Difficulty.NORMAL,
}

var menu_root: Control
var hud_root: Control
var settings_panel: PanelContainer
var end_root: PanelContainer

var mode_option: OptionButton
var difficulty_option: OptionButton
var bot_count_label: Label
var bot_count_slider: HSlider
var team_buttons: Array[Button] = []
var team_row: HBoxContainer
var team_header: Label

var quality_option: OptionButton
var fps_option: OptionButton
var shadows_check: CheckButton
var fullscreen_check: CheckButton
var sensitivity_slider: HSlider
var sensitivity_label: Label
var master_slider: HSlider
var sfx_slider: HSlider

var crosshair: Control
var ammo_label: Label
var reload_bar: ProgressBar
var timer_label: Label
var score_label: Label
var hit_message_label: Label
var countdown_label: Label
var _hit_message_token := 0
var splat_rect: TextureRect
var kill_feed: VBoxContainer
var mode_label: Label

var result_title: Label
var result_stats: Label


func _ready() -> void:
	_build_hud()
	_build_menu()
	_build_settings()
	_build_end_screen()
	show_menu()


# ---------------------------------------------------------------- стили

static func _panel_style(border_color: Color = Color(0.2, 0.72, 0.95, 0.9)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.085, 0.97)
	style.border_color = border_color
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	return style


static func _button(text: String, font_size: int = 17, min_height: float = 44.0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = min_height
	button.add_theme_font_size_override("font_size", font_size)
	return button


static func _label(text: String, font_size: int = 15, color: Color = Color(0.8, 0.87, 0.94)) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## Панель, отцентрированная в полноэкранном контейнере.
## mouse_filter = IGNORE: сама обёртка не должна перехватывать клики
## (иначе скрытые панели настроек/результатов блокируют всё меню).
static func _centered(panel: Control) -> CenterContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	return center


# ---------------------------------------------------------------- меню

func _build_menu() -> void:
	menu_root = Control.new()
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu_root)

	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.02, 0.04, 0.06, 0.72)
	menu_root.add_child(background)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 0)
	panel.add_theme_stylebox_override("panel", _panel_style())
	menu_root.add_child(_centered(panel))

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)

	var title := _label("PAINTBALL ARENA", 40, Color(0.9, 0.96, 1))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	var subtitle := _label("АРКАДНЫЙ ПЕЙНТБОЛ • ВЕРСИЯ 1.0", 13, Color(0.48, 0.75, 0.9))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(subtitle)

	layout.add_child(HSeparator.new())

	layout.add_child(_label("РЕЖИМ ИГРЫ", 14, Color(0.55, 0.8, 0.95)))
	mode_option = OptionButton.new()
	for mode_id: int in GameConfig.MODE_NAMES:
		mode_option.add_item(GameConfig.MODE_NAMES[mode_id], mode_id)
	mode_option.select(match_config["mode"])
	mode_option.item_selected.connect(_on_mode_selected)
	layout.add_child(mode_option)

	team_header = _label("КОМАНДА", 14, Color(0.55, 0.8, 0.95))
	layout.add_child(team_header)
	team_row = HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 10)
	layout.add_child(team_row)
	for team_id: int in GameConfig.TEAM_NAMES:
		var team_button := _button(GameConfig.TEAM_NAMES[team_id], 15, 38)
		team_button.toggle_mode = true
		team_button.button_pressed = team_id == match_config["team"]
		team_button.pressed.connect(_on_team_selected.bind(team_id))
		team_buttons.append(team_button)
		team_row.add_child(team_button)

	layout.add_child(_label("СЛОЖНОСТЬ БОТОВ", 14, Color(0.55, 0.8, 0.95)))
	difficulty_option = OptionButton.new()
	for difficulty_id: int in GameConfig.DIFFICULTY_NAMES:
		difficulty_option.add_item(GameConfig.DIFFICULTY_NAMES[difficulty_id], difficulty_id)
	difficulty_option.select(match_config["difficulty"])
	difficulty_option.item_selected.connect(_on_difficulty_selected)
	layout.add_child(difficulty_option)

	bot_count_label = _label("КОЛИЧЕСТВО БОТОВ: 4", 14, Color(0.55, 0.8, 0.95))
	layout.add_child(bot_count_label)
	bot_count_slider = HSlider.new()
	bot_count_slider.min_value = 1
	bot_count_slider.max_value = 8
	bot_count_slider.step = 1
	bot_count_slider.value = match_config["bots"]
	bot_count_slider.custom_minimum_size.y = 24
	bot_count_slider.value_changed.connect(_on_bot_count_changed)
	layout.add_child(bot_count_slider)

	layout.add_child(HSeparator.new())

	var play_button := _button("ИГРАТЬ", 20, 52)
	play_button.pressed.connect(_on_play_pressed)
	layout.add_child(play_button)

	var settings_button := _button("НАСТРОЙКИ", 16, 40)
	settings_button.pressed.connect(_show_settings)
	layout.add_child(settings_button)

	var quit_button := _button("ВЫХОД", 16, 40)
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	layout.add_child(quit_button)

	var controls := _label("WASD — движение   •   Shift — бег   •   Пробел — прыжок\nЛКМ — выстрел   •   R — перезарядка   •   Esc — курсор", 13, Color(0.6, 0.7, 0.8))
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(controls)


func _on_mode_selected(index: int) -> void:
	match_config["mode"] = mode_option.get_item_id(index)
	var team_mode: bool = match_config["mode"] == GameConfig.GameMode.TEAM_DEATHMATCH
	if team_row != null:
		team_row.visible = team_mode
	if team_header != null:
		team_header.visible = team_mode
	Audio.play("ui_click", -8.0)


func _on_team_selected(team_id: int) -> void:
	match_config["team"] = team_id
	for i in range(team_buttons.size()):
		team_buttons[i].set_pressed_no_signal(team_buttons[i].text == GameConfig.TEAM_NAMES[team_id])
	Audio.play("ui_click", -8.0)


func _on_difficulty_selected(index: int) -> void:
	match_config["difficulty"] = difficulty_option.get_item_id(index)
	Audio.play("ui_click", -8.0)


func _on_bot_count_changed(value: float) -> void:
	match_config["bots"] = int(value)
	bot_count_label.text = "КОЛИЧЕСТВО БОТОВ: %d" % int(value)


func _on_play_pressed() -> void:
	Audio.play("ui_click", -8.0)
	start_requested.emit(match_config.duplicate(true))


func show_menu() -> void:
	menu_root.visible = true
	hud_root.visible = false
	end_root.visible = false
	settings_panel.visible = false


func hide_menu() -> void:
	menu_root.visible = false


# ---------------------------------------------------------------- настройки

func _build_settings() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.custom_minimum_size = Vector2(470, 0)
	settings_panel.add_theme_stylebox_override("panel", _panel_style())
	settings_panel.visible = false
	add_child(_centered(settings_panel))

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	settings_panel.add_child(layout)

	var title := _label("НАСТРОЙКИ", 28, Color(0.9, 0.96, 1))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	layout.add_child(_label("КАЧЕСТВО ГРАФИКИ", 13, Color(0.55, 0.8, 0.95)))
	quality_option = OptionButton.new()
	for quality_name: String in Settings.QUALITY_NAMES:
		quality_option.add_item(quality_name)
	quality_option.select(Settings.quality_level)
	quality_option.item_selected.connect(_on_quality_selected)
	layout.add_child(quality_option)

	layout.add_child(_label("ОГРАНИЧЕНИЕ FPS", 13, Color(0.55, 0.8, 0.95)))
	fps_option = OptionButton.new()
	for fps_value: int in [60, 120, 144, 240, 0]:
		fps_option.add_item("Без ограничения" if fps_value == 0 else str(fps_value))
	fps_option.item_selected.connect(_on_fps_selected)
	_sync_fps_option()
	layout.add_child(fps_option)

	shadows_check = CheckButton.new()
	shadows_check.text = "Тени"
	shadows_check.button_pressed = Settings.shadows
	shadows_check.toggled.connect(_on_shadows_toggled)
	layout.add_child(shadows_check)

	fullscreen_check = CheckButton.new()
	fullscreen_check.text = "Полноэкранный режим"
	fullscreen_check.button_pressed = Settings.fullscreen
	fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	layout.add_child(fullscreen_check)

	sensitivity_label = _label("ЧУВСТВИТЕЛЬНОСТЬ МЫШИ: %.2f" % Settings.mouse_sensitivity, 13, Color(0.55, 0.8, 0.95))
	layout.add_child(sensitivity_label)
	sensitivity_slider = HSlider.new()
	sensitivity_slider.min_value = 0.2
	sensitivity_slider.max_value = 3.0
	sensitivity_slider.step = 0.05
	sensitivity_slider.value = Settings.mouse_sensitivity
	sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	layout.add_child(sensitivity_slider)

	layout.add_child(_label("ОБЩАЯ ГРОМКОСТЬ", 13, Color(0.55, 0.8, 0.95)))
	master_slider = HSlider.new()
	master_slider.min_value = 0.0
	master_slider.max_value = 1.0
	master_slider.step = 0.05
	master_slider.value = Settings.master_volume
	master_slider.value_changed.connect(_on_master_volume_changed)
	layout.add_child(master_slider)

	layout.add_child(_label("ГРОМКОСТЬ ЭФФЕКТОВ", 13, Color(0.55, 0.8, 0.95)))
	sfx_slider = HSlider.new()
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 1.0
	sfx_slider.step = 0.05
	sfx_slider.value = Settings.sfx_volume
	sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	layout.add_child(sfx_slider)

	var back_button := _button("НАЗАД", 16, 42)
	back_button.pressed.connect(_hide_settings)
	layout.add_child(back_button)


func _sync_fps_option() -> void:
	var fps_values: Array[int] = [60, 120, 144, 240, 0]
	var index := fps_values.find(Settings.fps_cap)
	fps_option.select(index if index >= 0 else 1)


func _on_quality_selected(index: int) -> void:
	Settings.quality_level = index
	Settings.save_settings()
	Audio.play("ui_click", -8.0)


func _on_fps_selected(index: int) -> void:
	var fps_values: Array[int] = [60, 120, 144, 240, 0]
	Settings.fps_cap = fps_values[index]
	Settings.save_settings()
	Settings.apply()
	Audio.play("ui_click", -8.0)


func _on_shadows_toggled(pressed: bool) -> void:
	Settings.shadows = pressed
	Settings.save_settings()
	settings_changed_apply()


func _on_fullscreen_toggled(pressed: bool) -> void:
	Settings.fullscreen = pressed
	Settings.save_settings()
	Settings.apply()


func settings_changed_apply() -> void:
	Settings.save_settings()
	Settings.settings_changed.emit()


func _on_sensitivity_changed(value: float) -> void:
	Settings.mouse_sensitivity = value
	sensitivity_label.text = "ЧУВСТВИТЕЛЬНОСТЬ МЫШИ: %.2f" % value
	Settings.save_settings()


func _on_master_volume_changed(value: float) -> void:
	Settings.master_volume = value
	Settings.save_settings()


func _on_sfx_volume_changed(value: float) -> void:
	Settings.sfx_volume = value
	Settings.save_settings()


func _show_settings() -> void:
	Audio.play("ui_click", -8.0)
	menu_root.visible = false
	settings_panel.visible = true


func _hide_settings() -> void:
	Audio.play("ui_click", -8.0)
	settings_panel.visible = false
	menu_root.visible = true


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.visible = false
	add_child(hud_root)

	splat_rect = TextureRect.new()
	splat_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	splat_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	splat_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	splat_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splat_rect.modulate = Color(1, 0.1, 0.1, 0.0)
	splat_rect.texture = PaintEffects.make_screen_splat_texture()
	hud_root.add_child(splat_rect)

	crosshair = CrosshairControl.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(crosshair)

	var top_left := VBoxContainer.new()
	top_left.position = Vector2(24, 18)
	top_left.add_theme_constant_override("separation", 4)
	hud_root.add_child(top_left)

	mode_label = _label("", 19, Color(0.9, 0.96, 1))
	top_left.add_child(mode_label)
	score_label = _label("", 16)
	top_left.add_child(score_label)
	timer_label = _label("", 16)
	top_left.add_child(timer_label)

	var bottom_left := VBoxContainer.new()
	bottom_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left.offset_left = 24
	bottom_left.offset_top = -110
	bottom_left.offset_right = 300
	bottom_left.offset_bottom = -14
	bottom_left.add_theme_constant_override("separation", 4)
	hud_root.add_child(bottom_left)

	ammo_label = _label("", 22, Color(0.95, 0.98, 1))
	bottom_left.add_child(ammo_label)

	reload_bar = ProgressBar.new()
	reload_bar.custom_minimum_size = Vector2(190, 12)
	reload_bar.min_value = 0.0
	reload_bar.max_value = 1.0
	reload_bar.value = 1.0
	reload_bar.visible = false
	bottom_left.add_child(reload_bar)

	hit_message_label = _label("", 22, Color(1, 0.85, 0.3))
	hit_message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hit_message_label.offset_top = 96
	hit_message_label.offset_bottom = 136
	hit_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_root.add_child(hit_message_label)

	kill_feed = VBoxContainer.new()
	kill_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kill_feed.offset_left = -330
	kill_feed.offset_right = -24
	kill_feed.offset_top = 18
	kill_feed.add_theme_constant_override("separation", 3)
	hud_root.add_child(kill_feed)

	countdown_label = _label("", 46, Color(0.95, 0.98, 1))
	countdown_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	countdown_label.offset_top = 110
	countdown_label.offset_bottom = 180
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(countdown_label)

	var help := _label("ЛКМ — выстрел   •   R — перезарядка   •   Esc — курсор", 13, Color(1, 1, 1, 0.75))
	help.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	help.offset_top = -34
	help.offset_bottom = -12
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_root.add_child(help)


func show_hud() -> void:
	hud_root.visible = true


func hide_hud() -> void:
	hud_root.visible = false


func set_hud_mode_text(text: String) -> void:
	mode_label.text = text


func update_score(text: String) -> void:
	score_label.text = text


func update_timer(text: String) -> void:
	timer_label.text = text


func update_ammo(current: int, reserve: int) -> void:
	if reserve < 0:
		ammo_label.text = "Шары: %d / ∞" % current
	else:
		ammo_label.text = "Шары: %d / %d" % [current, reserve]


func set_reload_visible(visible_now: bool) -> void:
	reload_bar.visible = visible_now


func set_reload_value(value: float) -> void:
	reload_bar.value = value


## Крупный текст отсчёта перед началом матча ("", чтобы скрыть).
func show_countdown(text: String) -> void:
	countdown_label.text = text


func show_hit_message(text: String, color: Color = Color(1, 0.85, 0.3)) -> void:
	_hit_message_token += 1
	var token: int = _hit_message_token
	hit_message_label.text = text
	hit_message_label.add_theme_color_override("font_color", color)
	var timer := get_tree().create_timer(2.2)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(hit_message_label) and _hit_message_token == token:
			hit_message_label.text = ""
	)


func flash_splat(paint_color: Color, strength: float) -> void:
	splat_rect.modulate = Color(paint_color.r, paint_color.g, paint_color.b, strength)


func fade_splat(delta: float) -> void:
	var tint := splat_rect.modulate
	if tint.a > 0.0:
		tint.a = maxf(0.0, tint.a - delta * 0.5)
		splat_rect.modulate = tint


func add_kill_feed_entry(text: String, color: Color) -> void:
	var entry := _label(text, 14, color)
	kill_feed.add_child(entry)
	while kill_feed.get_child_count() > 6:
		var oldest: Control = kill_feed.get_child(0)
		kill_feed.remove_child(oldest)
		oldest.queue_free()
	var timer := get_tree().create_timer(4.0)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(entry):
			entry.queue_free()
	)


# ---------------------------------------------------------------- результаты

func _build_end_screen() -> void:
	end_root = PanelContainer.new()
	end_root.custom_minimum_size = Vector2(540, 0)
	end_root.add_theme_stylebox_override("panel", _panel_style(Color(0.95, 0.75, 0.2, 0.9)))
	end_root.visible = false
	add_child(_centered(end_root))

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	end_root.add_child(layout)

	result_title = _label("", 34, Color(0.95, 0.98, 1))
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(result_title)

	result_stats = _label("", 16, Color(0.8, 0.88, 0.95))
	result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(result_stats)

	var rematch_button := _button("НОВЫЙ МАТЧ", 18, 48)
	rematch_button.pressed.connect(_on_rematch_pressed)
	layout.add_child(rematch_button)

	var menu_button := _button("В ГЛАВНОЕ МЕНЮ", 16, 42)
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	layout.add_child(menu_button)


func show_results(title: String, stats_text: String, title_color: Color = Color(0.95, 0.98, 1)) -> void:
	result_title.text = title
	result_title.add_theme_color_override("font_color", title_color)
	result_stats.text = stats_text
	end_root.visible = true


func hide_results() -> void:
	end_root.visible = false


func _on_rematch_pressed() -> void:
	Audio.play("ui_click", -8.0)
	rematch_requested.emit()


## Прицел, отрисованный линиями (четыре штриха и точка).
class CrosshairControl:
	extends Control

	func _draw() -> void:
		var color := Color(1, 1, 1, 0.85)
		var gap := 6.0
		var length := 9.0
		draw_line(Vector2(-gap - length, 0), Vector2(-gap, 0), color, 2.0)
		draw_line(Vector2(gap, 0), Vector2(gap + length, 0), color, 2.0)
		draw_line(Vector2(0, -gap - length), Vector2(0, -gap), color, 2.0)
		draw_line(Vector2(0, gap), Vector2(0, gap + length), color, 2.0)
		draw_circle(Vector2.ZERO, 1.6, color)
