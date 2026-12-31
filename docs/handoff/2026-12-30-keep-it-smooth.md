# Cheaper lamp shadows and a "Keep it smooth" setting
Account: main
Changed: lamps cast shadows in two halves (dual paraboloid) instead of a cube: 24 to 39% fewer shadow draws on floor 1, in Sourroot Camp
and in the fort at night. New switch in Settings, off by default, chosen by the owner: under 30 FPS, when the graphics card is the reason,
the world is drawn at 90%, then 80%, of its width and height, and in full again once there is room. Name tags go through those awake, not
all 916. The crypt's twice-a-second jobs run one a frame.
Files: scripts/keep_smooth.gd (new), torch_shadows.gd, name_tags.gd, crypt.gd (`_round`), settings_ui.gd, speed_test.gd, main.gd (`smooth`,
`awake_ents`, "keep_smooth" in the settings file), tests/keep_smooth_check.gd (new). No save format change.
Watch out: set the viewport's scaling_3d_scale only through a graphics preset; keep_smooth.gd multiplies it. A two-half shadow bends
big flat triangles close to the lamp, so give a large new caster near a lamp some subdivisions. A new job for the crypt's round goes in
the `_round` list.
Left open: gains on the owner's GTX 1050 are estimates (F10 not run). F10 always measures the full picture.
