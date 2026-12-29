class_name CharacterData
extends RefCounted
## Immutable definition for one of the 12 playable cast members.

var id: String = ""
var display_name: String = ""
var trait_text: String = ""
var shape: String = "cube"
var color: Color = Color.WHITE
var text_contrast: String = "navy"
var accessory: String = ""
var idle_desc: String = ""
var win_desc: String = ""
var loss_desc: String = ""


static func from_dict(data: Dictionary) -> CharacterData:
	var c := CharacterData.new()
	c.id = str(data.get("id", ""))
	c.display_name = str(data.get("name", c.id.capitalize()))
	c.trait_text = str(data.get("trait", ""))
	c.shape = str(data.get("shape", "cube"))
	c.color = Color.html(str(data.get("color", "#8C96A0")))
	c.text_contrast = str(data.get("text_contrast", "navy"))
	c.accessory = str(data.get("accessory", ""))
	c.idle_desc = str(data.get("idle", ""))
	c.win_desc = str(data.get("win", ""))
	c.loss_desc = str(data.get("loss", ""))
	return c


func get_contrast_color() -> Color:
	return Palette.PAPER if text_contrast == "cream" else Palette.NAVY
