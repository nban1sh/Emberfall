# fist.sh tag [args]
T=$1; shift; cd /tmp/game; XDG_DATA_HOME=/tmp/xdg_$T timeout 200 xvfb-run -a /tmp/dl/godot --path . --resolution 960x960 --script res://tests/zz_fist.gd -- tag=$T "$@" > /tmp/work/s_$T.log 2>&1; grep -E "^(fe)?male|ERROR|Error" /tmp/work/s_$T.log | head -5
