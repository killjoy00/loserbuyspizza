class_name HouseRules
extends RefCounted
## One optional twist on a round, chosen in Settings. MinigameBase and GameplayHost apply it, so games need no code for it.

const SURPRISE: String = "surprise" # a random rule each round
const NAMES: Dictionary = {
	"double_speed": "DOUBLE SPEED",
	"mirrored": "LEFT IS RIGHT",
	"slippery": "SLIPPERY",
	"broken_clock": "BROKEN CLOCK",
}
const READING_GENRES: Array[String] = ["Trivia", "Bluff"] # nobody moves here, and people need time to read


static func is_reading_game(meta: MinigameMeta) -> bool:
	return meta != null and READING_GENRES.has(meta.genre)


## The rule this round is played under. "" is a normal round. `last` is the previous round's, so a surprise changes.
static func for_round(setting: String, meta: MinigameMeta, last: String = "") -> String:
	var fits: Array = NAMES.keys()
	if is_reading_game(meta):
		fits = ["broken_clock"]
	if setting == SURPRISE:
		if fits.size() > 1:
			fits.erase(last)
		return fits.pick_random()
	return setting if fits.has(setting) else ""


static func make_tag(rule: String) -> Label:
	var tag := Label.new()
	tag.text = "HOUSE RULE: %s" % str(NAMES.get(rule, rule.to_upper()))
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Palette.style_label(tag, 44, Palette.NAVY)
	tag.add_theme_stylebox_override("normal", Palette.make_flat_box(Palette.MUSTARD, Palette.NAVY, 5, 4, 20, 8))
	return tag
