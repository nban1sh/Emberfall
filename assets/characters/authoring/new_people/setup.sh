#!/bin/bash
# setup.sh GAME [ROOT] : lays the toolkit out for work. GAME is an imported copy of the game, ROOT where to work (default /tmp).
set -e
G=${1:?the folder of a game copy}; R=${2:-/tmp}; H=$(cd "$(dirname "$0")"; pwd)
python3 -c "import bpy,skimage,scipy,pymeshlab,PIL" 2>/dev/null || { apt-get update -q; apt-get install -y -q libopengl0 mesa-vulkan-drivers xvfb; pip install -q bpy pymeshlab scikit-image scipy pillow; }
mkdir -p $R/work/new $R/work/out $R/ref
[ -d $R/people_old ] || cp -r $G/assets/characters/people $R/people_old      # build.py reads the first head's eyes and sheets from here
cp $H/scripts/* $R/work/; cp $H/data/J_*.json $R/ref/
cp $H/../base/heads.npz $H/../base/bodies.npz $R/ref/; cp $H/../base/hand.npz $R/ref/hsty.npz
cp $H/godot/*.gd $G/tests/
sed -i "s#/tmp/game#$G#g; s#/tmp/work#$R/work#g; s#/tmp/ref#$R/ref#g; s#/tmp/people_old#$R/people_old#g" $R/work/*.py $R/work/*.sh
echo "ready: cd $R/work && python3 build.py new male hair"
