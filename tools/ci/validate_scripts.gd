extends SceneTree
## Carga todos los .gd, .tscn y .tres del proyecto. Un error de sintaxis o de tipos,
## o una dependencia rota, hace que Godot informe del error y la validación falle.

var _checked := 0
var _errors: Array[String] = []

func _init() -> void:
	_scan("res://")
	if _errors.is_empty():
		print("HGE_VALIDATE_OK files=", _checked)
		quit(0)
		return
	for path in _errors:
		print("HGE_VALIDATE_FAILED ", path)
	quit(1)

func _scan(directory: String) -> void:
	for child in DirAccess.get_directories_at(directory):
		if not child.begins_with(".") and not child in ["builds", "exports"]:
			_scan(directory.path_join(child))
	for file in DirAccess.get_files_at(directory):
		if not file.get_extension() in ["gd", "tscn", "tres"]:
			continue
		var path := directory.path_join(file)
		_checked += 1
		var resource := ResourceLoader.load(path)
		if resource == null or (resource is GDScript and not (resource as GDScript).can_instantiate() and not (resource as GDScript).is_abstract()):
			_errors.append(path)
