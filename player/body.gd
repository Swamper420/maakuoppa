extends RefCounted
## Pekka's body as numbers. Pure: no nodes, no globals, everything it needs comes in through step(). Time is the
## player's real seconds; a night is about 840 of them.
##
## Core temperature: heat made (at rest, by work, by shivering, by food) against heat lost (air, wind, snow, wet
## clothes). Rates are in degrees per second at the reference of -14 C.

const PARTS: Array[StringName] = [&"toes_l", &"toes_r", &"fingers_l", &"fingers_r", &"nose"]
const REST := 0.0045            # heat made lying still
const WORK := 0.0102            # more at full exertion
const SHIVER := 0.0088
const LOSS := 0.0082            # standing still at -14, dry, no wind
const NORMAL := 37.0
const OUT := 30.0               # unconscious

var core := 36.9
var energy := 1800.0            # kcal
var sweat := 0.0
var wet_hands := 0.0
var ice_hands := 0.0            # the wet part that has frozen stiff
var exertion := 0.0             # what the muscles do now
var glow := 0.0                 # how warm that has made the surface; fades over about a minute
var contact := 0.0              # how far the snow has got through the coat; the grace period
var trauma := 0.0               # blows and shocks, 1 is unconscious
var shiver := 0.0               # deliberate and involuntary, 0..1
var mittens := true
var lining := 0.0               # better mittens, 0..1
var frost := {&"toes_l": 1, &"toes_r": 0, &"fingers_l": 0, &"fingers_r": 0, &"nose": 0}   # the left little toe is gone
var chill := {&"toes_l": 0.0, &"toes_r": 0.0, &"fingers_l": 0.0, &"fingers_r": 0.0, &"nose": 0.0}   # towards the next stage
var spent := 0.0                # kcal used since reset, for the tally
var rate := 0.0                 # last change of core, degrees per second

var _food := 0.0                # degrees still to come from the last meals
var _warm_w := 0.0
var _warm_t := 0.0


## A new night: rested, dry, the frostbite stays.
func rest() -> void:
	core = 36.9; sweat = 0.0; wet_hands = 0.0; ice_hands = 0.0; exertion = 0.0; glow = 0.0; contact = 0.0
	trauma = 0.0; shiver = 0.0; _food = 0.0; _warm_w = 0.0; _warm_t = 0.0; spent = 0.0
	for p in PARTS: chill[p] = 0.0


## e: air (C), wind (m/s), effort 0..1, stance, depth (snow at his feet, m), buried 0..1, shelter 0..1 (dugout, 1 = shut),
## shiver 0..1 (deliberate), cold and hunger (difficulty). Returns the parts that froze in this step.
func step(dt: float, e: Dictionary) -> Array[StringName]:
	var air: float = e.get("air", -14.0); var effort: float = clampf(e.get("effort", 0.0), 0.0, 1.0)
	var buried: float = e.get("buried", 0.0); var shelter: float = e.get("shelter", 0.0); var lie: bool = e.get("stance", 0) == 2
	var wind: float = e.get("wind", 0.0) * (1.0 - buried) * (1.0 - shelter)
	var own := smoothstep(35.6, 34.0, core) * smoothstep(30.5, 32.5, core) * 0.35
	shiver = maxf(e.get("shiver", 0.0), own)
	exertion += (effort - exertion) * (1.0 - exp(-dt / (2.5 if effort > exertion else 5.0)))
	var heat := maxf(exertion, shiver * 0.5)
	glow += (heat - glow) * (1.0 - exp(-dt / (9.0 if heat > glow else 24.0)))
	sweat = clampf(sweat + (maxf(exertion - 0.5, 0.0) / 28.0 - (0.012 if shelter > 0.3 else 0.006)) * dt, 0.0, 1.0)
	# lying in snow: the cold needs a while to come through the coat, and the coat a while to warm again
	var touch := maxf(buried, 0.45 if lie and shelter < 0.3 else 0.0)
	contact = move_toward(contact, touch, dt / (45.0 if touch > contact else 25.0))

	var fed := lerpf(0.45, 1.0, smoothstep(0.0, 700.0, energy)) * lerpf(0.6, 1.0, smoothstep(30.0, 33.0, core))
	var made := (REST + WORK * pow(exertion, 1.2) + SHIVER * shiver) * fed
	var bite := minf(_food, _food * dt / 80.0); _food -= bite
	if _warm_t > 0.0:
		_warm_t -= dt; made += _warm_w * 0.00011
	var out := lerpf(air, maxf(air, 1.0), shelter)
	var lost := LOSS * severity(out) * (1.0 + 1.05 * contact) * (1.0 + 0.11 * wind) * (1.0 + 0.7 * sweat) * (1.0 + 0.10 * exertion)
	lost *= lerpf(1.0, 0.42, shelter)
	rate = made - lost
	if rate < 0.0: rate *= float(e.get("cold", 1.0))
	else: rate *= clampf((NORMAL + 0.3 - core) / 0.7, 0.0, 1.0)     # the skin opens before he overheats
	core = clampf(core + rate * dt + bite, 26.0, 37.4)

	var burn := (0.52 + 1.45 * exertion + 1.0 * shiver) * float(e.get("hunger", 1.0)) * dt
	energy = maxf(energy - burn, 0.0); spent += burn
	trauma = maxf(trauma - dt / 90.0, 0.0)
	_dry(dt, air, shelter)
	return _freeze(dt, out, wind, shelter, buried, float(e.get("depth", 0.4)), float(e.get("cold", 1.0)))


## How hard the cold bites, 1 at -14.
static func severity(air: float) -> float:
	return pow(maxf(33.0 - air, 1.0) / 47.0, 1.75)


