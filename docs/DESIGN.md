# Maakuoppa: game design

A first-person VR survival game (OpenXR). Kainuu, northern Finland, the first winter after the Algorithmic
Directorate began its assimilation. You are Pekka, a moose hunter and one of the last unregistered people in the north. You
live in a covered dugout, a *maakuoppa*. You dig food out of the snow, stay cold enough not to be seen and warm enough not to
die, and take the machines apart for the copper in them.

The source text is absurd. **The game never is.** That is the whole tone:

* Nobody in the game knows that any of this is funny. No jokes, winks, memes, quips, exclamation marks or zany sounds. The
  Mättääjä-3000 is presented the way a museum presents a rifle. The skillet is a tool with mass.
* Everything works for a reason you could explain to an engineer: heat, snow, string tension, lidar, hydraulics.
* It should be tense, quiet, physical and exact. Long silence, then ninety seconds of terror. Every bolt matters.
* The nearest relatives are a survival simulator, a submarine film, and Finnish wartime photography. Not a shooting gallery.
* Finnish words are used as a Finn would use them, glossed once in the notebook.

## The one idea

**Cold is camouflage.** The machines see heat. A warm, well-fed, running man glows. A man who has lain in a drift for five
minutes, breathing through a birch twig, is part of the forest, and is also dying. Every decision in the game moves you along that line.

| You do | Core temperature | How visible you are |
| --- | --- | --- |
| Lie buried in snow | falls fast | almost nothing |
| Breathe through the twig | nothing | hides the breath plume |
| Walk, dig, run | rises, and you sweat, then lose heat faster | grows with effort, fades over about a minute |
| Eat | rises slowly for minutes | grows a little |
| Shiver on purpose (shake your arms) | rises | grows, and makes a small noise |
| Sit in the dugout with the hatch shut | recovers, faster with a battery bed-warmer | nothing from above, unless the hatch or shutter is open |

## The body

No bars on screen. You read yourself:

* **Core temperature** 37 °C down to 30 °C (unconscious). Below 35.5: hands tremble. Below 34: vision narrows, breath slows, sound
  dulls. Below 32: stumbling, then sleep, which is death.
* **Energy** in kcal. A night costs around 900. Hungry means less heat, slower spanning, shorter runs.
* **Extremities**: toes, fingers, nose freeze separately, faster when wet. Digging wets the mittens. Wet mittens freeze stiff:
  clumsier hands and less feeling in the haptics. Frostbite is permanent for the campaign: a lost toe is slower running, a bad
  finger is a heavier trigger. The left little toe is already gone when the game starts.
* **Breath** is visible, audible to machines within a few metres, and its plume is hot. The hollow birch twig held in the mouth
  while you are under the snow removes it.
* A capture is not a death: the unit pins you and says so. Break free once per night by striking its optics with the skillet or
  shooting it. The second time, the night ends.

## Snow

Snow is the main character: cover, larder, noise, and evidence.

* Waist-deep in drifts, thin under dense spruces, wind-packed crust on the lake.
* You leave tracks, and Hunter-Killers read them. Falling snow fills them in. Hard ice, rock and dense spruce floor take none.
* Dig with your own hands. In VR you claw: each stroke removes what your hand really moved. Under the right
  trees, near stumps and on pine heath there is *puolukka*, frozen like small rubies, and moss.
* Lie down and pull snow over yourself to be buried. It takes strokes too.

## The machines

* **Thermal drone** (*lämpökopteri*). Heard before it is seen. Flies lanes over the canopy, looks down with a thermal camera
  and a hard blue-white searchlight. It compares your heat with the snow around you, through whatever canopy is above.
  If it is unsure it returns and hovers. If it is sure it calls units and keeps the light on you. It can be shot down by a good
  bolt into a rotor or its gimbal; it falls, hard, and others come to see why.
* **Hunter-Killer** (*metsästäjä*). Two-metre biped, matte carbon fibre, red optics. Walks patrols and follows tracks. Sees with a lidar grid that
  sweeps in slow visible fans: it sees shape, not heat, so hide behind or beneath things and stay still. It hears. Its front and head are
  armoured. Behind the right knee an umbilical bundle of hydraulics and high-voltage cable flexes in the open.
  Cut it, and the unit goes down for about 25 seconds until it reroutes. In that time finish it with the skillet between the optics.
  Other honest weak points: the antenna (it can no longer call), the lidar dome (blind, then it searches by sound), the battery
  door on the back (small, instant).
* **Sweep line** (late nights): several units in line abreast with probes, looking for roofs under the snow.
* The Directorate's voice is calm, procedural and polite. That is what is frightening about it.
* The **sector alert** 0–3 rises when units stop reporting, when you are seen, and when wrecks are found; it sinks over quiet hours and
  over nights. Killing is therefore never free. Avoiding is always respectable play.

## The Mättääjä-3000

