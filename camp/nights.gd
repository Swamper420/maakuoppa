extends RefCounted
## The campaign as data. Hours run 20.0 .. 30.0 (06:00). Places are sites of the map; `off` is metres in the site's own frame.
##
## tasks    done in order. type: eat {goal kcal} | reach {site, radius} | bring {kind, goal, from: site} home | break {site, what, goal}
##          | take {site, what, goal} | home (inside, shut) | survive {until} | sweep | wait | shot | wreck. Lying down is implied at the end.
##          text: the whole instruction, verb and place first. label: the two or three words on the wrist, before the figures.
## extras   {id, type: "bring|eat", kind, goal, site, label, text}: written under "If there is time". Never required, always worth it.
## patrols  {at, kind, n, route: sites, alt, until, asleep, sentry, off, ring: metres, line, spacing, tag}
## things   breakables Camp puts on the site: {id, site, what: "strip|power|anchor|map", off, turn}
## loot     loose items: {kind, site, off, n}

const DAWN_WARNING := 29.5
const DAWN := 30.0
const STORY := 7

const DRONE := &"drone"
const HUNTER := &"hunter"
const SENTRY := &"sentry"

const TABLE: Array[Dictionary] = [
	{},
	{
		name = "Puolukka", gloss = "lingonberries",
		weather = {temperature = -14.0, snowfall = 0.0, wind = 0.06, fog = 0.12, cloud = 0.35, moon = 0.75},
		brief = "Lie still until the drone has gone. Then find food, get home and shut the hatch.",
		start = &"start", script = &"first",
		tasks = [
			{id = &"eat", type = &"eat", goal = 110.0, label = "Eat", text = "Dig berries out of the snow. Eat two handfuls."},
			{id = &"home", type = &"home", site = &"dugout", label = "Get home", text = "Walk home to the dugout. Shut the hatch behind you."},
			{id = &"roof", type = &"wait", site = &"dugout", label = "Keep still", text = "It is on the roof. Keep still until it steps down."},
			{id = &"shot", type = &"shot", site = &"dugout", label = "The shot", text = "Open the firing slit. Shoot the cable behind its right knee."},
			{id = &"wreck", type = &"wreck", site = &"dugout", label = "Finish it", text = "Go out and strike its head three times with the skillet, before it gets up."},
			{id = &"wire", type = &"bring", kind = &"wire", goal = 1, site = &"dugout", label = "Copper", text = "Pull the copper out of the wreck. Carry it inside."},
		],
		patrols = [], things = [],
		loot = [{kind = &"wood", site = &"dugout", off = Vector3(-3.4, 0.1, 5.4), n = 1}],
		extras = [{id = &"stake", type = &"bring", kind = &"wood", goal = 1, site = &"dugout", label = "Pine stake", text = "Bring in the pine stake that lies beside the hatch. Bolts are made of it."}],
	},
	{
		name = "Kupari", gloss = "copper",
		weather = {temperature = -18.0, snowfall = 0.25, wind = 0.15, fog = 0.2, cloud = 0.6, moon = 0.6},
		brief = "The relay mast in the east is dead. There are three spools of copper on the feeder at its foot. Carry them home.",
		tasks = [
			{id = &"mast", type = &"reach", site = &"mast", radius = 16.0, label = "Relay mast", text = "Walk to the relay mast in the east. It stands forty metres high."},
			{id = &"strip", type = &"take", site = &"mast", what = &"strip", goal = 3, label = "Spools", text = "Pull the three spools of copper off the feeder at the foot of the mast."},
			{id = &"wire", type = &"bring", kind = &"wire", goal = 3, site = &"dugout", label = "Copper home", text = "Carry the three spools home."},
		],
		patrols = [
			{at = 20.3, kind = DRONE, route = [&"lake", &"bog", &"mast", &"ridge"], alt = 19.0},
			{at = 22.5, kind = DRONE, route = [&"ridge", &"stand", &"cabin", &"lake"], alt = 19.0, until = 28.0},
			{at = 21.2, kind = HUNTER, route = [&"mast", &"bog", &"ridge"], until = 28.5},
		],
		things = [
			{id = &"feeder_1", site = &"mast", what = &"strip", off = Vector3(1.1, 0, -1.6), turn = 0.0},
			{id = &"feeder_2", site = &"mast", what = &"strip", off = Vector3(-1.9, 0, -1.1), turn = 1.9},
			{id = &"feeder_3", site = &"mast", what = &"strip", off = Vector3(0.6, 0, 2.3), turn = 3.4},
		],
		loot = [{kind = &"shard", site = &"mast", off = Vector3(3.2, 0.1, 1.4), n = 1}, {kind = &"wood", site = &"stand", off = Vector3(1, 0.1, 1), n = 2}],
		extras = [{id = &"stakes", type = &"bring", kind = &"wood", goal = 2, site = &"stand", label = "Pine stakes", text = "Two dry stakes lie under the old moose stand in the spruces. Six bolts, with shards."}],
	},
	{
		name = "Mökki", gloss = "the cabin",
		weather = {temperature = -11.0, snowfall = 0.9, wind = 0.35, fog = 0.5, cloud = 1.0, moon = 0.4},
		brief = "Go to Eino's cabin on the lake shore, north-west. Fetch the map, the tools and dry mittens. In this snow you will not hear them coming.",
		tasks = [
			{id = &"cabin", type = &"reach", site = &"cabin", radius = 9.0, label = "Eino's cabin", text = "Walk to Eino's cabin on the lake shore, north-west."},
			{id = &"map", type = &"take", site = &"cabin", what = &"map", goal = 1, label = "Map and tools", text = "Open the box in the far left corner. The map and the tools are in it."},
			{id = &"wool", type = &"bring", kind = &"wool", goal = 1, site = &"dugout", from = &"cabin", label = "Mittens", text = "Take the dry mittens from the table by the wall. Carry them home."},
		],
		patrols = [
			{at = 20.6, kind = HUNTER, route = [&"cabin", &"lake", &"stand", &"bog"]},
			{at = 22.8, kind = HUNTER, route = [&"ridge", &"stand", &"cabin"], until = 29.0},
			{at = 24.5, kind = DRONE, route = [&"lake", &"cabin", &"ridge"], alt = 15.0},
		],
		things = [{id = &"mapbox", site = &"cabin", what = &"map", off = Vector3(1.6, 0, 1.65), turn = PI}],
		loot = [
			{kind = &"wool", site = &"cabin", off = Vector3(-1.85, 0.80, 0.45), n = 1}, {kind = &"shard", site = &"cabin", off = Vector3(-1.6, 0.2, 1.65), n = 2},
			{kind = &"wood", site = &"cabin", off = Vector3(1.2, 0.2, -1.3), n = 3}, {kind = &"battery", site = &"cabin", off = Vector3(-1.85, 0.80, 0.05), n = 1},
		],
		extras = [{id = &"cells", type = &"bring", kind = &"battery", goal = 1, site = &"cabin", label = "Cell pack", text = "A cell pack lies on Eino's table. Two of them warm a bunk."}],
	},
	{
		name = "Latauspiha", gloss = "the charging yard",
		weather = {temperature = -20.0, snowfall = 0.0, wind = 0.1, fog = 0.08, cloud = 0.1, moon = 0.95},
		brief = "The drones charge in a yard to the north-east. One cabinet feeds them all. Break it and come back. It is guarded.",
		tasks = [
			{id = &"yard", type = &"reach", site = &"depot", radius = 22.0, label = "Charging yard", text = "Walk to the charging yard, north-east. Do not hurry the last hundred metres."},
			{id = &"power", type = &"break", site = &"depot", what = &"power", goal = 1, label = "Power cabinet", text = "Break the power cabinet at the edge of the yard."},
			{id = &"back", type = &"home", site = &"dugout", label = "Get home", text = "Go home by another way than you came. Shut the hatch."},
		],
		patrols = [
			{at = 20.0, kind = SENTRY, route = [&"depot"], off = Vector3(-5, 0, -6), sentry = true},
			{at = 20.0, kind = HUNTER, route = [&"depot"], ring = 26.0},
			{at = 20.0, kind = HUNTER, route = [&"depot"], off = Vector3(6, 0, 4), asleep = true},
			{at = 20.4, kind = DRONE, route = [&"depot", &"ridge", &"bog"], alt = 20.0, tag = &"yard"},
			{at = 22.0, kind = DRONE, route = [&"depot", &"stand", &"lake"], alt = 22.0, tag = &"yard"},
		],
		things = [{id = &"cabinet", site = &"depot", what = &"power", off = Vector3(4.6, 0, -4.4), turn = 0.7}],
		loot = [{kind = &"battery", site = &"depot", off = Vector3(5.4, 0.1, -3.4), n = 2}, {kind = &"ration", site = &"depot", off = Vector3(3.6, 0.1, -5.2), n = 1}],
		extras = [{id = &"ration", type = &"bring", kind = &"ration", goal = 1, site = &"depot", label = "Ration", text = "The yard has a box of rations. One is worth eight handfuls of berries."}],
	},
	{
		name = "Kireä pakkanen", gloss = "hard frost",
		weather = {temperature = -34.0, snowfall = 0.0, wind = 0.0, fog = 0.18, cloud = 0.0, moon = 1.0},
		brief = "Thirty-four below. No errand tonight, only the hours until four. The dugout is the warmest place there is. Go out for food, briefly, or not at all.",
		tasks = [{id = &"alive", type = &"survive", until = 28.0, label = "Stay alive", text = "Stay alive until 04:00. Then shut the hatch and sleep."}],
		scarce = 0.5,
		patrols = [
			{at = 20.2, kind = DRONE, route = [&"lake", &"stand", &"ridge", &"bog"], alt = 24.0},
			{at = 21.5, kind = DRONE, route = [&"mast", &"bog", &"cabin"], alt = 24.0},
			{at = 21.0, kind = HUNTER, route = [&"stand", &"ridge", &"bog", &"lake"]},
			{at = 25.0, kind = HUNTER, route = [&"dugout"], ring = 34.0, until = 27.5},
		],
		things = [], loot = [{kind = &"wood", site = &"stand", off = Vector3(-1.4, 0.1, 0.6), n = 2}],
		extras = [{id = &"meal", type = &"eat", goal = 165.0, label = "A meal", text = "Eat three handfuls. A hungry man cannot keep warm at this."}],
	},
	{
		name = "Ketju", gloss = "the line",
		weather = {temperature = -16.0, snowfall = 0.15, wind = 0.75, fog = 0.25, cloud = 0.7, moon = 0.55},
		brief = "After ten o'clock they walk in a line from the east, probing for roofs under the snow. Sit under the roof in silence, or draw them away from it.",
		tasks = [
			{id = &"sweep", type = &"sweep", site = &"dugout", label = "The line", text = "Be in the dugout by 22:00, hatch and slit shut, and keep still until the line has passed. Or let it see you, and lead it away from home."},
		],
		patrols = [
			{at = 20.2, kind = DRONE, route = [&"mast", &"dugout", &"lake"], alt = 21.0},
			{at = 22.2, kind = HUNTER, n = 5, line = true, route = [&"mast", &"dugout", &"cabin"], spacing = 9.0},
			{at = 27.0, kind = HUNTER, route = [&"ridge", &"stand", &"lake"]},
		],
		things = [], loot = [{kind = &"wood", site = &"bog", off = Vector3(1, 0.1, 1), n = 2}, {kind = &"shard", site = &"start", off = Vector3(1, 0.1, 1), n = 1}],
		extras = [{id = &"shards", type = &"bring", kind = &"shard", goal = 1, site = &"start", label = "Shards", text = "The rest of the coffee mug is in the drift where I lay the first night. It makes bolt heads."}],
	},
	{
		name = "Masto", gloss = "the uplink",
		weather = {temperature = -22.0, snowfall = 1.0, wind = 0.9, fog = 0.8, cloud = 1.0, moon = 0.6},
		turns = [
			{at = 23.0, weather = {temperature = -23.0, snowfall = 0.45, wind = 0.6, fog = 0.4, cloud = 0.6, moon = 0.8}, seconds = 90.0},
			{at = 25.5, weather = {temperature = -26.0, snowfall = 0.0, wind = 0.2, fog = 0.08, cloud = 0.1, moon = 1.0}, seconds = 90.0},
		],
		brief = "The uplink mast stands on the lake ice, due north, held up by three cables. Break the three anchors. The snowfall hides you until one o'clock. Be done by then.",
		tasks = [
			{id = &"ice", type = &"reach", site = &"uplink", radius = 45.0, label = "Uplink mast", text = "Walk north, out on the lake ice, to the uplink mast. Use the snowfall."},
			{id = &"cables", type = &"break", site = &"uplink", what = &"anchor", goal = 3, label = "Anchors", text = "Break the three cable anchors around the mast."},
			{id = &"walk", type = &"home", site = &"dugout", label = "Get home", text = "The mast is down. Walk home and shut the hatch."},
		],
		repeat = true,
		patrols = [
			{at = 20.0, kind = SENTRY, route = [&"uplink"], off = Vector3(7, 0, -7), sentry = true},
			{at = 20.0, kind = SENTRY, route = [&"uplink"], off = Vector3(-7, 0, 7), sentry = true},
			{at = 20.3, kind = DRONE, route = [&"uplink", &"lake", &"cabin"], alt = 17.0},
			{at = 21.8, kind = HUNTER, route = [&"cabin", &"lake", &"stand"]},
			{at = 25.8, kind = DRONE, route = [&"uplink", &"ridge", &"mast"], alt = 24.0},
		],
		things = [
			{id = &"anchor_1", site = &"uplink", what = &"anchor", off = Vector3(0, 0, -16), turn = 0.0},
			{id = &"anchor_2", site = &"uplink", what = &"anchor", off = Vector3(13.86, 0, 8), turn = -2.094},
			{id = &"anchor_3", site = &"uplink", what = &"anchor", off = Vector3(-13.86, 0, 8), turn = 2.094},
		],
		loot = [{kind = &"ration", site = &"lake", off = Vector3(1, 0.1, 1), n = 1}],
		extras = [{id = &"ration", type = &"bring", kind = &"ration", goal = 1, site = &"lake", label = "Ration", text = "They have dropped a ration on the ice, short of the mast."}],
	},
]

