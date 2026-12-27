# f8.sh tag args... : eight faces of one sex
T=$1; shift; cd /tmp/game; XDG_DATA_HOME=/tmp/xdg_$T timeout 200 xvfb-run -a /tmp/dl/godot --path . --resolution 500x560 --script res://tests/zz_face8.gd -- shots=/tmp/work/out tag=$T "$@" > /tmp/work/s_$T.log 2>&1; grep -E "SCRIPT ERROR|Parse" /tmp/work/s_$T.log | head -3
