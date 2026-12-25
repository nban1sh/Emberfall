"""Hilde's crypt armour: one plain line per crypt section and armour weight, for her smithy.

Run from the game folder:  python3 art-src/economy/smith_stock.py
It rewrites the "smith<section>_<weight>_<slot>" items in data/items.json and Hilde's goods list,
and leaves the rest of the file as it is. Run it again after the crypt's armour sets change.

Each piece's stats sit STEP of the way from the last section's set piece to this section's (the same
measure scripts/finds.gd uses for dropped gear). Ordinary dropped gear lies 0 to 0.24 of the way, so a
smithy piece beats it. Storied pieces lie from 0.5 and relics from 0.5, so those beat the smithy, and the
set piece beats them all.
Section 1 has no set before it, so its pieces start from FLOOR of the set piece, as drops do.
"""
import json, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
ITEMS = os.path.join(HERE, "..", "..", "data", "items.json")

STEP = {1: 0.5, 2: 0.35, 3: 0.35, 4: 0.35, 5: 0.35}
# What Hilde asks for an average piece, in silver, once her mark-up for its rarity is on (items.json vendors).
PRICE = {1: 120, 2: 200, 3: 400, 4: 600, 5: 1000}
SLOT_PRICE = {"chest": 1.25, "legs": 1.15, "head": 1.0, "back": 0.9, "hands": 0.85, "feet": 0.85, "wrists": 0.75}
# Section 1's line is uncommon, so it is out when the woods are done (her rares wait for level 5).
RARITY = {1: "uncommon", 2: "rare", 3: "rare", 4: "rare", 5: "rare"}
SLOTS = ["head", "back", "chest", "wrists", "hands", "legs", "feet"]
SHOW_AHEAD = 2   # she puts a line out this many levels before it can be worn, so it can be saved for
LINES = {
	"heavy": {"stat": "str", "cls": "warrior",
		"names": {1: "Ironbound", 2: "Tempered", 3: "Blackiron", 4: "Silvered", 5: "Emberwrought"},
		"nouns": {"head": "Helm", "back": "Mantle", "chest": "Breastplate", "wrists": "Vambraces", "hands": "Gauntlets", "legs": "Greaves", "feet": "Sabatons"},
		"base": {"head": "crested_helm", "back": "pallbearers_cloak", "chest": "ridged_breastplate", "wrists": "etched_bracers", "hands": "plated_gauntlets", "legs": "cryptstone_greaves", "feet": "riveted_sabatons"},
		"tint": "cloth2", "colors": {1: "#4a4440", 2: "#5a2e2a", 3: "#26242a", 4: "#3a4a6a", 5: "#7a3a1e"}},
	"medium": {"stat": "agi", "cls": "stalker",
		"names": {1: "Hardened", 2: "Studded", 3: "Ringscale", 4: "Duskhide", 5: "Cinderscale"},
		"nouns": {"head": "Cap", "back": "Cloak", "chest": "Jerkin", "wrists": "Bracers", "hands": "Gloves", "legs": "Leggings", "feet": "Boots"},
		"base": {"head": "nightrunners_hood", "back": "travellers_cloak", "chest": "scouts_leathers", "wrists": "strapped_bracers", "hands": "lampblack_gloves", "legs": "ranger_leggings", "feet": "pathfinder_boots"},
		"tint": "cloth2", "colors": {1: "#5a4a36", 2: "#3f4a3a", 3: "#3a3a44", 4: "#4a3a52", 5: "#6a3424"}},
	"light": {"stat": "int", "cls": "arcanist",
		"names": {1: "Woven", 2: "Silk-Lined", 3: "Runed", 4: "Moonweave", 5: "Emberweave"},
		"nouns": {"head": "Hood", "back": "Shawl", "chest": "Robe", "wrists": "Cuffs", "hands": "Handwraps", "legs": "Trousers", "feet": "Slippers"},
		"base": {"head": "wayfarers_cowl", "back": "standard_bearers_cape", "chest": "starcharters_robe", "wrists": "etched_bracers", "hands": "scribes_gloves", "legs": "pilgrims_leggings", "feet": "felt_shoes"},
		"tint": "cloth3", "colors": {1: "#5a5a78", 2: "#2e4468", 3: "#3a2a4a", 4: "#5a6a8a", 5: "#8a3a22"}},
}
ICON_COL = {1: "#8a8272", 2: "#7a8a96", 3: "#5a5a66", 4: "#b0b8c8", 5: "#d0783a"}


