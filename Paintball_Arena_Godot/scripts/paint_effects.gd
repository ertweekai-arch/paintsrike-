class_name PaintEffects
## Статические помощники для визуальных эффектов краски:
## кляксы-декали, брызги частиц, эффекты выбывания.

static var _splat_texture: ImageTexture
static var _mark_texture: ImageTexture
static var _floor_texture: ImageTexture
static var _concrete_texture: ImageTexture
static var _cover_textures: Dictionary = {}


## Текстура пола арены: плитки, шум и застарелые пятна краски.
static func make_floor_texture() -> Texture2D:
	if _floor_texture != null:
		return _floor_texture
	var size := 256
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color(0.30, 0.36, 0.32)
	for y in range(size):
		for x in range(size):
			var noise := randf_range(-0.035, 0.035)
			image.set_pixel(x, y, Color(base.r + noise, base.g + noise, base.b + noise))
	for tile in range(4):
		for i in range(size):
			var line := tile * 64
			var dark := Color(0.22, 0.27, 0.24)
			for w in range(2):
				image.set_pixel((line + w) % size, i, dark)
				image.set_pixel(i, (line + w) % size, dark)
	for stain in range(10):
		var c := Vector2(randf_range(16, size - 16), randf_range(16, size - 16))
		var radius := randf_range(8, 22)
		var stain_color: Color = [
			Color(0.8, 0.2, 0.15, 0.22), Color(0.15, 0.4, 0.8, 0.22),
			Color(0.9, 0.7, 0.1, 0.2), Color(0.2, 0.7, 0.3, 0.2),
		][randi() % 4]
		for y in range(maxi(0, int(c.y - radius)), mini(size - 1, int(c.y + radius))):
			for x in range(maxi(0, int(c.x - radius)), mini(size - 1, int(c.x + radius))):
				if Vector2(x, y).distance_to(c) <= radius * randf_range(0.7, 1.0):
					var old := image.get_pixel(x, y)
					image.set_pixel(x, y, old.lerp(stain_color, 0.5))
	_floor_texture = ImageTexture.create_from_image(image)
	return _floor_texture


## Бетонная стена со швами и шумом.
static func make_concrete_texture() -> Texture2D:
	if _concrete_texture != null:
		return _concrete_texture
	var size := 256
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color(0.42, 0.46, 0.50)
	for y in range(size):
		for x in range(size):
			var noise := randf_range(-0.05, 0.05)
			var streak := 0.03 * sin(x * 0.09 + y * 0.013)
			image.set_pixel(x, y, Color(base.r + noise + streak, base.g + noise, base.b + noise + streak))
	for seam_y in [63, 127, 191]:
		for x in range(size):
			image.set_pixel(x, seam_y, Color(0.3, 0.33, 0.36))
	_concrete_texture = ImageTexture.create_from_image(image)
	return _concrete_texture


## Окрашенное укрытие: базовый цвет, шум и белая полоса.
static func make_cover_texture(base_color: Color) -> Texture2D:
	var key := base_color.to_html()
	if _cover_textures.has(key):
		return _cover_textures[key]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var noise := randf_range(-0.05, 0.05)
			image.set_pixel(x, y, Color(base_color.r + noise, base_color.g + noise, base_color.b + noise))
	for i in range(size):
		for w in range(6):
			var py := clampi(i, 0, size - 1)
			var px := clampi(size - 1 - i + w - 3, 0, size - 1)
			var old := image.get_pixel(px, py)
			image.set_pixel(px, py, old.lerp(Color(1, 1, 1, 1), 0.55))
	var texture := ImageTexture.create_from_image(image)
	_cover_textures[key] = texture
	return texture


## Клякса на весь экран при попадании в игрока.
static func make_screen_splat_texture() -> Texture2D:
	if _splat_texture != null:
		return _splat_texture
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(256, 256)
	for y in range(512):
		for x in range(512):
			var p := Vector2(x, y)
			var d := p.distance_to(center)
			var angle := atan2(p.y - center.y, p.x - center.x)
			var edge := 145.0 + 24.0 * sin(angle * 7.0) + 15.0 * sin(angle * 13.0)
			var alpha := clampf((edge - d) / 18.0, 0.0, 0.88)
			if alpha > 0.02:
				image.set_pixel(x, y, Color(1, 1, 1, alpha))
	for i in range(45):
		var a := randf() * TAU
		var r := randf_range(150, 230)
		var c := center + Vector2(cos(a), sin(a)) * r
		var radius := randf_range(3, 10)
		for y in range(maxi(0, int(c.y - radius)), mini(511, int(c.y + radius)) + 1):
			for x in range(maxi(0, int(c.x - radius)), mini(511, int(c.x + radius)) + 1):
				if Vector2(x, y).distance_to(c) <= radius:
					image.set_pixel(x, y, Color(1, 1, 1, 0.7))
	_splat_texture = ImageTexture.create_from_image(image)
	return _splat_texture


