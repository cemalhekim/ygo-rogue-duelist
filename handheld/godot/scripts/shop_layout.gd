class_name ShopLayout
## Where the shop's parts sit on the 1920x1080 stage (web .shop-compact landscape): the stock column on the left, the
## counter, relics and reference buttons on the right; a relic-only shop (web .relic-only-shop: Copycat, the Dueling
## Engine) is one full-width column, the counter on top and a three-column relic row under it.

const STOCK_X := 48.0
const STOCK_W := 1150.0
## Shelf height and tops: each heading's baseline sits HEAD_ABOVE over its shelf, so a focused item's frame
## (UIKit.FOCUS_REACH) stays clear of the heading's letters.
const SHELF_H := 218.0
const SHELF_Y := [154.0, 444.0, 734.0]
const HEAD_ABOVE := 22.0
## The reference buttons' top (their LB prompt sits in the gap over REROLL, clear of the relic row).
const BUTTONS_Y := 884.0
const GAP := 22.0
## Items per shelf page (more are paged with LT/RT).
const CAP := {"featured": 5, "general": 6, "packs": 7, "relics": 3}
## The reference buttons: [key, label, width].
const BUTTONS := [["tour", "?", 64.0], ["scorecard", "Coin scorecard", 196.0], ["relics", "Relics", 132.0], ["reroll", "REROLL", 202.0]]

static func counter_area(relic_only: bool) -> Rect2:
	return Rect2(48, 112, 1824, 420) if relic_only else Rect2(1236, 112, 636, 420)

static func relic_row(relic_only: bool) -> Rect2:
	return Rect2(390, 602, 1140, 238) if relic_only else Rect2(1236, 602, 636, 238)

## The left edge of the reference button row (centred under a relic-only shop's relics).
static func buttons_x(relic_only: bool) -> float:
	var w := -14.0
	for b in BUTTONS:
		w += b[2] + 14.0
	return (1920.0 - w) / 2.0 if relic_only else 1236.0

## The product's box on its shelf (singles and packs on the left, relics under the counter).
static func slot(shelf: String, k: int, x: Dictionary, relic_only: bool) -> Rect2:
	if shelf == "relics":
		var row := relic_row(relic_only)
		var w := (row.size.x - 2 * 18.0) / 3.0
		return Rect2(row.position.x + k * (w + 18.0), row.position.y, w, row.size.y)
	var y: float = SHELF_Y[["featured", "general", "packs"].find(shelf)]
	var art_h := SHELF_H - 12.0
	var w := art_h / (420.0 / 288.0) + 12.0
	if str(x.kind) == "pack":
		w = art_h * 390.0 / 798.0 + 12.0
	elif str(x.kind) == "deck":
		w = art_h * 0.72 + 12.0
	return Rect2(STOCK_X + k * (w + GAP), y, w, SHELF_H)

## Shelf pages: the most any shelf needs.
static func pages(r: Dictionary) -> int:
	var stock := ShopRules.shop(r)
	var counts := {"general": maxi(0, stock.filter(func(x): return str(x.kind) == "single").size() - 5), "packs": stock.filter(func(x): return str(x.kind) in ["pack", "deck"]).size(), "relics": stock.filter(func(x): return str(x.kind) == "artifact").size()}
	var most := 1
	for k in counts:
		most = maxi(most, ceili(counts[k] / float(CAP[k])))
	return most
