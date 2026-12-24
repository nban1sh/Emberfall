#!/usr/bin/env bash
# Builds the meadow, stream, village and farm sounds in assets/audio/ from the free packs in source-art/.
#   SRC=/path/to/source-art OUT=assets/audio bash art-src/audio/build_place_sounds.sh
# Needs ffmpeg. Credits for every file are in assets/audio/ambience/CREDITS.txt,
# assets/audio/creatures/CREDITS.txt and assets/audio/music/CREDITS.txt.
set -euo pipefail
SRC="${SRC:?set SRC to the source-art folder}"
OUT="${OUT:-assets/audio}"
OC="$SRC/oculus-audio-pack/ogg"
ZA="$SRC/zeroad-music-sounds"
GT="$SRC/glorytales-music/tracks"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT/music" "$OUT/ambience" "$OUT/creatures"
enc() { ffmpeg -hide_banner -loglevel error -y "$@"; }

# Music for open meadows and the farmstead (unchanged, renamed).
cp "$GT/008-TheSkyClears-88BPM-loop.mp3" "$OUT/music/meadow_sky_clears.mp3"

# Loops that are already seamless (unchanged, renamed).
cp "$OC/WINDVege_LightWindTreesBirds_LOOP_01.ogg" "$OUT/ambience/meadow_day.ogg"
cp "$OC/WATRFlow_CreekInWoods_LOOP_01.ogg" "$OUT/ambience/stream.ogg"

# Market chatter: four 0 A.D. trade beds joined with 3 s crossfades, then the end blended into the
# start so the loop has no seam.
enc -i "$ZA/ambience/building/amb_trade_10.ogg" -i "$ZA/ambience/building/amb_trade_12.ogg" \
	-i "$ZA/ambience/building/amb_trade_11.ogg" -i "$ZA/ambience/building/amb_trade_13.ogg" \
	-filter_complex "[0][1]acrossfade=d=3[a];[a][2]acrossfade=d=3[b];[b][3]acrossfade=d=3,aresample=44100" \
	"$TMP/market.wav"
LEN=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TMP/market.wav")
X=3
END=$(echo "$LEN - $X" | bc -l)
enc -i "$TMP/market.wav" -af "atrim=0:$X,afade=t=in:d=$X" "$TMP/head.wav"
enc -i "$TMP/market.wav" -af "atrim=start=$END,asetpts=PTS-STARTPTS,afade=t=out:d=$X" "$TMP/tail.wav"
enc -i "$TMP/market.wav" -af "atrim=$X:$END,asetpts=PTS-STARTPTS" "$TMP/mid.wav"
enc -i "$TMP/head.wav" -i "$TMP/tail.wav" -filter_complex "amix=inputs=2:normalize=0" "$TMP/join.wav"
enc -i "$TMP/join.wav" -i "$TMP/mid.wav" -filter_complex "[0][1]concat=n=2:v=0:a=1" \
	-c:a libvorbis -q:a 4 "$OUT/ambience/market_day.ogg"

# The blacksmith at work: 15 s of hammering on the anvil, then a pause, looped.
enc -i "$OC/METLImpt_HammerAnvilAmbient_OS_01.ogg" -af "apad=pad_dur=6" -c:a libvorbis -q:a 4 \
	"$OUT/ambience/smithy_hammer.ogg"

# Tavern music heard through the walls at night: mono, muffled, quieter.
enc -i "$ZA/music/Tavern_in_the_Mist.ogg" -af "atrim=0.7:153.4,asetpts=PTS-STARTPTS,lowpass=f=1400,volume=0.8,afade=t=in:d=1.5,afade=t=out:st=150.2:d=2.5" \
	-ac 1 -c:a libvorbis -q:a 3 "$OUT/ambience/tavern_night.ogg"

# Farm animal calls (unchanged, renamed).
cp "$ZA/actor/fauna/animal/cattle_01.ogg" "$OUT/creatures/cow_01.ogg"
cp "$ZA/actor/fauna/animal/cattle_03.ogg" "$OUT/creatures/cow_02.ogg"
cp "$ZA/actor/fauna/animal/cattle_05.ogg" "$OUT/creatures/cow_03.ogg"
cp "$ZA/actor/fauna/animal/horse_idle1.ogg" "$OUT/creatures/horse_01.ogg"
cp "$ZA/actor/fauna/animal/horse_idle2.ogg" "$OUT/creatures/horse_02.ogg"
cp "$OC/ANMLHors_HorseNeighAmbient_OS_01.ogg" "$OUT/creatures/horse_03.ogg"
cp "$ZA/actor/fauna/death/goat_11.ogg" "$OUT/creatures/goat_01.ogg"
cp "$ZA/actor/fauna/death/goat_12.ogg" "$OUT/creatures/goat_02.ogg"
cp "$ZA/actor/fauna/death/goat_13.ogg" "$OUT/creatures/goat_03.ogg"
cp "$ZA/actor/fauna/animal/chicken_10.ogg" "$OUT/creatures/chicken_01.ogg"
cp "$ZA/actor/fauna/animal/chicken_11.ogg" "$OUT/creatures/chicken_02.ogg"
cp "$OC/BIRDFowl_Chicken_OS_01.ogg" "$OUT/creatures/chicken_03.ogg"
cp "$OC/ANMLDog_DogBark_OS_01.ogg" "$OUT/creatures/dog_01.ogg"
cp "$OC/ANMLDog_DogBark_OS_02.ogg" "$OUT/creatures/dog_02.ogg"
echo "Built place sounds in $OUT"