## Текстура отдельного следа краски (пятно с рваными краями).
static func make_paint_mark_texture() -> Texture2D:
	if _mark_texture != null:
		return _mark_texture
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(size / 2.0, size / 2.0)
	for y in range(size):
		for x in range(size):
			var p := Vector2(x, y)
			var d := p.distance_to(center)
			var angle := atan2(p.y - center.y, p.x - center.x)
			var edge := 34.0 + 7.0 * sin(angle * 5.0 + 1.3) + 5.0 * sin(angle * 9.0)
			var alpha := clampf((edge - d) / 6.0, 0.0, 0.92)
			if alpha > 0.01:
				image.set_pixel(x, y, Color(1, 1, 1, alpha))
	for i in range(10):
		var a := randf() * TAU
		var r := randf_range(30, 52)
		var c := center + Vector2(cos(a), sin(a)) * r
		var radius := randf_range(2.5, 6.0)
		for y in range(maxi(0, int(c.y - radius)), mini(size - 1, int(c.y + radius)) + 1):
			for x in range(maxi(0, int(c.x - radius)), mini(size - 1, int(c.x + radius)) + 1):
				if Vector2(x, y).distance_to(c) <= radius:
					image.set_pixel(x, y, Color(1, 1, 1, 0.75))
	_mark_texture = ImageTexture.create_from_image(image)
	return _mark_texture


## След краски на поверхности. В рендере GL Compatibility Decal не
## поддерживается, поэтому там используется текстурированный quad.
static func spawn_paint_mark(parent: Node, point: Vector3, normal: Vector3, color: Color, lifetime: float = 20.0) -> void:
	var renderer := RenderingServer.get_current_rendering_method()
	if renderer == "forward_plus" or renderer == "mobile":
		_spawn_decal(parent, point, normal, color, lifetime)
	else:
		_spawn_quad_mark(parent, point, normal, color, lifetime)


static func _spawn_decal(parent: Node, point: Vector3, normal: Vector3, color: Color, lifetime: float) -> void:
	var decal := Decal.new()
	decal.add_to_group("paint_marks")
	decal.size = Vector3(0.7, 0.7, 0.12)
	decal.texture_albedo = make_paint_mark_texture()
	decal.modulate = color
	decal.cull_mask = 0xFFFFFFFF
	decal.position = point + normal * 0.03
	parent.add_child(decal)
	decal.look_at(decal.position + normal, Vector3.UP)
	_delayed_free(decal, lifetime)


static func _spawn_quad_mark(parent: Node, point: Vector3, normal: Vector3, color: Color, lifetime: float) -> void:
	var mark := MeshInstance3D.new()
	mark.add_to_group("paint_marks")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.62, 0.62)
	mark.mesh = quad
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = make_paint_mark_texture()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = false
	material.render_priority = 1
	mark.mesh.surface_set_material(0, material)
	parent.add_child(mark)
	mark.global_position = point + normal * 0.012
	mark.look_at(mark.global_position + normal, Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT)
	_delayed_free(mark, lifetime)


## Брызги краски в точке попадания.
static func spawn_splash(parent: Node, point: Vector3, normal: Vector3, color: Color, amount_scale: float = 1.0) -> void:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = maxi(6, int(22 * amount_scale))
	particles.lifetime = 0.55
	particles.direction = normal
	particles.spread = 55.0
	particles.initial_velocity_min = 2.0
	particles.initial_velocity_max = 5.0
	particles.gravity = Vector3(0, -12, 0)
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 0.9
	var mesh := SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.09
	particles.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particles.mesh.surface_set_material(0, material)
	parent.add_child(particles)
	particles.global_position = point
	particles.emitting = true
	_delayed_free(particles, 1.2)


## Вспышка выстрела (короткий свет + частицы у дула).
static func spawn_muzzle_flash(parent: Node, point: Vector3, direction: Vector3) -> void:
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.9, 0.6)
	flash.omni_range = 3.0
	flash.light_energy = 1.6
	parent.add_child(flash)
	flash.global_position = point
	var timer := parent.get_tree().create_timer(0.06)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(flash):
			flash.queue_free()
	)


## Эффект выбывания: облако краски цвета игрока.
static func spawn_elimination_burst(parent: Node, position: Vector3, color: Color, amount_scale: float = 1.0) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = maxi(14, int(40 * amount_scale))
	particles.lifetime = 0.9
	particles.spread = 180.0
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 7.0
	particles.gravity = Vector3(0, -10, 0)
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.2
	var mesh := SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	particles.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particles.mesh.surface_set_material(0, material)
	parent.add_child(particles)
	particles.global_position = position
	particles.emitting = true
	_delayed_free(particles, 1.6)


static func _delayed_free(node: Node, seconds: float) -> void:
	var timer := node.get_tree().create_timer(seconds)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free()
	)
