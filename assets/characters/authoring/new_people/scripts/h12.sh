# h12.sh tag game args... : hairstyles (list=1,2,..) or beards (mode=beard) from the front, the side and behind
T=$1; G=$2; shift 2; cd $G; XDG_DATA_HOME=/tmp/xdg_$T timeout 280 xvfb-run -a /tmp/dl/godot --path . --resolution 330x400 --script res://tests/zz_hair12.gd -- shots=/tmp/work/out tag=$T "$@" > /tmp/work/s_$T.log 2>&1; grep -E "SCRIPT ERROR|Parse" /tmp/work/s_$T.log | head -3
