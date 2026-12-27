# Stutters after going into and out of the crypt
Account: second
Changed: undead are dressed 4 a frame (and ahead of time for the floors next to yours); the boss veil's shader is
warmed at load; music and ambience are read on another thread after start; faces 1-7 import like face 0
(VRAM compressed with mipmaps), 224 MB down to 74 MB.
Files: scripts/crypt.gd, scripts/audio.gd, scripts/boss_locks.gd, assets/characters/people/face_*_[1-7].png.import
Watch out: new face textures should use the same import settings as face 0, or they load uncompressed.
Code that expects every undead dressed on the first frame of a floor must call crypt._dress_undead().
Left open: the stutter was not reproduced on the way out. In software rendering one pause of about half a second
remains when the crypt's lamps are first drawn; unknown on a real card. Waiting for an F10 report.
