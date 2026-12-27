extends "res://player/test/base.gd"
## The numbers of body.gd against the design. Pure, no scene.

const Body := preload("res://player/body.gd")


func go(b: RefCounted, seconds: float, e: Dictionary) -> int:
	var t := 0.0; var n := 0
	while t < seconds: n += b.step(0.1, e).size(); t += 0.1
	return n


func e(over := {}) -> Dictionary:
	var d := {air = -14.0, wind = 0.5, effort = 0.0, stance = 0, depth = 0.5, buried = 0.0, shelter = 0.0, shiver = 0.0, cold = 1.0, hunger = 1.0}
	d.merge(over, true); return d


## A night of a careful man: walks, waits, digs, lies buried twice, a sprint, some time at home.
func night(air: float, over := {}, meals := 5) -> RefCounted:
	var b := Body.new(); var low := 40.0
	for k in 7:      # 120 s each
		go(b, 48, e({air = air, effort = 0.42}.merged(over)))
		go(b, 20, e({air = air, stance = 1}.merged(over)))
		go(b, 22, e({air = air, effort = 0.5, stance = 1}.merged(over)))
		for q in 5: b.wet(0.8)
		if k < meals: b.eat(55); b.eat(25)
		if k in [2, 5]: go(b, 30, e({air = air, stance = 2, buried = 1.0}.merged(over)))
		elif k == 4: go(b, 12, e({air = air, effort = 1.0}.merged(over))); go(b, 18, e({air = air, stance = 1}.merged(over)))
		elif k == 6: go(b, 30, e({air = air, in_dugout = true, shelter = 1.0}.merged(over)))
		else: go(b, 30, e({air = air, effort = 0.3}.merged(over)))
		low = minf(low, b.core)
	print("    night at %d: core %.2f low %.2f, %d kcal used, wet %.2f ice %.2f frost %s chill %s" % [air, b.core, low, b.spent, b.wet_hands, b.ice_hands, b.frost.values(), b.chill.values().map(func(x): return snappedf(x, 0.01))])
	return b


func run() -> void:
	var b := Body.new()
	go(b, 5, e()); near(b.signature(0, 0, false), 0.35, 0.45, "standing still")
	go(b, 120, e({stance = 2})); near(b.signature(2, 0, false), 0.30, 0.40, "lying still in the open")
	b = Body.new(); go(b, 60, e({effort = 0.44})); near(b.signature(0, 0, false), 0.55, 0.67, "walking")
	b = Body.new(); go(b, 40, e({effort = 1.0})); near(b.signature(0, 0, false), 0.93, 1.0, "running"); near(b.sweat, 0.4, 0.9, "sweat after 40 s")
	go(b, 60, e({stance = 2})); near(b.signature(2, 0, false), 0.32, 0.46, "a minute after the run")
	b = Body.new(); go(b, 60, e({stance = 2, buried = 1.0})); near(b.signature(2, 1, true), 0.0, 0.08, "buried, twig, calm"); near(b.signature(2, 1, false), 0.12, 0.2, "buried without the twig")
	b = Body.new(); go(b, 30, e({effort = 1.0})); near(b.signature(2, 1, true), 0.06, 0.14, "buried straight after a run")

	b = Body.new(); go(b, 30, e({stance = 2, buried = 1.0})); near(36.9 - b.core, 0.0, 0.2, "loss in the first 30 s under the snow")
	go(b, 60, e({stance = 2, buried = 1.0})); var c: float = b.core
	go(b, 100, e({stance = 2, buried = 1.0})); near(c - b.core, 0.8, 1.2, "C per 100 s buried at -14")
	b = Body.new(); go(b, 60, e({air = -34.0, stance = 2, buried = 1.0})); c = b.core; go(b, 100, e({air = -34.0, stance = 2, buried = 1.0})); near(c - b.core, 2.0, 3.6, "C per 100 s buried at -34")
	b = Body.new(); go(b, 100, e()); near(36.9 - b.core, 0.2, 0.6, "standing about for 100 s at -14")
	b = Body.new(); b.core = 35.0; go(b, 100, e({shiver = 1.0})); near(b.core - 35.0, 0.3, 0.9, "shivering on purpose for 100 s")
	b = Body.new(); b.core = 34.5; go(b, 180, e({shelter = 1.0})); near(b.core - 34.5, 0.5, 1.1, "three minutes at home")
	b = Body.new(); b.core = 34.5; b.warm(40, 180); go(b, 180, e({shelter = 1.0})); near(b.core - 34.5, 1.0, 2.0, "three minutes at home with the bed-warmer")
	b = Body.new(); b.core = 35.0; var w := Body.new(); w.core = 35.0; b.eat(420); go(b, 200, e({effort = 0.4})); go(w, 200, e({effort = 0.4})); near(b.core - w.core, 0.35, 0.65, "what a ration adds")

	b = night(-14.0); near(b.core, 34.9, 36.4, "careful night at -14"); near(b.spent, 750, 1050, "kcal in a night"); ok(b.conscious(), "alive at dawn"); near(b.frost[&"fingers_r"], 0, 0, "no frostbite when careful")
	b = night(-34.0); near(b.core, 30.0, 33.6, "the same night at -34"); ok(b.frost[&"toes_r"] + b.frost[&"fingers_r"] >= 1, "-34 takes something")
	b = night(-20.0); near(b.core, 33.5, 35.8, "the same night at -20")
	b = night(-14.0, {cold = 0.65, hunger = 0.7}); near(b.core, 35.3, 37.0, "mild")
	b = night(-14.0, {cold = 1.5, hunger = 1.5}); near(b.core, 33.0, 35.6, "fimbul")
	b = Body.new(); b.mittens = false; var t := 0
	while b.frost[&"fingers_l"] == 0 and t < 2000: go(b, 1, e({air = -34.0})); t += 1
	near(t, 90, 260, "seconds until bare fingers freeze at -34")
	b = Body.new(); b.wet_hands = 1.0; go(b, 200, e()); near(b.ice_hands, 0.7, 1.0, "wet mittens freeze stiff"); near(b.clumsy(), 0.35, 0.8, "and make him clumsy")
	b = Body.new(); b.energy = 0.0; go(b, 300, e({effort = 0.44})); w = Body.new(); go(w, 300, e({effort = 0.44})); ok(b.core < w.core - 0.3, "starving is colder"); near(b.pace(), 0.6, 0.85, "and slower")
	b = Body.new(); b.core = 33.0; var d := 0
	while b.conscious() and d < 3000: go(b, 1, e({stance = 2, buried = 1.0, air = -20.0})); d += 1
	near(d, 100, 400, "seconds from 33 C to sleep in the snow at -20")
	var s := Body.new(); s.frost[&"nose"] = 2; s.core = 34.0; var k := Body.new(); k.load_state(JSON.parse_string(JSON.stringify(s.save_state()))); ok(k.frost == s.frost and is_equal_approx(k.core, 34.0), "survives JSON")
