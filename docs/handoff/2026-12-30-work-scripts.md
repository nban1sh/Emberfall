# Scripts for the steps every piece of work repeats
Account: main
Changed: new scripts in `tools/` to start work, run only the related checks, take before and after pictures, make a second
copy and look for forgotten files before a pull request. CLAUDE.md lists them, `docs/working-fast.md` has the known traps.
Files: CLAUDE.md, tests/run_all.sh (`CHECKS="a b"` runs only those; each result line now ends with its seconds), tools/
Watch out: `tools/check.sh` picks checks by the names in them. It can miss one, so add what you know matters with
`tools/check.sh also <check>`, and still run `tools/check.sh all` for big changes.
Left open: tests/monster_lineup.gd (a picture script, not in the checks) says gutmaw and hollow_king have no body of
their own. It said the same before the Buried Court change of Dec 28; not looked into.
