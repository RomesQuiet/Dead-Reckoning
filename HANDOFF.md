# Handoff (2026-12-16) - read this first if you are a new Claude session or account

1. Read `CLAUDE.md` (rules, tech, every system), then `NEXT.md` (newest first: what to play-test, what is open).
2. Today's work, numbers and open items: `docs/reports/2026-12-16_overhaul.md` (sections 1-9) and
   `docs/reports/2026-12-16_review_vs_games.md`. Pictures: `docs/screenshots/2026-12-16/` (gallery_* = every asset).
3. Developer preferences: caveman-style short replies and the ponytail skill (`.claude/skills/ponytail`) were on;
   ask before assuming. Developer writes PT or EN; answer in English. Commit locally only; the developer pushes.
4. Windows dev PC: Godot .NET at `%USERPROFILE%\Downloads\Godot_v4.6.3-stable_mono_win64\...\Godot_v4.6.3-stable_mono_win64_console.exe`,
   .NET 8 in `%USERPROFILE%\.dotnet` (`dotnet build GameSim.csproj` before running). Run only the tests a change touches.
5. Open questions for the developer: bake textures at 2048 px (size/VRAM)?; test_naval "stand on the deck" fails
   (likely pre-existing); 2B AI model untested after the talk changes.
6. Nothing important lives outside the repo (per-machine Claude memory is empty of project facts).
