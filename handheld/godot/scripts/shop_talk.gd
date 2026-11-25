class_name ShopTalk
## The shopkeeper's lines (web shopkeeper-talk.js LINES): one is picked at random per kind, never the same twice in a row.

const LINES := {
	"welcome": [
		"Welcome to my shop!",
		"Ah, a customer! Come in, come in.",
		"Welcome! Take a look around.",
		"Fresh stock, just for you.",
		"Welcome back, duelist!",
		"Browse all you like. Buying is better.",
		"Step right up! Everything is for sale.",
		"Welcome! Mind the price tags.",
	],
	"ultra": [
		"Ooh, one of my best cards!",
		"An Ultra Rare! You have a good eye.",
		"I was saving that one for someone special.",
		"That card is a real treasure.",
		"Now that is a premium pick!",
		"Hard to part with that one...",
		"The crown jewel of my shelf. Sold!",
		"You won’t find a rarer card around here.",
		"Collectors would fight over that one.",
		"Top-shelf taste, I see!",
	],
	"premiumRelic": [
		"Good choice. I recommend that relic myself.",
		"That relic is worth every coin.",
		"A fine relic! It will carry you far.",
		"My personal favourite. No regrets.",
		"Strong stuff. Use it wisely.",
		"That one is a staff pick!",
		"Premium relic for a premium duelist.",
		"I would have kept that one myself.",
		"Ah, the good stuff. Smart buy.",
		"That relic has won a lot of duels.",
	],
	"pack": [
		"Packs! My bestsellers.",
		"May the rare cards find you.",
		"Nothing beats that fresh-pack smell.",
		"I had a good feeling about that pack.",
		"Fresh packs, fresh chances!",
		"Hope you pull something shiny.",
		"Every pack is a little adventure.",
		"No refunds on bad pulls, mind you.",
		"Something rare was in there, I bet.",
		"Come back for more packs anytime!",
	],
	"relic": [
		"A relic! Fine taste.",
		"That one has a story behind it.",
		"Handle it with care.",
		"Relics make the duelist, they say.",
		"A little edge never hurts.",
		"Pleasure doing business!",
		"That will serve you well.",
		"Found that one in an old ruin.",
		"Ancient power, fair price.",
		"One relic, coming right up.",
	],
	"single": [
		"Good pick! That fits your deck.",
		"Building something nice, are we?",
		"Singles! The smart duelist’s choice.",
		"No gambling, just the cards you want.",
		"Fine cards for a fine deck.",
		"Hand-picked. I like it.",
		"Your deck thanks you.",
		"Solid choice. Solid card.",
		"That’s a card I would play too.",
		"Thank you kindly!",
	],
	"mixed": [
		"Quite the shopping spree!",
		"A little of everything, eh?",
		"Now that is a proper haul!",
		"You’re my favourite customer today.",
		"Business is booming!",
		"Bit of everything! I like your style.",
		"Big spender! I like it.",
		"Let me bag all that up for you.",
		"A balanced diet of goods. Excellent.",
		"Come back soon, and bring more coins!",
	],
	"poke": [
		"Hey! Hands off!",
		"Stop that!",
		"Touch the cards, not me!",
		"Ow! What was that for?",
		"I’m not for sale!",
		"Personal space, please.",
		"Do you mind?",
		"Poke me again and prices go up.",
		"The merchandise is over there!",
		"Careful! I bruise easily.",
	],
	"empty": [
		"Why are you even here?",
		"There’s nothing for you here.",
		"Get the hell outta my store!",
		"Did you get lost?",
		"Nothing to buy. Move along.",
	],
	"reroll": [
		"Let me show you my other wares.",
		"Not your style? Try these!",
		"Fresh stock, coming up!",
		"Maybe you’ll like these better.",
		"I have plenty more in the back.",
		"Picky, picky! How about these?",
		"Okay, okay. Feast your eyes on this.",
		"One moment... there we go!",
		"These just came in.",
		"Something here should catch your eye.",
	],
}

static var _last := {}

static func pick(kind: String) -> String:
	var list: Array = LINES.get(kind, [])
	if list.is_empty():
		return ""
	var i := randi() % list.size()
	while list.size() > 1 and i == int(_last.get(kind, -1)):
		i = randi() % list.size()
	_last[kind] = i
	return str(list[i])

## shopkeeper-talk.js purchaseLine: an Ultra Rare first, then a relic of 120+ coins, then the mix of kinds bought.
static func purchase_kind(items: Array) -> String:
	for x in items:
		if x.get("ultra", false):
			return "ultra"
	for x in items:
		if str(x.kind) == "artifact" and int(x.get("price", 0)) >= 120:
			return "premiumRelic"
	var kinds := {}
	for x in items:
		kinds["relic" if str(x.kind) == "artifact" else ("single" if str(x.kind) == "single" else "pack")] = true
	return kinds.keys()[0] if kinds.size() == 1 else "mixed"
