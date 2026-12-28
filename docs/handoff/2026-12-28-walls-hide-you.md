# Crypt monsters need to see you
Account: second
Changed: monsters in the crypt no longer notice the player through walls. A packmate within link range only joins if
it can see the one that noticed, or the player. Chases already started are unchanged. Outdoors is unchanged.
Files: scripts/combat.gd (_mob_ai), scripts/world_data.gd (new read-only crypt_sees, map layout untouched),
scripts/party.gd (_sees now calls it), tests/wall_notice_check.gd (new).
Watch out: use wd.crypt_sees for any new "can it see that" question in the crypt.
Left open: the crypt is a little easier (owner knows). Fight sims were not re-run.
