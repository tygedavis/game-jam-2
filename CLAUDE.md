# game-jam-2
- Godot 4.7, GDScript, 2D, Compatibility renderer. Godot binary: `/home/tygedavis/.local/bin/godot`.
- Run headless check: `godot --headless --path . --quit`. Run tests: `godot --headless --import` once, then `bash tests/run_all.sh`.
- Lint GDScript: `gdlint scripts tests` (gdtoolkit 4.5.0, rules in `gdlintrc`); CI enforces it. `tools/check_export_presets.sh` checks `export_presets.cfg` for secrets and absolute paths.
- Developer mode (backtick panel, debug-only) lives in `scripts/dev/` (see `docs/game-design.md`). Nothing outside that folder may reference it, except `DevMode`'s one `load()`. Export with `tools/build.sh --production <preset>`, never plain `godot --export-release`.
- Dev happens in a Podman container: `container/run.sh <cmd>` (image `game-jam-2-dev`, build per README). Never run npm on the host.
- Godot MCP runs in that container; project path inside it is `/workspace`.
- Sound effects: call `Sfx.play(&"name")` with a name from `data/sfx_library.tres` (how to add one: README "Sound effects"). Never assign an audio player's `stream` after it enters the tree (breaks the headless CI guard).
- Game vision and design decisions: `docs/game-design.md` (read before designing features; keep it updated).
- Current work plan: `docs/prototype-plan.md`.
- Layout: `scenes/`, `scripts/`, `assets/`, `addons/`. Main scene: `res://scenes/start_menu.tscn` (title screen), which leads to `res://scenes/surface.tscn` (hub); a run is `res://scenes/main.tscn`.

## Git workflow
- Two long-lived branches: `develop` (integration, where all work lands) and `main` (release).
- Name branches `feature/<short-description>` (or `fix/<short-description>`), describing the change. Never keep a generated name like `claude/hopeful-hamilton-xxxx`.
- Never commit directly to `develop` or `main`. Always create a feature branch **off `develop`** and open the PR **against `develop`**. Never branch off or open feature PRs against `main`.
- When `develop` looks good, the user merges `develop` into `main` (a PR from `develop` to `main`). Don't do that merge unprompted.
- Every PR (any base branch, so fix PRs into a feature branch too) runs `.github/workflows/ci.yml` (project load check and Linux export smoke test). Merges to `main` trigger `.github/workflows/build.yml`, which exports Linux/Windows builds and updates the rolling `latest` release. Keep `export_presets.cfg` committed.
- Before committing changes to `export_presets.cfg`, check the diff for secrets (`script_encryption_key`, keystore/signing passwords) and absolute local paths (e.g. `/home/...`). Secrets belong in GitHub Actions secrets, never in the repo; keep paths relative.
