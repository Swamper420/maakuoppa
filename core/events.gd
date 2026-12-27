extends Node
## Autoload "Events": signal bus. Facts that happened, for whoever cares (audio, captions, haptics, machines,
## campaign). Emit once, from the module that owns the fact. Never use it to ask for something.

# ---- sound that machines can hear. radius: metres at which it is just audible on a still night.
signal noise(pos: Vector3, radius: float, source: StringName)   # source: "step|dig|twang|clang|voice|hatch|branch|machine|teeth"

# ---- player
signal footstep(pos: Vector3, surface: StringName, strength: float, stance: int, foot: int)  # surface: "snow|crust|ice|wood|rock|moss"
signal crawled(pos: Vector3, dir: Vector3)                       # every 0.3 m on the belly
signal snow_dug(pos: Vector3, hand: int, depth: float, amount: float)  # one stroke of a hand
signal forage_found(kind: StringName, pos: Vector3)              # berries or moss uncovered
signal ate(kind: StringName, kcal: float)
signal breath(phase: StringName, effort: float, pos: Vector3, muffled: float)  # phase "in|out", muffled 1 through the twig
signal stance_changed(stance: int)
signal buried_changed(amount: float)                              # 0 exposed .. 1 under the snow
signal shivered(amount: float)                                    # warming up by shaking, 0..1 per beat
signal frostbite(part: StringName, stage: int)                    # part: "toes_l|toes_r|fingers_l|fingers_r|nose", stage 1..3
signal player_hurt(amount: float, kind: StringName, from: Vector3) # kind: "cold|shock|blow|snap"
signal player_down(reason: StringName)                            # "cold|captured|blow"
signal hand_contact(hand: int, surface: StringName, speed: float, pos: Vector3)
signal item_grabbed(item: Node3D, hand: int)
signal item_dropped(item: Node3D, hand: int)
signal item_stowed(item: Node3D, slot: StringName)                # "hip|back|quiver|pocket"

# ---- arms
signal bow_strain(amount: float, pos: Vector3)                    # while drawing, 0..1.1, throttled to about 15 Hz
signal bow_latched(pos: Vector3)
signal bow_dry_fire(pos: Vector3)
signal bow_snapped(pos: Vector3)
signal bolt_seated(pos: Vector3)
signal bolt_fired(bolt: Dictionary)                               # {id, pos, vel, head}
signal bolt_impact(info: Dictionary)                              # {id, pos, normal, vel, surface: "snow|wood|rock|ice|metal|armor|cable|glass", stuck: bool, broke: bool}
signal skillet_hit(info: Dictionary)                              # {pos, normal, speed, surface, machine: Node or null, zone}

# ---- machines
signal machine_state(machine: Node3D, state: StringName, previous: StringName)  # see ARCHITECTURE
signal machine_step(machine: Node3D, pos: Vector3, weight: float)
signal machine_spoke(machine: Node3D, line: StringName, text: String, seconds: float)
signal machine_hit(machine: Node3D, info: Dictionary)             # {zone, damage, pos, dir, crippling: bool, by: "bolt|skillet"}
signal machine_down(machine: Node3D, seconds: float)              # until it reboots
signal machine_rebooted(machine: Node3D)
signal machine_destroyed(machine: Node3D)
signal machine_salvaged(machine: Node3D, kind: StringName)
signal lidar_sweep(machine: Node3D, on: bool)
signal spotlight(machine: Node3D, on: bool)
signal detection(level: float, machine: Node3D)                   # highest suspicion of any machine, 0..1, on change
signal alert_changed(level: int)                                  # sector alert 0 quiet .. 3 hunt

# ---- camp and campaign
signal hatch(open: bool, pos: Vector3)
signal shutter(open: bool, pos: Vector3)
signal entered_dugout()
signal left_dugout()
signal upgrade_installed(id: StringName)
signal night_started(night: int)
signal night_over(night: int, result: Dictionary)                 # {survived, reason, eaten_kcal, machines, distance, digs, ...}
signal objective_changed(objective: Dictionary)                   # Camp.objective(); done = true for the one just finished, extra = true for one of the optional finds
signal wrist_read()                                               # he has looked at the watch long enough to read it
signal clock_struck(hour: int)

# ---- presentation
signal caption(text: String, speaker: StringName, seconds: float) # speaker: "directorate|pekka|note|sound"
signal prompt(text: String, seconds: float)                       # only when aid/prompts allows it; empty text clears
signal ui_sound(kind: StringName)                                 # "hover|click|back|slider|page|write"
signal fade(to_black: float, seconds: float)
