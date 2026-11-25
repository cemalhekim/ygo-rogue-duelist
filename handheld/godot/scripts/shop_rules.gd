class_name ShopRules
## The shop's rules as the web client reads them (mobile.js renderShop and its helpers, experience-ui.js
## shopRerollPrice, jar-relics.js, relic-lock.js, shop-ultra.js): what an item is, what it costs, whether it can be
## paid (Blood Toll pays in LP, keeping 1), what is locked, owned or sold. Plain functions over Game.state.run.

const LP_ICON := "assets/icons/yugipedia/genres-reduce-life-points.png"
const COIN_ICON := "assets/ui/coins.png"

static func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

static func shop(r: Dictionary) -> Array:
	return r.get("shop") if r.get("shop") is Array else []

static func character(r: Dictionary) -> Dictionary:
	return Game.character(int(r.get("character", -1)))

## web `fixed`: Copycat and the Dueling Engine buy relics only.
static func relic_only(r: Dictionary) -> bool:
	var c := character(r)
	return bool(c.get("copycat", false)) or c.get("engine_deck") not in [null, false, ""]

static func level(r: Dictionary) -> int:
	return int(RouteRules.num(r.get("challenge_level")))

## Blood Toll (shadow relic): purchases cost 10 LP per coin instead of coins, keeping 1 LP (payment.py).
static func lp_pay(r: Dictionary) -> bool:
	return "cursed_blood_toll" in RouteRules.artifacts(r) and r.get("history_mode") != "tag"

static func pay_cost(r: Dictionary, c: int) -> int:
	return c * 10 if lp_pay(r) else c

static func can_pay(r: Dictionary, c: int) -> bool:
	if c <= 0:
		return true
	return int(r.get("lp", 0)) - c * 10 >= 1 if lp_pay(r) else int(r.get("gold", 0)) >= c

static func currency_icon(r: Dictionary) -> String:
	return LP_ICON if lp_pay(r) else COIN_ICON

## experience-ui.js shopRerollPrice: free with Dice Jar's use or a Cursed Restock reroll left, else 10, 20, 40, 60, 100,
## 150, then +50 each.
static func reroll_price(r: Dictionary) -> int:
	if RouteRules.free_jar_use(r, "dice_jar", "shop") or restock_free_left(r) > 0:
		return 0
	var n := maxi(0, int(RouteRules.num(r.get("shop_rerolls"))))
	return [10, 20, 40, 60, 100, 150][n] if n < 6 else 200 + 50 * (n - 6)

static func restock_free_left(r: Dictionary) -> int:
	if level(r) == -1:
		return 0
	var copies := RouteRules.artifacts(r).count("cursed_cursed_restock") + (1 if str(r.get("mirror_copy", "")) == "cursed_cursed_restock" else 0)
	if copies == 0:
		return 0
	var used = r.get("restock_rerolls")
	var key := "%d:%d" % [int(RouteRules.num(r.get("loop"))), int(r.get("round", 0))]
	var n := int(RouteRules.num(used.get("n"))) if used is Dictionary and str(used.get("at", "")) == key else 0
	return maxi(0, 2 * copies - n)

## web restockOne / restockLocked: Cursed Restock allows one purchase per stock.
static func restock_one(r: Dictionary) -> bool:
	return "cursed_cursed_restock" in RouteRules.artifacts(r) or str(r.get("mirror_copy", "")) == "cursed_cursed_restock"

static func restock_locked(r: Dictionary, x: Dictionary) -> bool:
	return bool(r.get("restock_bought", false)) and restock_one(r) and not x.get("sold", false) and not x.get("greed", false)

## relic-lock.js relicLocked: a locked relic stays after rerolls and in the next shop.
static func relic_locked(r: Dictionary, x: Dictionary) -> bool:
	var locks: Array = r.get("relic_locks") if r.get("relic_locks") is Array else []
	return str(x.get("kind", "")) == "artifact" and not x.get("sold", false) and str(x.get("id", "")) in locks

## Whether the item can be picked at all (web: the purchase tick is disabled when sold, locked by Cursed Restock or not
## a relic in a relic-only shop).
static func selectable(r: Dictionary, x: Dictionary) -> bool:
	return not x.get("sold", false) and not restock_locked(r, x) and not (relic_only(r) and str(x.get("kind", "")) != "artifact")

## shop-ultra.js isShopUltra: an unsold single that is an Ultra Rare.
static func ultra(x: Dictionary) -> bool:
	if str(x.get("kind", "")) != "single" or x.get("sold", false):
		return false
	var id := int(x.get("id", 0))
	if Rarity.ultra(id):
		return true
	for s in Game.card(id).get("sets", []):
		if s is Dictionary and str(s.get("rarity", "")) == "Ultra Rare":
			return true
	return false

