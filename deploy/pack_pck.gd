extends SceneTree

# Native Godot 4.7 PCK patch packager invoked by deploy/publish_update.ps1:
#   Godot --headless --path d:\project\XianxiaHD2D --script deploy/pack_pck.gd -- --list=<json_path> --out=<out.pck>
func _init() -> void:
	var list_path := ""
	var out_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--list="):
			list_path = a.substr("--list=".length())
		elif a.begins_with("--out="):
			out_path = a.substr("--out=".length())
	if list_path == "" or out_path == "":
		printerr("[PACK] Missing --list or --out")
		quit(1)
		return

	var f := FileAccess.open(list_path, FileAccess.READ)
	if f == null:
		printerr("[PACK] Cannot open list: %s" % list_path)
		quit(1)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_ARRAY:
		printerr("[PACK] Invalid JSON array in %s" % list_path)
		quit(1)
		return

	var packer := PCKPacker.new()
	var err := packer.pck_start(out_path)
	if err != OK:
		printerr("[PACK] pck_start failed (%d) for %s" % [err, out_path])
		quit(1)
		return

	var count := 0
	for item in parsed:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var res_p := str(item.get("res", ""))
		var abs_p := str(item.get("abs", ""))
		if res_p == "" or abs_p == "" or not FileAccess.file_exists(abs_p):
			printerr("[PACK] Skipping missing file: %s -> %s" % [res_p, abs_p])
			continue
		var aerr := packer.add_file(res_p, abs_p)
		if aerr != OK:
			printerr("[PACK] add_file failed (%d) for %s" % [aerr, res_p])
			quit(1)
			return
		count += 1

	var ferr := packer.flush(false)
	if ferr != OK:
		printerr("[PACK] flush failed (%d)" % ferr)
		quit(1)
		return

	print("[PACK] OK count=%d out=%s" % [count, out_path])
	quit(0)
