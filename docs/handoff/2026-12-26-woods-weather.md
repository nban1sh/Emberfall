# Weather in the woods
Account: second
Changed: mist, light rain and wind come and go in the woods. Clear about 70% of the time, spells of 1.5 to 3 minutes.
The owner picked the look (colorful storybook) from pictures. The fort stays as it was: weather fades out between 20
and 4 tiles from its edge, and there is none in the crypt, the player's house or on the title screen.
Files: scripts/weather.gd (new), data/weather.json (new: times, chances, colours), scripts/day_night.gd (owns it and
calls it at the end of update), scripts/speed_test.gd (one more F10 line), tests/weather_check.gd (new).
scripts/main.gd is untouched.
Watch out: day_night.gd must set the sun's energy and colour, the ambient energy, the fog colour and the fog density
afresh every frame before it calls weather.air(), which multiplies them. It also drives the environment's height fog
and the "sway" of wb.foliage_mat, so set those nowhere else. For pictures, call main.sky.weather.force("rain") ("" is clear).
The weather isn't saved.
Left open: the cost on the GTX 1050 is worked out, not measured. F10 has a line for it ("mist, rain or leaves in the
air"); run it while a spell is on. There is no rain or wind sound yet.
