extends Node
## Автозагрузка "Audio": пул плееров и воспроизведение звуков эффектов.

const SOUND_PATHS := {
	"shoot": "res://assets/sounds/shoot.wav",
	"hit_splat": "res://assets/sounds/hit_splat.wav",
	"hit_player": "res://assets/sounds/hit_player.wav",
	"reload": "res://assets/sounds/reload.wav",
	"empty": "res://assets/sounds/empty.wav",
	"footstep": "res://assets/sounds/footstep.wav",
	"eliminate": "res://assets/sounds/eliminate.wav",
	"ui_click": "res://assets/sounds/ui_click.wav",
	"round_start": "res://assets/sounds/round_start.wav",
}

const POOL_SIZE := 24
const SFX_BUS := "SFX"

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next_player: int = 0


func _ready() -> void:
	_ensure_sfx_bus()
	for key: String in SOUND_PATHS:
		if ResourceLoader.exists(SOUND_PATHS[key]):
			var stream: AudioStream = load(SOUND_PATHS[key])
			if stream != null:
				_streams[key] = stream
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.bus = SFX_BUS
		add_child(player)
		_pool.append(player)
	Settings.settings_changed.connect(apply_volumes)
	apply_volumes()


## Создаёт шину SFX (эффекты), отправляемую в Master.
func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index(SFX_BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, SFX_BUS)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")


## Применяет громкость из настроек к шинам Master и SFX.
func apply_volumes() -> void:
	_set_bus_volume("Master", Settings.master_volume)
	_set_bus_volume(SFX_BUS, Settings.sfx_volume)


func _set_bus_volume(bus_name: String, volume: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index == -1:
		return
	var linear := clampf(volume, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_index, linear <= 0.001)
	if linear > 0.001:
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(linear))


func play(sound_name: String, volume_db: float = 0.0, pitch_jitter: float = 0.0) -> void:
	if not _streams.has(sound_name):
		return
	var player := _pool[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	player.stop()
	player.stream = _streams[sound_name]
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


## Позиционный звук для ботов: учитывается расстояние до камеры.
func play_at(sound_name: String, world_position: Vector3, max_distance: float = 30.0, volume_db: float = 0.0) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		play(sound_name, volume_db)
		return
	var distance := camera.global_position.distance_to(world_position)
	if distance > max_distance:
		return
	var attenuation := 1.0 - distance / max_distance
	play(sound_name, volume_db + linear_to_db(maxf(attenuation, 0.05)))