## What the long winter draws from. Each entry becomes a night together with a drawn sky and patrols that grow.
const WINTER_TASKS: Array[Dictionary] = [
	{
		brief = "They have hung new cable on the relay mast in the east. It is still copper. Fetch two spools.",
		tasks = [{id = &"strip", type = &"take", site = &"mast", what = &"strip", goal = 2, label = "Spools", text = "Walk to the relay mast in the east. Pull two spools off the feeder."},
			{id = &"wire", type = &"bring", kind = &"wire", goal = 2, site = &"dugout", label = "Copper home", text = "Carry the two spools home."}],
		things = [{id = &"feeder_1", site = &"mast", what = &"strip", off = Vector3(1.1, 0, -1.6), turn = 0.0}, {id = &"feeder_2", site = &"mast", what = &"strip", off = Vector3(-1.9, 0, -1.1), turn = 1.9}],
	},
	{
		brief = "The charging yard in the north-east is lit again. Break the cabinet and come home.",
		tasks = [{id = &"power", type = &"break", site = &"depot", what = &"power", goal = 1, label = "Power cabinet", text = "Walk to the charging yard, north-east. Break the power cabinet."},
			{id = &"back", type = &"home", site = &"dugout", label = "Get home", text = "Go home. Shut the hatch."}],
		things = [{id = &"cabinet", site = &"depot", what = &"power", off = Vector3(4.6, 0, -4.4), turn = 0.7}],
	},
	{
		brief = "The tin is empty. Tonight is for food and nothing else.",
		tasks = [{id = &"eat", type = &"eat", goal = 500.0, label = "Eat", text = "Find five hundred kilocalories under the snow. Eat them."}], things = [],
	},
	{
		brief = "The cells are losing charge. Fetch one pack from the charging yard in the north-east.",
		tasks = [{id = &"cell", type = &"bring", kind = &"battery", goal = 1, site = &"dugout", from = &"depot", label = "Cell pack", text = "Take a cell pack from the charging yard, or from a wreck. Carry it home."}], things = [],
		loot = [{kind = &"battery", site = &"depot", off = Vector3(5.4, 0.1, -3.4), n = 1}],
	},
	{
		brief = "There are too many of them tonight. Keep out of sight until four.",
		tasks = [{id = &"alive", type = &"survive", until = 28.0, label = "Stay alive", text = "Stay alive until 04:00. Then shut the hatch and sleep."}], things = [],
	},
	{
		brief = "They walk the line again tonight, from the east, after ten o'clock.",
		tasks = [{id = &"sweep", type = &"sweep", site = &"dugout", label = "The line", text = "Be in the dugout by 22:00, hatch and slit shut, and keep still until the line has passed. Or lead it away from home."}], things = [], sweep = true,
	},
]
const WINTER_FINDS := {&"wood": ["Pine stake", "There is a dry stake"], &"shard": ["Shards", "There are shards for bolt heads"],
	&"battery": ["Cell pack", "A unit has shed a cell pack"], &"ration": ["Ration", "There is a ration"]}
