# grip.sh gamefolder tag [more args]
G=$1; T=$2; shift 2; cd $G; XDG_DATA_HOME=/tmp/xdg_$T timeout 200 xvfb-run -a /tmp/dl/godot --path . --resolution 960x960 --script res://tests/zz_grip.gd -- tag=$T "$@" > /tmp/work/s_$T.log 2>&1; echo $T $?
