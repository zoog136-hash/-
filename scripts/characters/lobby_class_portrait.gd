extends RefCounted
## The original HUD portrait of one class and gender (ClassAssets
## MainHUDPortraitID) for the lobby's own screens, read as a single file.
##
## The general image owner (source523_image_assets.gd) opens the whole image
## index for any picture: about 130 MB on disk and some 400 MB while it is
## first built. The lobby needs at most one 79x84 picture per character, so
## it reads those files directly. Each entry pins the member of the installed
## image pack that the original AssetView row names, with its SHA-256; other
## bytes are refused, and nothing stands in for a missing picture.
const FOLDER := "originals/Image/UIImage"
const MAX_BYTES := 256 * 1024
## MainHUDPortraitID -> [original file, SHA-256], all 25 ClassAssets rows.
const FILES := {
	350942: ["Hud_Cha_Knight_M.png", "05018e0c160bcc8a86730a379490e64d15adbf89fce89f645107ce84af47e755"],
	350952: ["Hud_Cha_Knight_W.png", "83ca23aa7976790099702d25c720c187029c8c507412b0d30a384a81ccee758f"],
	350892: ["Hud_Cha_Elf_M.png", "b3078356c8673146b54ea5d32cb27b043bc39c9a34eca233f268f4588d846414"],
	350902: ["Hud_Cha_Elf_W.png", "16697a6e84d7d365e371f274d7c0868ca86514bb12be640fa50d2fe3dd27ca13"],
	350962: ["Hud_Cha_Magician_M.png", "0760f574465ba97f45232b4d53a4c52e7704a46f34ef9e308a3939aab23eecbf"],
	350972: ["Hud_Cha_Magician_W.png", "774dec18ecf3a3360cbef8540372f441852e448ff40f52229292f9b8b2a13c77"],
	350852: ["Hud_Cha_Darkelf_M.png", "4d051bba44635b82cc9ec5e7b10aa6dfae09ebe02079fcb166eab5e2166eac0b"],
	350862: ["Hud_Cha_Darkelf_W.png", "5da15ed663656ca0de44d1dd40efbaaa141dbf01ea5b46e19c8eb1e501cd426b"],
	350842: ["Hud_Cha_Berserker_M.png", "cfb983ca77336add55a12adc842a3d5a7de3baaff5f824ad3677bf835fa74853"],
	413272: ["Hud_Cha_Berserker_W.png", "7750e98142e21bf2ee1e1a23a838aa21ed8cf6b08d9dfff879c8ac81444d6120"],
	351052: ["Hud_Cha_Warrior_M.png", "a917ce73085d51109b2b7291a960296b229aa7c9c358cb46995aa558e9892a1a"],
	382902: ["Hud_Cha_Warrior_W.png", "5e5765802284cfc3403509b036b3ee1279fdc67ad1d6a50ad7e722e8d3352bc9"],
	350982: ["Hud_Cha_Prince_M.png", "941bf0dd9033be7a29ba27609a50b1768f40975f9fb01bf41eff6dbd604f8a01"],
	350992: ["Hud_Cha_Prince_W.png", "0a77e5ff35ecfe0486ce6d03d361e724dbcd92a4a29246b82dfbba90d3b9b656"],
	350922: ["Hud_Cha_Gunner_M.png", "1a00acfb77f91b6c50f0ce071510d0f8cc863c8e9fc26782cf9d568a85bd357b"],
	350932: ["Hud_Cha_Gunner_W.png", "839a149ce0fc31c7f441fedfe061d9aebe1503ff757f0c1ac8637358a4b3dd76"],
	350872: ["Hud_Cha_Darkknight_M.png", "800ba573716f78cfc51b1ef1e67133445e9eeec5ea6e7292b272b9663a8f920b"],
	350882: ["Hud_Cha_Darkknight_W.png", "05e6b19b9120fd1a168af6bffe94f426b25daa5a9ff2e1ca11c973a1d9876fc1"],
	351022: ["Hud_Cha_Saintpaladin_M.png", "45341771413137c9abde186fa2f3ff9002b9e84f81a090ba49a70616b165b3dd"],
	351032: ["Hud_Cha_Saintpaladin_W.png", "3775ff3ed20a137032274640cb0617b1d9279d23ea1e545af277584a9c3241e3"],
	351002: ["Hud_Cha_Reaper_M.png", "98c6d4af1b255a80dfc9b4929aa5d2fe4412aab6d84ffc9b10f2ee159b15c215"],
	351012: ["Hud_Cha_Reaper_W.png", "edffbc26fb604d26368c19d58135eac8a5cc0beed9b38fb8608e3ea5e13d765a"],
	350912: ["Hud_Cha_Godthunder_M.png", "0e112420ffea571d220a9c74482348a75fe2eedd45f9761c8fb390dfd26a8856"],
	376703: ["Hud_Cha_Godthunder_W.png", "5ecc0baf44d579891ca4d36ef2cab1323614c3b4825b93f669effd0c8abb0b5d"],
	351042: ["Hud_Cha_Spellblade_M.png", "aeef17e220349a510fb9dbdc47b49d546289cd2a862b78b80cdaeeda8d58dc3d"],
}
## Asset ID -> texture, for the pack root in _root.
static var _textures: Dictionary = {}
static var _root: String = ""

## The selected image pack root ("" when none is selected).
static func root() -> String:
	var value: String = OS.get_environment("TWILIGHT_SOURCE523_IMAGES")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-images="): value = argument.trim_prefix("--source523-images=")
	return value

## {ok, texture, reason} for a ClassAssets row of the installed definitions.
static func resolve(assets: Dictionary) -> Dictionary:
	var folder: String = root()
	if folder.is_empty(): return _missing("image_pack_not_selected")
	if folder != _root:
		_textures.clear()
		_root = folder
	var id: int = int(assets.get("MainHUDPortraitID", 0))
	if not FILES.has(id): return _missing("portrait_id_not_original:%d" % id)
	if _textures.has(id): return {"ok": true, "texture": _textures[id], "reason": ""}
	var name: String = FILES[id][0]
	var file := FileAccess.open(folder.path_join(FOLDER).path_join(name), FileAccess.READ)
	if file == null: return _missing("file_missing:" + name)
	if file.get_length() > MAX_BYTES: return _missing("file_size:" + name)
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	if context.finish().hex_encode() != FILES[id][1]: return _missing("file_hash:" + name)
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK: return _missing("file_decode:" + name)
	_textures[id] = ImageTexture.create_from_image(image)
	return {"ok": true, "texture": _textures[id], "reason": ""}

static func _missing(reason: String) -> Dictionary:
	return {"ok": false, "texture": null, "reason": reason}
