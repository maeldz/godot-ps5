# SPDX-License-Identifier: MIT
@tool
extends EditorPlugin
## LightmapGI has no bake call in the script API, so this presses the editor's bake button: open the scene,
## select its LightmapGI, press "Bake Lightmaps", answer the save dialog, wait for the data, save, quit.
## Only runs when the editor is started with AUTOBAKE=<scene path> (see tools/bake.sh).

const BUTTONS := ["Bake Lightmaps", "Gerar Lightmaps", "Hornear Lightmaps", "Précalculer les lightmaps"]


func _enter_tree() -> void:
	if OS.get_environment("AUTOBAKE") != "":
		_run.call_deferred(OS.get_environment("AUTOBAKE"))


func _run(scene: String) -> void:
	await get_tree().create_timer(3.0).timeout
	EditorInterface.open_scene_from_path(scene)
	await get_tree().create_timer(2.0).timeout
	var lm: LightmapGI = EditorInterface.get_edited_scene_root().get_node("LightmapGI")
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(lm)
	EditorInterface.edit_node(lm)
	await get_tree().create_timer(1.0).timeout
	EditorInterface.set_main_screen_editor("3D")
	await get_tree().create_timer(1.0).timeout
	var pressed := false
	for b in EditorInterface.get_base_control().find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and String(b.text).strip_edges() in BUTTONS:
			b.pressed.emit()
			pressed = true
			break
	if not pressed:
		printerr("AUTOBAKE: bake button not found")
		get_tree().quit(1)
		return
	await get_tree().create_timer(1.0).timeout
	for fd in EditorInterface.get_base_control().find_children("*", "EditorFileDialog", true, false):
		if fd.visible:
			fd.hide()
			fd.file_selected.emit(scene.get_basename() + ".lmbake")
	var t := 0.0
	while lm.light_data == null and t < 900.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
	await get_tree().create_timer(2.0).timeout
	EditorInterface.save_scene()
	print("AUTOBAKE done in %ds: %s" % [t, lm.light_data])
	get_tree().quit(0 if lm.light_data else 1)
