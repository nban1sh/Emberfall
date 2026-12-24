Sound effects, one folder per group: foley/ (most of them), combat/, crypt/, creatures/, ambience/.
data/audio.json says which file plays for which game event, and which music and ambience plays where.
scripts/place_sound.gd picks the place (fort, farm, meadow, woods, crypt) and plays the spot sounds: the stream,
the market and smithy by day, the tavern at night and the farm animals (audio.json "places"). .wav (plain PCM) and .ogg both work.

Credits:
- foley/: recorded clips from Oculus Audio Pack 01 (CC BY 4.0), Flare (CC BY-SA 3.0) and Kenney (CC0), trimmed and layered by art-src/audio/build_sfx.py; see foley/CREDITS.txt.
- combat/bow_shoot_01-03.ogg and combat/arrow_hit_01-02.ogg: sound effects by ala, Checkmaty, Ringwaul and K-Pone of the OpenClonk project (https://github.com/openclonk/openclonk), CC BY 3.0 (LICENSE-openclonk-CC-BY-3.0.txt). Renamed, otherwise unchanged.
- music/: see music/CREDITS.txt (Glorytales by 0xabad1dea, CC BY 4.0).
- ambience/ and creatures/: Oculus Audio Pack 01 (CC BY 4.0) and 0 A.D. by Wildfire Games (CC BY-SA 3.0); see the CREDITS.txt in each. Meadow, market, smithy, tavern and farm sounds are built by art-src/audio/build_place_sounds.sh.