const WINTER_PLACES := {&"stand": "at the old moose stand", &"bog": "at the bog in the west", &"cabin": "in Eino's cabin", &"lake": "on the lake ice"}
const WALKS: Array[Array] = [
	[&"ridge", &"stand", &"lake"], [&"mast", &"bog", &"ridge"], [&"cabin", &"lake", &"stand", &"bog"], [&"bog", &"stand", &"mast"],
	[&"depot", &"ridge", &"stand"], [&"lake", &"cabin", &"stand"],
]


## Night n of the campaign. Pure: the same n and seed always give the same night.
static func get_night(n: int, winter_seed := 0) -> Dictionary:
	n = maxi(n, 1)
	var d: Dictionary = TABLE[n].duplicate(true) if n <= STORY else _winter(n, winter_seed)
	d.night = n
	return d


static func _errand(n: int, winter_seed: int) -> int:
	# Walk a shuffled deck, so that no errand comes twice before the others have been.
	var rng := RandomNumberGenerator.new()
	var k := n - STORY - 1
	var size := WINTER_TASKS.size()
	rng.seed = hash([winter_seed, k / size])
	var deck := range(size)
	for i in range(size - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	return deck[k % size]


static func _winter(n: int, winter_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([winter_seed, n, &"night"])
	var k := n - STORY
	var d: Dictionary = WINTER_TASKS[_errand(n, winter_seed)].duplicate(true)
	d.name = "Talvi"
	d.gloss = "winter, night %d" % n
	var cloud := rng.randf()
	var snow := maxf(0.0, rng.randf_range(-0.5, 1.0)) * smoothstep(0.3, 0.7, cloud)
	d.weather = {
		temperature = roundf(lerpf(rng.randf_range(-36.0, -22.0), rng.randf_range(-16.0, -7.0), cloud)),
		snowfall = snow, wind = pow(rng.randf(), 1.6) * 0.9,
		fog = rng.randf_range(0.05, 0.35) + snow * 0.3, cloud = cloud, moon = 0.55 + 0.45 * absf(sin(n * 0.21)),
	}
	# Something is always lying somewhere, and he has heard of it.
	var what: StringName = [&"wood", &"shard", &"battery", &"ration"][rng.randi_range(0, 3)]
	var where: StringName = [&"stand", &"bog", &"cabin", &"lake"][rng.randi_range(0, 3)]
	d.loot = d.get("loot", []) + [{kind = what, site = where, off = Vector3(1, 0.1, 1), n = 1}]
	d.extras = [{id = &"find", type = &"bring", kind = what, goal = 1, site = where, label = WINTER_FINDS[what][0], text = "%s, %s." % [WINTER_FINDS[what][1], WINTER_PLACES[where]]}]
	# Two walkers and a drone at first; one more of either about every third night, to a ceiling the frame allows.
	var hunters := mini(2 + k / 3, 5)
	var drones := mini(1 + (k + 1) / 3, 4)
	d.patrols = []
	if d.get("sweep", false):
		d.patrols.append({at = 22.2, kind = HUNTER, n = mini(4 + k / 4, 6), line = true, route = [&"mast", &"dugout", &"cabin"], spacing = 9.0})
		hunters = 1
	for i in hunters:
		var walk: Array = WALKS[rng.randi_range(0, WALKS.size() - 1)].duplicate()
		if rng.randf() < 0.5:
			walk.reverse()
		d.patrols.append({at = 20.2 + i * rng.randf_range(0.6, 1.3), kind = HUNTER, route = walk})
	for i in drones:
		d.patrols.append({at = 20.1 + i * rng.randf_range(0.5, 1.4), kind = DRONE, route = WALKS[rng.randi_range(0, WALKS.size() - 1)].duplicate(), alt = rng.randf_range(16.0, 24.0)})
	return d


## What a night asks of a body, for the ledger: an average night of walking at that cold.
static func needed_kcal(n: int, winter_seed := 0) -> float:
	var t: float = get_night(n, winter_seed).weather.temperature
	return roundf((900.0 + maxf(0.0, -t - 14.0) * 14.0) * float(Defs.difficulty().hunger))
