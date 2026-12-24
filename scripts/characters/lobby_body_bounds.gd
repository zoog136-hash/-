extends RefCounted
## Where the character itself stands in each original lobby body, [left, top,
## right, bottom] in the body's own coordinates (y down). The bodies are whole
## scenes: smoke, lightning and thrown chains reach up to 20 times as far as the
## character, so a fit to everything drawn made some characters a few pixels
## tall. Measured by tools/spine36/measure_lobby_bodies.py from the pinned lobby
## pack (lobby_pack_installer.gd MANIFEST_SHA): the solid part of the normal
## pieces that stays through the looped clip, without rows and columns that
## hold only a blade, a handle or a chain. The top is the same for all: every
## head was drawn just under the line -650, hair and hoods included.
## Keyed by the SHA-256 of the body's original Spine JSON.
const BODIES := {
	"fb612d9485bda9ec3f9441278602f59a6213f23617b60ba1a5fd017a50cc4016": [520, -650, 976, 116], # Spine_Berserker_Female
	"a23854010f33af6fbdbf9c00773ab962bdf6e113ca3ab7898093aceedbda6067": [680, -650, 1108, 80], # Spine_Berserker_Male_2nd
	"f92009cbf2f3dd41f48835263e056be4fe4e9fff3584380db9b43206bcae5e8d": [-32, -650, 552, 196], # Spine_DarkElf_Male_2nd
	"f2aa5b816f9210207dc2972f4c6b2c210fbbcc806dc274428f5c4e94f3809b87": [476, -650, 1512, 228], # Spine_DarkKnight_F
	"5552867afd6011bfa5bbb6c29656eb5cec9a170ea414a94d7737f67fabaa9d62": [528, -650, 1180, 388], # Spine_DarkKnight_Male_2nd
	"0bc6f46c7306cd1bd10e5ab6e55be9fd3e41c0055edbbb90c488f2983e9d1711": [60, -650, 400, 132], # Spine_Darkelf_Female_2nd
	"350b8aa8b1669b5bd2260fc8a864e3b6447268b8f9047ca07a3123e08828ce65": [452, -650, 1124, 96], # Spine_DivineSwordMaster_Male
	"f2ab2e5fdfcbcbb6ccc9a21f5f48d9bd458536015fa7cded4654aa3d9834ace4": [584, -650, 1036, 108], # Spine_Divine_Sword_Master
	"525f2ba6a05eb7ece0bbf42b9d869490852d3053258ff538c7757cafe9e0e6c3": [708, -650, 1064, 528], # Spine_Elf_Female_2nd
	"729a230825705a41391b6bc8a67264e397a5de93437cede78fe52ce0d3336092": [540, -650, 1064, 308], # Spine_Elf_Male_2nd
	"32aa820340fd84df0668bfd81469204d13dc3ec984b926063c6ae4e16781b290": [696, -650, 1024, 80], # Spine_God_Thunder_Female
	"e7d3cc0cbbd668420b692dadea9ca1d49fee70c59b7faefcfa7260e037f3f635": [664, -650, 1012, 40], # Spine_God_Thunder_Male
	"ed2f488b2690b5787826012bd52d169c90dcc3c9a1540091ecd697f5002a81b7": [812, -650, 1020, 524], # Spine_Gunner_Female_2nd
	"9f0897cba67748c75ca3b7123a525627bdf04fa581504e3063b8afbab8204dbc": [52, -650, 500, 112], # Spine_Gunner_Male_2nd
	"df24680fa6cdb1038ced926f4e302e0ba1f81c3d3e09aff496d31164f2cbd60d": [-12, -650, 336, 80], # Spine_Knight_Female
	"4285bcb692ab926826632811416c27dc0e404d2c3cc8f2744a1d90aa52cce1e4": [8, -650, 420, 64], # Spine_Knight_Male
	"d500cab9ace125f1cb71bd0f6658c8a102d9e02e30a626ebd04dda8cf3bdd5f6": [704, -650, 1224, 356], # Spine_Magician_Female_2nd
	"df208c851a502fc6103737f1d07cc3040ca15d8c9e72c60c439041ad9820748f": [764, -650, 1292, 124], # Spine_Magician_Male_2nd
	"b7cf9a8e5f6dfd4c8d85d1b8d6b8b68246a1a2c60151dfe65ee8d8962e18e451": [684, -650, 1220, 244], # Spine_Prince_Male_2nd
	"9692fa5e94234506a6078e6d236a8c9a45546a5ba3d11b6fc221464fd97beba1": [720, -650, 1240, 240], # Spine_Princess_2nd
	"2e04fc233fe91fb8739cd40b8a05079701a76b36e07c87fa85794a493ea3b96b": [372, -650, 1104, 140], # Spine_Reaper_F
	"1b98f4949e8287d2cc8f58af6bfe45dfc3b4f378a8063e97e248ca9bdd1f6691": [476, -650, 1016, 104], # Spine_Reaper_Male
	"4e20712c44e129eaa25a7881f8abe44e9a6a49f24970918ae874dc18ae0ef02a": [532, -650, 1148, 112], # Spine_SpellBlade_Male
	"d6ee30a1f425582ba539d609221ed719f4a2caaf25b06ddef78f206409d769ef": [388, -650, 1080, 88], # Spine_Warrior_Female
	"91107389d3226fcfdf9ddb8039dc888b058fd27c019fede5aaa950b659d6113c": [496, -650, 1288, 180], # Spine_Warrior_Male
}
## TWILIGHT choice: the client's own scale is not known. A body that ends at
## the knee is not blown up beside one drawn down to the feet.
const LARGEST_ZOOM := 0.75
## Effects that reach past the place fade out over this much of its sides and
## top (design units) instead of ending in a straight edge.
const FADE := 56.0
## The lower edge: bodies drawn to the thigh or knee end there in a straight cut.
const LOWER_FADE := 24.0

## The character's place in the body read from that original JSON, an empty
## rectangle when it is not one of the 25 original bodies.
static func of(source_sha256: String) -> Rect2:
	var place: Variant = BODIES.get(source_sha256)
	return Rect2(place[0],place[1],place[2] - place[0],place[3] - place[1]) if place is Array else Rect2()
