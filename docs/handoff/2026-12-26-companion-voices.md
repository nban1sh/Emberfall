# Companions with their own voices
Account: second
Changed: each of the eight adventurers has their own lines. Companions speak at bosses, wins, fine finds, new parts
of the crypt, when someone is badly hurt, and now and then when nothing happens. Lines show in the speech box the
prisoners use, and in the chat. The shared chatter, join and leave lines are gone from data/adventurers.json.
Files: data/party_talk.json (all lines and timings), scripts/party_talk.gd (new), scripts/party.gd, scripts/items.gd
(one line in `_pop`), tests/party_talk_check.gd. scripts/main.gd and scripts/hud.gd are untouched.
Watch out: a new boss or crypt theme needs nothing, but a companion only has a remark about a theme listed under
"places". Anything else that uses hud.speech goes first: companions wait while someone else's words are showing.
Left open: talents_check can fail by chance: "only pressing Sundering Strike" for a Bulwark needs 1.2 times the kit's time and
usually lands near 1.3, but once gave 1.19. It passed 4 times out of 4 when run again. Nothing here touches it.
