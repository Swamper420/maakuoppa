# Maakuoppa

A first-person survival game for VR and desktop, set in Kainuu in the first winter after the Algorithmic Directorate.
**Cold is camouflage:** the machines see heat, and the snow that hides you is also killing you. Godot 4.7.2, Mobile renderer, OpenXR.

> **Unfinished.** All modules were stopped mid-work on 2026-12-27. See [docs/HANDOFF.md](docs/HANDOFF.md) for what runs and what does not.

![Night 1, under the snow](docs/shots/night1.png)

* [docs/DESIGN.md](docs/DESIGN.md): what the game is, night by night, and its tone
* [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): modules, API contract, budgets, off-screen testing

```bash
tools/import.sh                              # once after cloning
godot --xr-mode off -- --flat                # desktop. VR does not work yet: the headset rig is not written
godot --xr-mode off -- --flat --night=1      # straight into night 1
```
MIT, see [LICENSE](LICENSE). Asset sources are in each module's `CREDITS.md`.