A crossbow from a snapped wooden ski, braided copper from a relay tower, and pine stakes tipped with coffee-mug shards.
It is slow, heavy, one shot, and it is enough.

* VR: hold the stock, take the string with the other hand, pull until the latch takes it. You feel the ski
  bend through both controllers, and it creaks louder the further it goes. Take a bolt from the quiver on your back, lay it in the
  groove, aim over the tip, squeeze. Hold it past full draw and the ski may split in your face.
* Bolts drop and drift. They stick in snow, wood and joints, and can be taken back if they did not break.
* **Salvage** (copper wire, cell packs, hydraulics, optics, carbon plate, antennas) goes to the bench in the dugout, where each upgrade is a visible part
  bolted onto the same weapon: second ski leaf, heavier copper string, hydraulic spanner, optic sight with a dim reticle, stock
  damping (quieter), carbon heads, cell heads that stun, a bigger quiver, a bed-warmer, a listening antenna for the dugout, new mitten linings.

## The maakuoppa

Home. A pit lined with birch trunks and frozen moss, a branch roof under half a metre of snow. A hatch, a firing slit under a dead juniper, a
bench, a bunk, a tin for berries, a thermometer, a notebook. No fire: they would see the plume. The bed-warmer is a stolen battery. When a unit
stands on the roof, snow falls on your hat through the logs. You must not breathe hard.

## A night

20:00 to 06:00, about fourteen minutes. Weather, temperature and patrols differ. One written task, usually far from home, and always the
second, unwritten one: enough food to be alive tomorrow. By dawn you are underground, because the day belongs to satellites. A night ends when you
shut the hatch behind you and lie down on the bunk. Then the notebook: what was eaten, what was lost, what was learned. The bench. Sleep.

| Night | Name | Weather | What happens |
| --- | --- | --- | --- |
| 1 | Puolukka | −14, still | You start face down in a drift with the twig in your mouth and a drone overhead. It leaves. Dig, eat. A Hunter-Killer comes down the ridge. Get home. It stops on your roof. The slit, the knee, the skillet. Copper and a warm battery. |
| 2 | Kupari | −18, light snow | Strip copper from the dead relay mast in the east. Drones fly lanes now. |
| 3 | Mökki | −11, heavy snow | The cabin on the lake shore: dry wool mittens, a map, tools. Tracks fill as you walk, but you cannot hear them coming. |
| 4 | Latauspiha | −20, clear | The charging yard. Cut the power to the drone cradles and come back alive. |
| 5 | Kireä pakkanen | −34, dead still | Everything that is warm shines, everything that moves is heard. There is not enough food, and nothing else is asked of you. |
| 6 | Ketju | −16, wind | The sweep line. They know roughly where you live. Lead them away, or let them stand on the roof and be nobody. |
| 7 | Masto | −22, blizzard clearing | The uplink on the lake ice. Three anchor cables, two sentries, no cover. Bring it down and walk home. |
| 8+ | Talvi | drawn | The long winter: nights without end, hotter patrols, a tally in the notebook. |

Losing a night means waking at the previous dusk with what you had. Frostbite taken in lost nights does not count.

## Interface

* In the field: the body, the snow, the sky, the sound. Pekka's thoughts appear as plain, dry captions when `aid/prompts` allows.
* A task begun, moved on or finished is written on the same card as the captions: what is done, small, over what comes next, where it is, and how the
  hand does it. `aid/prompts`: *When needed* (default) writes a how-to the first two nights a step occurs, and again when he gets nowhere: three times at
  most, further and further apart. *Always* writes it every night, *Off* never. The words are worked out from how things stand (`camp/guide.gd`), so a missed line is not lost.
* **Looking at the watch** writes the task beside the wrist: how far along, the place, distance and compass direction, a small compass whose needle points there
  (the top is the way he is facing), the next step, what he has eaten and the hours left. Look away and it is gone. This works with prompts off, without the how-to.
* A night opens with its brief and first task, up for seven seconds or until he moves or squeezes a trigger. It ends with what was done, what was not, and tomorrow; a lost
  night says why, and what to do differently.
* Beside the task, each night has one thing "if there is time" (`extras` in `camp/nights.gd`), and the first visit to a place earns a remark and a line in the journal.
* The player types in his real standing height (`vr/player_height`; the lowest value reads "From headset" and means not entered): one centimetre a press, the
  first press starts at 175 cm. "I am standing straight" beneath it tells the rig that he is standing so now. Until it is entered the title page says where; once
  a winter has begun it no longer does. The panel rises and sinks with the view, so it stays under the laser while the height changes.
* On Pekka: a mechanical wrist watch with a small thermometer on the strap. Looking at your fingers tells you their state.
* The notebook in the dugout holds the task, the map drawn in pencil, what he knows about the machines, and the tally. The pause menu is a plain board, not
  in the fiction.
