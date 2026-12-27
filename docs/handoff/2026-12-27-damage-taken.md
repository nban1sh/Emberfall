# Showing the damage the player takes
Account: second
Changed: the player's lost health falls beside them as "-12" (size by share of health), with a thin bar over the head for a few seconds or while under 35%. The screen edges flash on small hits too.
Files: new scripts/hurt_show.gd; small hooks in combat.gd, crypt.gd, crypt_rooms.gd, crypt_surprises.gd, omens.gd, main.gd (one line, fall damage); comfort.gd has a "hurt" color.
Watch out: anything new that lowers the player's health outside combat.deal() should call main.combat.took(amount), not float_text. hud.gd is untouched.
Left open: waiting for Elisabeth to see it before merging.
