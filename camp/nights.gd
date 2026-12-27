extends RefCounted
## The campaign as data. Hours run 20.0 .. 30.0 (06:00). Places are sites of the map; `off` is metres in the site's own frame.
##
## tasks    done in order. type: eat {goal kcal} | reach {site, radius} | bring {kind, goal} home | break {site, what, goal}
##          | take {site, what, goal} | home (inside, shut) | survive {until} | sweep | shot | wreck. Lying down is implied at the end.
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
		brief = "Find food. Get home.",
		start = &"start", script = &"first",
		tasks = [
			{id = &"eat", type = &"eat", goal = 110.0, text = "Dig down to the berries. Eat."},
			{id = &"home", type = &"home", site = &"dugout", text = "Get home. Shut the hatch."},
			{id = &"shot", type = &"shot", site = &"dugout", text = "Open the slit. Cut the cable behind its right knee."},
			{id = &"wreck", type = &"wreck", site = &"dugout", text = "Strike the head three times with the skillet before it gets up."},
			{id = &"wire", type = &"bring", kind = &"wire", goal = 1, site = &"dugout", text = "Take its copper. Bring it in."},
		],
		patrols = [], things = [],
		loot = [{kind = &"wood", site = &"dugout", off = Vector3(-3.4, 0.1, 5.4), n = 1}],
	},
	{
		name = "Kupari", gloss = "copper",
		weather = {temperature = -18.0, snowfall = 0.25, wind = 0.15, fog = 0.2, cloud = 0.6, moon = 0.6},
		brief = "There is a dead relay mast in the east. Strip three spools of copper from the feeder and carry them home.",
		tasks = [
			{id = &"mast", type = &"reach", site = &"mast", radius = 16.0, text = "Go to the relay mast in the east."},
			{id = &"strip", type = &"take", site = &"mast", what = &"strip", goal = 3, text = "Point and tap the trigger at each of the three spools."},
			{id = &"wire", type = &"bring", kind = &"wire", goal = 3, site = &"dugout", text = "Bring the copper home."},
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
	},
	{
		name = "Mökki", gloss = "the cabin",
		weather = {temperature = -11.0, snowfall = 0.9, wind = 0.35, fog = 0.5, cloud = 1.0, moon = 0.4},
		brief = "The cabin on the lake shore. Dry mittens, if nobody has been. The map. Whatever tools are left.",
		tasks = [
			{id = &"cabin", type = &"reach", site = &"cabin", radius = 9.0, text = "Go to the cabin on the lake shore."},
			{id = &"map", type = &"take", site = &"cabin", what = &"map", goal = 1, text = "The map and the tools are in the box by the wall."},
			{id = &"wool", type = &"bring", kind = &"wool", goal = 1, site = &"dugout", text = "Bring the dry mittens home."},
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
	},
	{
		name = "Latauspiha", gloss = "the charging yard",
		weather = {temperature = -20.0, snowfall = 0.0, wind = 0.1, fog = 0.08, cloud = 0.1, moon = 0.95},
		brief = "The drones charge in a yard. One cabinet feeds the cradles. Break it. Come back.",
		tasks = [
			{id = &"yard", type = &"reach", site = &"depot", radius = 22.0, text = "Go to the charging yard. Do not hurry the last hundred metres."},
			{id = &"power", type = &"break", site = &"depot", what = &"power", goal = 1, text = "Cut the feed at the cabinet. Tap the trigger three times or use a weapon."},
			{id = &"back", type = &"home", site = &"dugout", text = "Go home by another way."},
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
	},
	{
		name = "Kireä pakkanen", gloss = "hard frost",
		weather = {temperature = -34.0, snowfall = 0.0, wind = 0.0, fog = 0.18, cloud = 0.0, moon = 1.0},
		brief = "Thirty-four below. Nothing is asked of you tonight. Be alive at six.",
		tasks = [{id = &"alive", type = &"survive", until = 28.0, text = "Stay alive until four. Then sleep."}],
		scarce = 0.5,
		patrols = [
			{at = 20.2, kind = DRONE, route = [&"lake", &"stand", &"ridge", &"bog"], alt = 24.0},
			{at = 21.5, kind = DRONE, route = [&"mast", &"bog", &"cabin"], alt = 24.0},
			{at = 21.0, kind = HUNTER, route = [&"stand", &"ridge", &"bog", &"lake"]},
			{at = 25.0, kind = HUNTER, route = [&"dugout"], ring = 34.0, until = 27.5},
		],
		things = [], loot = [{kind = &"wood", site = &"stand", off = Vector3(-1.4, 0.1, 0.6), n = 2}],
	},
	{
		name = "Ketju", gloss = "the line",
		weather = {temperature = -16.0, snowfall = 0.15, wind = 0.75, fog = 0.25, cloud = 0.7, moon = 0.55},
		brief = "They walk in a line tonight, with probes. They know roughly where. Lead them off, or lie still under them.",
		tasks = [
			{id = &"sweep", type = &"sweep", site = &"dugout", text = "The line comes from the east after ten. Lead it away, or be under the roof, shut and still."},
		],
		patrols = [
			{at = 20.2, kind = DRONE, route = [&"mast", &"dugout", &"lake"], alt = 21.0},
			{at = 22.2, kind = HUNTER, n = 5, line = true, route = [&"mast", &"dugout", &"cabin"], spacing = 9.0},
			{at = 27.0, kind = HUNTER, route = [&"ridge", &"stand", &"lake"]},
		],
		things = [], loot = [{kind = &"wood", site = &"bog", off = Vector3(1, 0.1, 1), n = 2}, {kind = &"shard", site = &"start", off = Vector3(1, 0.1, 1), n = 1}],
	},
	{
		name = "Masto", gloss = "the uplink",
		weather = {temperature = -22.0, snowfall = 1.0, wind = 0.9, fog = 0.8, cloud = 1.0, moon = 0.6},
		turns = [
			{at = 23.0, weather = {temperature = -23.0, snowfall = 0.45, wind = 0.6, fog = 0.4, cloud = 0.6, moon = 0.8}, seconds = 90.0},
			{at = 25.5, weather = {temperature = -26.0, snowfall = 0.0, wind = 0.2, fog = 0.08, cloud = 0.1, moon = 1.0}, seconds = 90.0},
		],
		brief = "The mast on the ice stands on three cables. The snow will lift after one o'clock. Be done before it does.",
		tasks = [
			{id = &"ice", type = &"reach", site = &"uplink", radius = 45.0, text = "Go out on the ice. Use the snowfall."},
			{id = &"cables", type = &"break", site = &"uplink", what = &"anchor", goal = 3, text = "Break all three anchors. Tap the trigger three times at each or use a weapon."},
			{id = &"walk", type = &"home", site = &"dugout", text = "Walk home."},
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
	},
]

## What the long winter draws from. Each entry becomes a night together with a drawn sky and patrols that grow.
const WINTER_TASKS: Array[Dictionary] = [
	{
		brief = "They have hung new cable on the old mast. It is still copper.",
		tasks = [{id = &"strip", type = &"take", site = &"mast", what = &"strip", goal = 2, text = "Strip two spools at the relay mast."},
			{id = &"wire", type = &"bring", kind = &"wire", goal = 2, site = &"dugout", text = "Bring the copper home."}],
		things = [{id = &"feeder_1", site = &"mast", what = &"strip", off = Vector3(1.1, 0, -1.6), turn = 0.0}, {id = &"feeder_2", site = &"mast", what = &"strip", off = Vector3(-1.9, 0, -1.1), turn = 1.9}],
	},
	{
		brief = "The yard is charging again.",
		tasks = [{id = &"power", type = &"break", site = &"depot", what = &"power", goal = 1, text = "Cut the feed at the charging yard."},
			{id = &"back", type = &"home", site = &"dugout", text = "Go home."}],
		things = [{id = &"cabinet", site = &"depot", what = &"power", off = Vector3(4.6, 0, -4.4), turn = 0.7}],
	},
	{
		brief = "The tin is empty.",
		tasks = [{id = &"eat", type = &"eat", goal = 500.0, text = "Find five hundred kilocalories. Eat them."}], things = [],
	},
	{
		brief = "The cells are losing charge. One fresh pack is enough.",
		tasks = [{id = &"cell", type = &"bring", kind = &"battery", goal = 1, site = &"dugout", text = "Bring home one cell pack."}], things = [],
	},
	{
		brief = "Too many of them. Stay under until they thin out.",
		tasks = [{id = &"alive", type = &"survive", until = 28.0, text = "Stay alive until four. Then sleep."}], things = [],
	},
	{
		brief = "They are walking the line again.",
		tasks = [{id = &"sweep", type = &"sweep", site = &"dugout", text = "The line comes after ten. Lead it away, or be under the roof."}], things = [], sweep = true,
	},
]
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
	d.loot = [{kind = [&"wood", &"shard", &"battery", &"ration"][rng.randi_range(0, 3)], site = [&"stand", &"bog", &"cabin", &"lake"][rng.randi_range(0, 3)], off = Vector3(1, 0.1, 1), n = 1}]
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
