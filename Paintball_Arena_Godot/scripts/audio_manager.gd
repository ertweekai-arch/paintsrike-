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

const POOL_SIZE := 12

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next_player: int = 0


func _ready() -> void:
	for key: String in SOUND_PATHS:
		if ResourceLoader.exists(SOUND_PATHS[key]):
			var stream: AudioStream = load(SOUND_PATHS[key])
			if stream != null:
				_streams[key] = stream
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)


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
