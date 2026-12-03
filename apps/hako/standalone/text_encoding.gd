class_name TextEncoding
extends RefCounted

# Text files read and written as UTF-8, saying what reading cost: a
# byte-order mark (BOM) is noted and written back, and a file that isn't
# UTF-8 reports how many characters came out as � (a save writes those).

# static methods

# {text, bom, damaged}: damaged is 0 for clean UTF-8.
static func read(path : String) -> Dictionary:
	var bytes : PackedByteArray = FileAccess.get_file_as_bytes(path)
	var bom : bool = _starts_with_bom(bytes)
	var body : PackedByteArray = bytes.slice(3) if bom else bytes
	var text : String = body.get_string_from_utf8()
	# clean UTF-8 turns back into exactly the bytes it came from
	var damaged : int = 0
	if text.to_utf8_buffer() != body:
		# at least 1: a cut at a zero byte (UTF-16) leaves no � to count
		damaged = maxi(text.count("�"), 1)
	return {"text": text, "bom": bom, "damaged": damaged}


static func write(path : String, text : String, bom : bool) -> Error:
	var file : FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if bom:
		file.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]))
	file.store_string(text)
	file.close()
	return OK


# private methods

static func _starts_with_bom(bytes : PackedByteArray) -> bool:
	return bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF
