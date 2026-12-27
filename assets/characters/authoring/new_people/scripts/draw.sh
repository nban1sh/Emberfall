cd /tmp/game; g(){ n=$1; s=$2; shift 2; XDG_DATA_HOME=/tmp/xdg_$n timeout 280 xvfb-run -a /tmp/dl/godot --path . --resolution 2560x1080 --script res://tests/$s.gd -- "$@" > /tmp/work/s_$n.log 2>&1; echo $n $?; }
[[ $1 == *p* ]] && g pose zz_pose shots=/tmp/work/out mode=body tag=pose &
[[ $1 == *o* ]] && g outfit zz_outfit shots=/tmp/work/out/outfit &
[[ $1 == *b* ]] && g body zz_new shots=/tmp/work/out mode=body tag=g_body &
[[ $1 == *s* ]] && g sword zz_sword shots=/tmp/work/out mode=body tag=sword &
wait
