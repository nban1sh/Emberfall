# Mouse-over cards and a cog arrow
Account: second
Changed: holding the mouse over creatures, people, things in the world and map marks shows a card; a cog arrow over things a click uses.
Files: new scripts/hover_tip.gd; scripts/main.gd (big shared file: the old hand-cursor lines moved out, one setup line); scripts/quests.gd (map circles carry their quest id). hud.gd untouched.
Watch out: the map cards work out the map's scale the same way hud.gd draws it. If the big map's drawing changes, change hover_tip.map_card too. Another open thread is changing mouse turning near the map.
Left open: nothing.
