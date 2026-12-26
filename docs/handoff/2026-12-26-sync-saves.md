# Sync saves between computers
Account: second
Changed: Sync Saves on the title screen keeps characters the same on several computers through a shared folder
(iCloud Drive, OneDrive, a USB stick ...). Off until the player picks a folder. The save format is unchanged.
Files: scripts/save_sync.gd (new, the work), scripts/sync_ui.gd (new, the window), scripts/title_screen.gd,
scripts/main.gd (small, the owner asked for this: `sync`, two lines in _ready, one each in delete_slot, save_now
and quit_game; closing the window now goes through quit_game).
Watch out: anything new that belongs to one character has to live in its slot or deep file, or it won't travel.
A third file per character must be added to save_sync.gd (_describe, _put, _backup). A copy saved by a game with a higher
MAP_VERSION or more files in data/whats_new can't be loaded by an older game, so don't delete old What's New files.
Left open: tried on Linux with two pretend computers. Not yet tried on a real Mac and Windows PC.