## The item's name (web product(): a deck adds "· Adds to collection").
static func item_name(x: Dictionary) -> String:
	match str(x.get("kind", "")):
		"single":
			return str(Game.card(int(x.id)).get("name", "Card"))
		"deck":
			return str(x.get("name", "Deck")) + " · Adds to collection"
		"pack":
			return str(Rarity.pack_info(str(x.id)).get("name", "Pack"))
	return DuelLook.relic_name(str(x.get("id", "")))

static func item_art(x: Dictionary) -> String:
	match str(x.get("kind", "")):
		"single":
			return Game.card_image(int(x.id))
		"deck":
			return "assets/decks/%s.jpg" % str(x.get("art", ""))
		"pack":
			return "assets/packs/%s.jpg" % str(x.id)
	return DuelLook.relic_art(str(x.get("id", "")))

## Copies of each card id in the card pool (web owned map).
static func owned_counts(r: Dictionary) -> Dictionary:
	var out := {}
	for id in r.get("pool", []) if r.get("pool") is Array else []:
		out[int(id)] = int(out.get(int(id), 0)) + 1
	return out

## web copyLimit for the owned badge: 0 (no limit) with Broken Limiter, else 3.
static func copy_limit(r: Dictionary) -> int:
	return 0 if "broken_limiter" in RouteRules.artifacts(r) else 3

static func total(r: Dictionary, picked: Array) -> int:
	var n := 0
	for i in picked:
		var x: Dictionary = shop(r)[i]
		if not x.get("sold", false):
			n += int(x.get("price", 0))
	return n

## The shelf heading: the encounter's featured label before the first reroll, then "General stock".
static func featured_label(r: Dictionary) -> String:
	if int(RouteRules.num(r.get("shop_rerolls"))) > 0:
		return "General stock"
	var reward = r.get("shop_reward")
	return str(reward.get("label")) if reward is Dictionary and reward.get("label") else "Featured stock"

## mobile.js relicCopies / relicNegated outside a duel.
static func relic_copies(r: Dictionary, key: String) -> int:
	return RouteRules.artifacts(r).count(key)

## The relic's sell price (web ownedRelicCard: half the shop price, rounded down); shadow relics cannot be sold.
static func sell_price(key: String) -> int:
	var row = Game.content.get("artifacts", {}).get(key)
	return int(row[1]) / 2 if row is Array and row.size() > 1 else 0

static func shadow(r: Dictionary, key: String) -> bool:
	var cursed: Array = r.get("cursed_artifacts") if r.get("cursed_artifacts") is Array else []
	return key in cursed

## web relicKind: shadow relics (two parts) and fused relics are drawn apart.
static func relic_kind(key: String) -> String:
	var info = Game.content.get("artifactInfo", {}).get(key)
	if key.begins_with("cursed_") or (info is Dictionary and info.get("parts") is Array and (info.parts as Array).size() == 2):
		return "cursed"
	return "fused" if Game.content.get("fusionMaterials", {}).has(key) else ""

## The relic's shop price (content.artifacts[key][1]).
static func relic_price(key: String) -> int:
	var row = Game.content.get("artifacts", {}).get(key)
	return int(row[1]) if row is Array and row.size() > 1 else 0

## choice-relics-ui.js pendingRelicChoice.
static func pending_relic_choice(r: Dictionary) -> bool:
	if r.is_empty() or level(r) == -1:
		return false
	var offer = r.get("relic_offer")
	return (offer is Dictionary and offer.get("options") is Array and not (offer.options as Array).is_empty()) \
		or int(RouteRules.num(r.get("card_picks"))) > 0 or int(RouteRules.num(r.get("name_change_picks"))) > 0 \
		or (r.get("weight_picks") is Array and not (r.weight_picks as Array).is_empty())

## Golden Card Sleeve choices still owed (web offerGoldenCards: copies owned minus cards chosen).
static func golden_chosen(r: Dictionary) -> Array:
	if r.get("golden_cards") is Array:
		return r.golden_cards
	return [r.golden_card] if r.get("golden_card") != null else []

static func golden_pending(r: Dictionary) -> int:
	return RouteRules.artifacts(r).count("golden_sleeve") - golden_chosen(r).size()

## feedback_update typeChoicePending: DNA Rewrite without a chosen monster Type.
static func type_pending(r: Dictionary) -> bool:
	return level(r) != -1 and "dna_rewrite" in RouteRules.artifacts(r) and r.get("monster_type") in [null, ""]