func _dry(dt: float, air: float, shelter: float) -> void:
	if shelter > 0.3:
		ice_hands = maxf(ice_hands - dt / 40.0, 0.0); wet_hands = maxf(wet_hands - dt / 160.0, ice_hands)
	else:
		wet_hands = maxf(wet_hands - dt / 900.0 * (1.0 + 2.0 * exertion), 0.0)
		var goal := wet_hands * smoothstep(-3.0, -10.0, air) * (1.0 - 0.45 * exertion)
		ice_hands = move_toward(ice_hands, goal, dt / 100.0 * clampf(-air / 14.0, 0.2, 2.4))


## One stroke in the snow. amount about 0..1
func wet(amount: float) -> void:
	if mittens: wet_hands = minf(wet_hands + amount * 0.028 * (1.0 - 0.6 * lining), 1.0)
	else:
		for p: StringName in [&"fingers_l", &"fingers_r"]: chill[p] = minf(chill[p] + amount * 0.008, 0.98)


func dry_mittens() -> void:
	mittens = true; wet_hands = 0.0; ice_hands = 0.0


func _freeze(dt: float, air: float, wind: float, shelter: float, buried: float, depth: float, cold: float) -> Array[StringName]:
	var out: Array[StringName] = []
	var bite := pow(clampf((-air - 2.0) / 32.0, 0.0, 1.3), 1.3) * cold * (1.0 + maxf(36.5 - core, 0.0) * 0.30)
	for p in PARTS:
		var x := 0.0
		match p:
			&"nose": x = (0.50 + wind * 0.10) * (1.0 - 0.45 * buried)
			&"toes_l", &"toes_r": x = 0.42 + 0.40 * clampf(depth, 0.0, 1.0) - 0.45 * glow
			_: x = (0.38 * (1.0 - 0.5 * lining) + 0.75 * wet_hands + 0.65 * ice_hands if mittens else 1.7) - 0.30 * glow
		x = maxf(x, 0.0) * bite * (1.0 - shelter)
		chill[p] = maxf(chill[p] + (x / 330.0 - (1.0 / 90.0 if shelter > 0.3 else 1.0 / 2400.0)) * dt, 0.0)
		if chill[p] >= 1.0 and frost[p] < 3:
			frost[p] += 1; chill[p] = 0.35; out.append(p)
		chill[p] = minf(chill[p], 1.0)
	return out


func eat(kcal: float) -> void:
	energy = minf(energy + kcal, 3200.0); _food += kcal * 0.0014


func warm(watts: float, seconds: float) -> void:
	_warm_w = watts; _warm_t = maxf(seconds, 0.0)


# ---------------------------------------------------------------- what it does to him
## 0 like the snow .. 1 a running man in the open.
func signature(stance: int, buried: float, twig: bool) -> float:
	var s: float = 0.36 + 0.54 * pow(glow, 1.05) + (0.05 if _warm_t > 0.0 else 0.0)
	s *= [1.0, 0.95, 0.88][stance] * lerpf(0.82, 1.0, smoothstep(32.0, 36.0, core))
	s *= 1.0 - 0.90 * smoothstep(0.0, 1.0, buried)
	var plume := (0.055 + 0.05 * exertion) * (0.0 if twig and buried > 0.4 else (0.8 if twig else 1.0)) * (1.0 + buried)
	return clampf(s + plume, 0.0, 1.0)


func tremble() -> float:
	return clampf(smoothstep(35.7, 33.5, core) + 0.35 * maxf(chill[&"fingers_r"], chill[&"fingers_l"]) + trauma * 0.5, 0.0, 1.0)


## Narrowed, dulled sight.
func dim() -> float: return smoothstep(34.3, 30.6, core)
func stumbling() -> float: return smoothstep(32.6, 31.2, core)
func conscious() -> bool: return core > OUT and trauma < 1.0


## 0 nimble .. 1 useless hands: slower spanning, heavier trigger, dull haptics.
func clumsy(hand := 1) -> float:
	var f: StringName = &"fingers_r" if hand == 1 else &"fingers_l"
	var c: float = 0.45 * ice_hands + 0.12 * wet_hands if mittens else 0.0
	return clampf(c + 0.35 * chill[f] + 0.13 * frost[f] + 0.35 * smoothstep(35.0, 32.0, core), 0.0, 1.0)


func pace() -> float:
	var toes: int = frost[&"toes_l"] + frost[&"toes_r"] - 1
	return lerpf(0.55, 1.0, smoothstep(31.5, 34.5, core)) * lerpf(0.75, 1.0, smoothstep(0.0, 350.0, energy)) * (1.0 - 0.035 * toes)


## Runs get shorter with hunger, cold, lost toes: below this he cannot sprint any more.
func wind_left() -> float:
	return clampf(1.0 - 0.8 * sweat - 0.5 * trauma, 0.0, 1.0) * lerpf(0.3, 1.0, smoothstep(0.0, 500.0, energy))


func save_state() -> Dictionary:
	return {core = core, energy = energy, sweat = sweat, wet = wet_hands, ice = ice_hands, mittens = mittens, frost = frost.duplicate(), chill = chill.duplicate()}


func load_state(d: Dictionary) -> void:
	core = d.get("core", core); energy = d.get("energy", energy); sweat = d.get("sweat", 0.0)
	wet_hands = d.get("wet", 0.0); ice_hands = d.get("ice", 0.0); mittens = d.get("mittens", true)
	for p in PARTS:      # keys may come back from JSON as strings, numbers as floats
		frost[p] = int(d.get("frost", {}).get(p, d.get("frost", {}).get(String(p), frost[p])))
		chill[p] = float(d.get("chill", {}).get(p, d.get("chill", {}).get(String(p), 0.0)))
