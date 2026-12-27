# One look for the whole game: fires, banner, walls, leaves, lettering
Account: second
Changed: the owner picked an art direction ("fire in the dark", now in design-decisions.md) and five fixes from pictures.
Cone flames above ground are painted ones; the fort's banner is a flame in a ring of chain; outer walls and towers are
honey stone with less moss; crimson leaves are ember orange; headings use Cinzel from the repo, not a font of the computer's.
Files: scripts/painted_flame.gd (new), world_builder.gd, keep_builder.gd, hunters_lodge.gd, house_rooms.gd, fort_square.gd,
assets/props/fort_banner.png (art-src/fort-banner), Leaves_TwistedTree_C.png, the far-tree pictures. scripts/hud.gd:
the heading font, and the banner: its first line is carved, its second and whole sentences are plain (banner_label is a box of
two labels now). The small map shrinks a long place name to fit.
Watch out: light a fire above ground with PaintedFlame.make(), not a cone; `flame_mat` is gone. The far-tree pictures were
taken again, so they now also show the lighter bark. The starting area changed color here with the owner's yes.
Left open: the level-up light, the beasts' fur, the small map and the keep's front are ideas, not started.