def set_piece(items, sec, cls, piece):
	for d in items.values():
		if d.get("section") == sec and d.get("piece") == piece and cls in d.get("classes", []) \
				and ("specs" not in d or "" in d["specs"]):
			return d
	raise SystemExit("no %s %s piece in section %d" % (cls, piece, sec))


def main_of(d, stat):
	return float(d.get("stats", {}).get(stat, 0))


def make(items, floor_share, sec, weight, slot):
	ln = LINES[weight]
	now = set_piece(items, sec, ln["cls"], slot)
	last = set_piece(items, sec - 1, ln["cls"], slot) if sec > 1 else None
	step = STEP[sec]
	def mix(a, b):
		return (b * floor_share if last is None else a) + ((b - (b * floor_share if last is None else a)) * step)
	stat = ln["stat"]
	st = {stat: max(1, round(mix(main_of(last, stat) if last else 0, main_of(now, stat)))),
		"sta": max(1, round(mix(main_of(last, "sta") if last else 0, main_of(now, "sta"))))}
	base = items[ln["base"][slot]]
	look = json.loads(json.dumps(base["look"]))
	if slot == "chest":
		look.setdefault("colors", {})[ln["tint"]] = ln["colors"][sec]
	d = {"name": "%s %s" % (ln["names"][sec], ln["nouns"][slot]), "slot": slot}
	if slot != "back":
		d["weight"] = weight
	d["rarity"] = RARITY[sec]
	d["level"] = int(now["level"])
	d["shop_from"] = max(1, int(now["level"]) - SHOW_AHEAD)
	if "armor" in now:
		d["armor"] = max(1, round(mix(float(last.get("armor", 0)) if last else 0, float(now["armor"]))))
	d["stats"] = st
	d["price"] = max(1, round(PRICE[sec] * SLOT_PRICE[slot] / float(TIERS[RARITY[sec]]["price"])))
	d["worth"] = round(sec - 1 + step, 2)
	d["icon"] = [base["icon"][0], ICON_COL[sec]]
	d["look"] = look
	d["desc"] = "Smithy work from Hilde's forge in Fort Aldmere."
	return d


def block_span(s, key):
	m = re.search(r'\n    ' + re.escape(json.dumps(key)) + r': \{', s)
	if not m:
		return None
	i, depth, instr = m.end(), 1, False
	while depth:
		c = s[i]
		if instr:
			if c == "\\":
				i += 1
			elif c == '"':
				instr = False
		elif c == '"':
			instr = True
		elif c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
		i += 1
	a = m.start()
	if s[a - 1] == ",":   # take the comma before it, so the last entry leaves none behind
		a -= 1
	return a, i


if __name__ == "__main__":
	s = open(ITEMS, encoding="utf-8").read()
	data = json.loads(s)
	items = data["items"]
	TIERS = data["vendors"]["hilde"]["tiers"]
	floor_share = float(json.load(open(os.path.join(HERE, "..", "..", "data", "finds.json")))["first_section_floor"])
	# take out the last run's pieces
	for k in [k for k in items if re.match(r"smith\d_", k)]:
		a, b = block_span(s, k)
		s = s[:a] + s[b:]
	made = {}
	for sec in range(1, 6):
		for weight in LINES:
			for slot in SLOTS:
				made["smith%d_%s_%s" % (sec, weight, slot)] = make(items, floor_share, sec, weight, slot)
	text = ""
	for k, d in made.items():
		body = json.dumps(d, indent=2, ensure_ascii=False).replace("\n", "\n    ")
		text += ",\n    %s: %s" % (json.dumps(k), body)
	# the items dictionary ends where "loot" begins
	end = s.index('\n  },\n  "loot": {')
	s = s[:end].rstrip() + text + s[end:]
	# Hilde's goods: the old smith ids out, the new ones in
	m = re.search(r'("hilde": \{.*?"goods": \[)(.*?)(\n\s*\])', s, re.S)
	goods = [g for g in json.loads("[" + m.group(2) + "]") if not re.match(r"smith\d_", g)] + list(made)
	ind = re.search(r'\n(\s*)"', m.group(2)).group(1)
	s = s[:m.start(2)] + ",".join("\n" + ind + json.dumps(g) for g in goods) + s[m.end(2):]
	json.loads(s)   # still valid
	open(ITEMS, "w", encoding="utf-8").write(s)
	print("wrote %d smithy pieces" % len(made))
