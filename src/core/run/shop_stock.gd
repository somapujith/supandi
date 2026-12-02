class_name ShopStock
extends RefCounted
## The stock of one Supply Room (spec 13.5). Each item can be bought once.


## One thing for sale: a card, a Perk or a Snack.
class Item:
	extends RefCounted
	## Card, Perk or Snack id.
	var id: StringName
	var price: int = 0
	var sold: bool = false
	## Cards only: index (in RunEngine.heroes) of the hero whose pool the card came from; -1 otherwise.
	var hero: int = -1

	func to_dict() -> Dictionary:
		return {"id": String(id), "price": price, "sold": sold, "hero": hero}

	static func from_dict(data: Dictionary) -> Item:
		var item := Item.new()
		item.id = StringName(str(data.get("id", "")))
		item.price = int(data.get("price", 0))
		item.sold = bool(data.get("sold", false))
		item.hero = int(data.get("hero", -1))
		return item


var cards: Array[Item] = []
var perks: Array[Item] = []
var snacks: Array[Item] = []
## The price of the one card removal on offer.
var removal_price: int = 0
var removal_used: bool = false


func to_dict() -> Dictionary:
	return {
		"cards": _items_to_dicts(cards),
		"perks": _items_to_dicts(perks),
		"snacks": _items_to_dicts(snacks),
		"removal_price": removal_price,
		"removal_used": removal_used,
	}


static func from_dict(data: Dictionary) -> ShopStock:
	var stock := ShopStock.new()
	stock.cards = _dicts_to_items(data.get("cards", []))
	stock.perks = _dicts_to_items(data.get("perks", []))
	stock.snacks = _dicts_to_items(data.get("snacks", []))
	stock.removal_price = int(data.get("removal_price", 0))
	stock.removal_used = bool(data.get("removal_used", false))
	return stock


static func _items_to_dicts(items: Array[Item]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Item in items:
		out.append(item.to_dict())
	return out


static func _dicts_to_items(raw: Variant) -> Array[Item]:
	var out: Array[Item] = []
	if raw is Array:
		for entry: Variant in raw:
			if entry is Dictionary:
				out.append(Item.from_dict(entry))
	return out
