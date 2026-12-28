# The opening movie gets itself ready early
Account: second
Changed: while the movie's first words are on a black screen, the views to come are drawn once behind them (16 of them, one a frame), so the graphics card has its materials and shadows ready before they show. The rest of the black part draws nothing at all; it used to draw the whole valley. During the ride and the flight, people under a roof and people and animals who are only specks from up there aren't drawn. They are back before the dusk part, and when the movie is skipped.
Files: scripts/opening.gd, tests/opening_check.gd. None of the big shared files.
Watch out: the camera's way is now worked out by `_view(when)`. If you change FLIGHT or the times, READY_VIEWS holds the moments that are readied. `finish()` has to put back whatever the movie hides; the check compares before and after.
Left open: how smoothly it runs on the owner's GTX 1050 laptop.
