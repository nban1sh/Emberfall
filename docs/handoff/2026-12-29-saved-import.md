# A saved imported copy of the game for new sessions
Account: main
Changed: `tools/import_game.sh` gets Godot and the imported copy of main, then imports only what differs.
A GitHub Actions workflow rebuilds that copy after changes to `assets/` or `project.godot` and keeps it on the
`import-cache` release.
Files: tools/import_game.sh, .github/workflows/import-cache.yml, CLAUDE.md (Checks)
Watch out: a new Godot version is set in `tools/import_game.sh` (VERSION). If the repo goes private, the
download needs a login and the script falls back to a full import.
Left open: the first copy is made when this is merged into main.
