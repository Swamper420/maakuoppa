# Maakuoppa

A first-person VR survival game (OpenXR), set in Kainuu in the first winter after the Algorithmic Directorate.
**Cold is camouflage:** the machines see heat, and the snow that hides you is also killing you. Godot 4.7.2, Mobile renderer, Jolt, OpenXR.

![Night 1, under the snow](docs/shots/night1.png)

* [docs/DESIGN.md](docs/DESIGN.md): what the game is, night by night, and its tone
* [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): modules, API contract, budgets, off-screen testing
* [docs/HANDOFF.md](docs/HANDOFF.md): current status, completed systems, verification

```bash
tools/import.sh                              # once after cloning
godot                                        # launch in VR with an active OpenXR runtime
godot -- --night=1                           # straight into night 1 in VR

# Off-screen development and testing
tools/monado.sh start && tools/run.sh --vr   # simulated OpenXR headset off-screen
bash tests/all.sh                            # headless module & campaign test suite
bash tests/check_settings.sh                 # verify every settings key is consumed
```
MIT, see [LICENSE](LICENSE). Asset sources are in each module's `CREDITS.md`.
