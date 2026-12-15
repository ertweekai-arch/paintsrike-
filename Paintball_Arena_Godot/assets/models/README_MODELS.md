# Место для импорта 3D-моделей

## Карта COMBO-UPGRADE-01 (CSCONCEPT)

Страница модели на Sketchfab не содержит прямого файла GLB/GLTF, поэтому
временная арена собрана из геометрии Godot. Чтобы подключить оригинальную
модель карты:

1. Поместите файл `combo_upgrade_01.glb` в эту папку.
2. В Godot откройте сцену `scenes/Main.tscn` или скрипт `scripts/main.gd`.
3. В `main.gd` есть подготовленное место: метод `_build_world()`.
   Замените процедурные укрытия инстансом модели:

   ```gdscript
   var map_model: Node3D = (load("res://assets/models/combo_upgrade_01.glb") as PackedScene).instantiate()
   add_child(map_model)
   ```

4. Настройте коллизии: выделите импортированную сцену →
   Import → Physics → Shape Type: `Trimesh` / создайте StaticBody3D-обёртку.

## Модель персонажа

Код (`scripts/bot_controller.gd`, метод `_try_load_character_model`)
автоматически подхватит анимированную модель, если положить файл:

```
assets/source_models/player/source/Paintball Player v3.fbx
```

Если файл отсутствует, используется стилизованная капсула — игра полностью
работает и без неё.
