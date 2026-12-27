P=/tmp/game/assets/characters/people; [ -d /tmp/people_old ] || cp -r $P /tmp/people_old
cp /tmp/work/new/* $P/
cd /tmp/game && XDG_DATA_HOME=/tmp/xdg /tmp/dl/godot --headless --path . --import > /tmp/import2.log 2>&1; grep -i "error" /tmp/import2.log | head
