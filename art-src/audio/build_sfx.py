#!/usr/bin/env python3
"""Builds the game's recorded sound effects (assets/audio/foley/) by trimming, layering and levelling
clips from three free libraries. Needs ffmpeg and numpy.

  git clone --depth 1 https://github.com/facebookincubator/meta-open-sound        (Oculus Audio Pack 01, CC BY 4.0)
  git clone --depth 1 https://github.com/flareteam/flare-game                     (Flare, CC BY-SA 3.0)
  git clone --depth 1 https://github.com/Boyquotes/kenney-rpg-audio-for-godot     (Kenney RPG Audio, CC0)
  python3 art-src/audio/build_sfx.py --oculus meta-open-sound --flare flare-game --kenney kenney-rpg-audio-for-godot

Name files after the options to build only those: ... fire_burst_01 step_grass_01
Every clip comes out equally loud (its loudest moment at LEVEL, see loudest()), so "volume" in data/audio.json alone
decides how loud an event is. Also writes assets/audio/foley/CREDITS.txt.
"""
import argparse
import subprocess
import sys
from pathlib import Path

import numpy as np

RATE = 44100
LEVEL = -14.0     # dBFS of the loudest 50 ms
PEAK = 0.89       # never higher than about -1 dBFS
OUT = Path(__file__).resolve().parents[2] / "assets/audio/foley"


def L(src, gain=0.0, at=0.0, pitch=1.0, start=0.0, length=None, fade=0.05, low=None, high=None, rise=0.003, hall=None):
    """One layer. src: "o:", "f:" or "k:" and the clip's name. gain in dB against the layer's own loudest
    moment, at = when it starts, pitch 0.5 = an octave down and twice as long, start/length = the part used,
    low/high = keep only what is below/above that many Hz, rise = seconds to fade in,
    hall = how loud a stone hall answers it, in dB against the layer (-6 is a lot)."""
    return dict(src=src, gain=gain, at=at, pitch=pitch, start=start, length=length, fade=fade, low=low, high=high, rise=rise, hall=hall)


R = {}


def many(name, *takes):
    for i, layers in enumerate(takes, 1):
        R["%s_%02d" % (name, i)] = layers if isinstance(layers, list) else [layers]


# ---------------- blades and blows ----------------
many("swing",
     *[L("o:WHSH_WhooshMedium_OS_%02d" % i, high=130) for i in (1, 2, 3)],
     *[L("f:melee_attack%s" % s, high=130) for s in ("", "_2", "_3")])
many("hit",
     [L("o:FGHTImpt_PunchRegular_OS_02", length=0.5), L("k:knife_slice", -5, start=0.12)],
     [L("o:FGHTImpt_PunchRegular_OS_03", length=0.5), L("k:knife_slice_2", -5, start=0.17)],
     [L("o:FGHTImpt_PunchRegular_OS_05", length=0.5), L("o:WEAPSwrd_Sword_OS_01", -11, length=0.45, fade=0.3)],
     [L("o:FGHTImpt_PunchRegular_OS_06", length=0.5), L("k:chop", -6)],
     [L("o:FGHTImpt_PunchHarder_OS_03", length=0.5), L("o:WEAPSwrd_Sword_OS_02", -12, length=0.45, fade=0.3)])
many("fall",
     [L("o:OBJBag_CanvasCaseDrop_OS_01"), L("o:FGHTImpt_Kick_OS_05", -6, low=900)],
     [L("o:OBJBag_CanvasCaseDrop_OS_01", pitch=0.86), L("o:FGHTImpt_Kick_OS_01", -6, low=900)])

many("stomp", [L("f:quake", length=1.1, fade=0.5), L("f:thunder", -3, length=1.4, fade=0.8), L("o:FGHTImpt_PunchHardest_OS_01", -4, start=0.1, length=0.6)])
many("shield_up", [L("f:block"), L("o:CLOTHMvmt_MovementWithGear_OS_01", -8, length=0.6, fade=0.2)])
many("dodge", [L("o:WHSH_WhooshMedium_OS_03", high=130), L("k:cloth_1", -3)], [L("o:WHSH_WhooshMedium_OS_01", high=130), L("k:cloth_3", -3)])
many("net", [L("o:SWSH_Swoosh_OS_03", pitch=0.85), L("k:cloth_2", -2, at=0.1)])
many("caltrops", L("o:METLImpt_MetalObjDrop_OS_01", pitch=1.15))
many("trap_set", L("o:MECHLvr_LeverPull_OS_01"))

# ---------------- the player ----------------
many("hurt_m", *[L("o:VOXMale_Male0%dHurt_OS_%02d" % (v, i)) for v, i in ((1, 1), (1, 3), (2, 1), (2, 2), (2, 3))])
many("hurt_f", *[L("o:VOXFem_Female0%dHurt_OS_%02d" % (v, i)) for v, i in ((1, 1), (1, 3), (2, 1), (2, 2), (2, 3))])
many("shout_m", *[L("o:VOXEfrt_Male0%dEffort_OS_01" % v, pitch=0.95) for v in (1, 2)])
many("shout_f", *[L("o:VOXEfrt_Female0%dEffort_OS_01" % v, pitch=0.95) for v in (1, 2)])
many("die_m", [L("o:VOXMale_Male01Death_OS_02"), L("o:MUSCStngr_LossOrchestral_OS_01", -7, at=0.7)])
many("die_f", [L("o:VOXFem_Female01Death_OS_02"), L("o:MUSCStngr_LossOrchestral_OS_01", -7, at=0.7)])
many("step_grass", *[L("o:FEETHmn_ShoeGrassRun_OS_%02d" % i) for i in range(1, 6)])
many("step_stone", *[L("o:FEETHmn_ShoeConcreteRun_OS_%02d" % i) for i in range(1, 6)])

# ---------------- spells ----------------
many("fire_cast",
     [L("f:fireball"), L("o:SWSH_Swoosh_OS_03", -5, pitch=0.8)],
     [L("f:fireball", pitch=1.1), L("o:SWSH_Swoosh_OS_05", -5, pitch=0.75)])
many("fire_burst",
     [L("f:burn", start=0.16), L("f:quake", -5, length=0.7, fade=0.4)],
     [L("f:burn", pitch=0.88, start=0.18), L("f:thunder", -6, length=0.9, fade=0.6)],
     [L("f:burn", pitch=1.12, start=0.14), L("f:quake", -6, pitch=1.2, length=0.6, fade=0.4)])
many("frost_cast",
     [L("o:SWSH_Swoosh_OS_02", pitch=1.15), L("f:freeze", -4)],
     [L("o:SWSH_Swoosh_OS_04", pitch=1.2), L("f:freeze", -4, pitch=1.1)])
many("frost_break",
     [L("o:GLASBrk_WindowPaneSmallBreak_OS_01", length=1.0, fade=0.5), L("f:freeze", -3)],
     [L("o:GLASBrk_WindowPaneSmallBreak_OS_01", pitch=1.2, length=0.9, fade=0.5), L("f:freeze", -3, pitch=0.88)])
many("frost_wave",
     [L("o:SWSH_Swoosh_OS_06", pitch=0.6), L("f:freeze", -2, at=0.12, pitch=0.8),
      L("o:GLASBrk_WindowPaneSmallBreak_OS_01", -8, at=0.25, length=1.1, fade=0.6)])
many("holy_strike",
     [L("f:thunder", length=1.4, fade=0.9), L("o:UIMisc_BelltreeUp_OS_01", -5, length=1.6, fade=1.1)],
     [L("f:thunder", pitch=1.12, length=1.3, fade=0.8), L("o:UIMisc_BelltreeUp_OS_01", -5, pitch=0.92, length=1.6, fade=1.1)])
many("heal",
     [L("f:heal"), L("o:UIClick_MagicalConfirm_OS_01", -6, pitch=0.8)],
     [L("f:heal", pitch=1.06), L("o:UIClick_MagicalOpen_OS_01", -8, pitch=0.8)])
many("ward",
     [L("o:SWSH_Swoosh_OS_01", pitch=0.55), L("o:UIClick_MagicalConfirm_OS_01", -3, at=0.1, pitch=0.62)])
many("blink", [L("f:teleport"), L("o:UIClick_MagicalBack_OS_01", -9, at=0.35, pitch=0.8)])
many("magic",
     L("o:MAGSpel_MagicSpell_OS_01", length=2.2, fade=0.5),
     L("o:MAGSpel_MagicSpell_OS_02", length=2.4, fade=0.8))
many("wonder", L("o:UIMisc_BelltreeUp_OS_01", length=3.2, fade=1.8))
many("brazier", [L("f:burn", pitch=0.8), L("o:SWSH_Swoosh_OS_03", -4, pitch=0.7)])
many("gust", L("o:SWSH_Swoosh_OS_03", pitch=0.55), L("o:SWSH_Swoosh_OS_06", pitch=0.5))
many("forge", [L("o:METLImpt_HammerAnvil_OS_01"), L("f:burn", -5, at=0.2)],
     [L("o:METLImpt_HammerAnvil_OS_01", pitch=0.92), L("f:burn", -5, at=0.2, pitch=0.9)])

# ---------------- the crypt's own noises ----------------
many("crypt_drips",
     L("f:environment/cave_droplets_loop", length=4.0, fade=0.6, high=900),
     L("f:environment/cave_droplets_loop", start=5.2, length=4.0, fade=0.6, high=900, pitch=0.88))
many("crypt_draught", L("f:environment/cave_wind_loop", start=8.0, length=7.0, fade=3.0, rise=2.0))
many("crypt_stone",
     L("f:environment/stone_open", pitch=0.6, low=700, fade=1.2, rise=0.4),
     L("f:environment/stone_open", pitch=0.48, low=600, fade=1.6, rise=0.5))

# ---------------- rewards and windows ----------------
many("coins", L("k:handle_coins"), L("k:handle_coins_2"))
many("level_up", L("o:MUSCStngr_LevelUpOrchestral_OS_01"), L("o:MUSCStngr_LevelUpOrchestral_OS_02"))
many("victory", L("o:MUSCStngr_VictoryOrchestral_OS_01"))
many("quest_done", [L("k:handle_coins"), L("o:UIMisc_BelltreeUp_OS_01", -6, at=0.15, length=2.0, fade=1.4)])
many("ui_open", L("o:UIClick_WoodOpen_OS_01"))
many("ui_ok", L("o:UIClick_WoodConfirm_OS_01"))
many("ui_error", L("o:UIAlert_WoodError_OS_01"))
many("ui_bag", L("k:handle_small_leather"), L("k:handle_small_leather_2"))
many("ui_book", L("k:book_flip_1"), L("k:book_flip_2"), L("k:book_flip_3"))

# ---------------- creatures ----------------
many("bone_aggro", [L("f:enemies/skeleton_phys"), L("o:GOREBone_BonesBreaking_OS_02", -4, length=0.9, fade=0.3)])
many("bone_hurt", L("f:enemies/skeleton_hit"), L("f:enemies/skeleton_hit", pitch=0.86))
many("bone_death",
     [L("f:enemies/skeleton_die"), L("o:GOREBone_BonesBreaking_OS_01", -3)],
     [L("f:enemies/skeleton_die", pitch=0.88), L("o:GOREBone_BonesBreaking_OS_03", -3)])
many("dead_aggro", L("f:enemies/zombie_ment", length=1.7, fade=0.3), L("f:enemies/zombie_phys"))
many("dead_hurt", L("f:enemies/zombie_hit"), L("f:enemies/zombie_hit", pitch=0.86))
many("dead_death", L("f:enemies/zombie_die"), L("f:enemies/zombie_critdie"))
many("goblin_aggro", L("o:CREAHmn_TrollEffort_OS_01", pitch=1.22), L("o:CREAHmn_TrollLaugh_OS_01", pitch=1.22, length=1.5, fade=0.4))
many("goblin_hurt", *[L("o:CREAHmn_TrollHurt_OS_%02d" % i, pitch=1.22) for i in (1, 2, 3)])
many("goblin_death", *[L("o:CREAHmn_TrollDeath_OS_%02d" % i, pitch=1.2) for i in (1, 2)])
many("brute_aggro", L("o:CREAHmn_OgreEffort_OS_01", pitch=0.9), L("f:enemies/minotaur_phys"))
many("brute_hurt", *[L("o:CREAHmn_OgreHurt_OS_%02d" % i, pitch=0.92) for i in (1, 2, 3)])
many("brute_death", *[L("o:CREAHmn_OgreDeath_OS_%02d" % i, pitch=0.92) for i in (1, 2, 3)])
many("boss_aggro", *[L("o:CREAHmn_GiantLaugh_OS_%02d" % i, pitch=0.88) for i in (1, 2)])
many("boss_hurt", *[L("o:CREAHmn_GiantHurt_OS_%02d" % i, pitch=0.88) for i in (1, 2, 3)])
many("boss_death", L("o:CREAHmn_GiantDeathScream_OS_01", pitch=0.88))
many("wraith_aggro", L("o:VOXFem_GroanCreepy_OS_01", length=3.0, fade=1.0))
many("wraith_hurt", *[L("o:VOXFem_Female02Hurt_OS_%02d" % i, pitch=0.84) for i in (1, 2, 3)])
many("wraith_death", L("o:VOXFem_Female02DeathScream_OS_01", pitch=0.84))
many("wolf_aggro", L("o:ANMLDog_DogBark_OS_01", pitch=0.8), L("o:ANMLDog_DogBark_OS_02", pitch=0.8))
many("wolf_hurt", L("o:ANMLDog_DogAttention_OS_01", pitch=0.85, length=0.6, fade=0.2))
many("wolf_death", L("o:ANMLDog_DogAttention_OS_01", pitch=0.72, length=1.3, fade=0.5))
many("spider_aggro", L("o:CREAMnstr_CreatureCreepy_OS_02", pitch=1.35))
many("spider_hurt", L("o:GORESqsh_BloodSquishSlimy_OS_01", pitch=1.2, length=0.5, fade=0.2))
many("spider_death", [L("o:GORESqsh_BloodSquishSlimy_OS_03", length=1.4, fade=0.5), L("o:CREAMnstr_CreatureCreepy_OS_02", -4, pitch=1.6)])
many("dragon_aggro", [L("o:CREAMnstr_CreatureCreepy_OS_01", pitch=0.62, length=3.6, fade=1.2), L("f:enemies/minotaur_hit", -5, pitch=0.6)])
many("dragon_hurt", L("f:enemies/minotaur_hit", pitch=0.7), L("f:enemies/minotaur_phys", pitch=0.65))
many("dragon_death", [L("o:CREAMnstr_CreatureCreepy_OS_03", pitch=0.55, length=4.5, fade=1.8), L("f:thunder", -6, at=0.4, pitch=0.7)])


# ---------------- the deep crypt's own voices ----------------
# Ysmere: tired and courteous, in an empty hall, with her court whispering under her.
many("queen_aggro",
     [L("o:VOXLaff_Female02Laugh_OS_02", pitch=0.74, hall=-7), L("o:VOXWhsp_WhispersCreepy_OS_01", -11, pitch=0.85, length=2.6, fade=1.2, rise=0.5)],
     [L("o:VOXFem_Female02Death_OS_02", pitch=0.74, hall=-7), L("o:VOXWhsp_WhispersCreepy_OS_01", -10, pitch=0.8, start=2.4, length=2.6, fade=1.2, rise=0.5)])
many("queen_hurt", *[L("o:VOXFem_Female01Hurt_OS_%02d" % i, pitch=0.78, hall=-8) for i in (1, 2, 3)])
many("queen_death", [L("o:VOXFem_Female01DeathScream_OS_01", pitch=0.72, hall=-5, fade=0.8),
                     L("o:VOXWhsp_WhispersCreepy_OS_01", -8, at=1.0, pitch=0.8, length=3.6, fade=2.4, rise=1.0),
                     L("o:UIMisc_BelltreeUp_OS_01", -14, at=1.4, pitch=0.6, length=3.0, fade=2.4, rise=0.4)])
# Her courtiers never raise their voices.
many("courtier_aggro",
     [L("o:VOXWhsp_WhispersCreepy_OS_01", pitch=1.05, length=1.3, fade=0.5, hall=-10), L("o:VOXLaff_Female01Laugh_OS_01", -9, pitch=0.86, high=500, hall=-8)],
     [L("o:VOXWhsp_WhispersCreepy_OS_01", pitch=0.95, start=2.0, length=1.3, fade=0.5, hall=-10), L("o:VOXLaff_Male02Laugh_OS_01", -9, pitch=0.9, high=500, hall=-8)])
many("courtier_hurt",
     L("o:VOXFem_Female02Hurt_OS_01", pitch=0.92, high=600, hall=-8),
     L("o:VOXMale_Male02Hurt_OS_02", pitch=0.95, high=600, hall=-8))
many("courtier_death",
     [L("o:VOXFem_Female02Death_OS_01", pitch=0.86, high=450, hall=-7), L("o:VOXWhsp_WhispersCreepy_OS_01", -7, at=0.3, start=1.0, length=1.4, fade=1.0)],
     [L("o:VOXMale_Male02Death_OS_02", pitch=0.88, high=450, hall=-7), L("o:VOXWhsp_WhispersCreepy_OS_01", -7, at=0.3, start=3.0, length=1.4, fade=1.0)])
# The palace guards speak from inside a closed helmet; the marble ones are stone all through.
many("guard_aggro",
     [L("o:VOXEfrt_Male01Effort_OS_01", pitch=0.72, low=1300, high=180, hall=-9), L("o:CLOTHMvmt_MovementWithGear_OS_03", -5)],
     [L("o:VOXEfrt_Male02Effort_OS_01", pitch=0.72, low=1300, high=180, hall=-9), L("o:CLOTHMvmt_MovementWithGear_OS_04", -5)])
many("guard_hurt",
     [L("o:VOXMale_Male02Hurt_OS_01", pitch=0.76, low=1300, high=180), L("o:METLImpt_MetalHitSurface_OS_01", -10, length=0.5, fade=0.3)],
     [L("o:VOXMale_Male02Hurt_OS_03", pitch=0.76, low=1300, high=180), L("o:METLImpt_MetalHitSurface_OS_05", -10, length=0.5, fade=0.3)])
many("guard_death",
     [L("o:VOXMale_Male02Death_OS_01", pitch=0.76, low=1500, high=180, hall=-9), L("o:METLImpt_MetalObjDrop_OS_04", -5, at=0.7)],
     [L("o:VOXMale_Male02Death_OS_03", pitch=0.76, low=1500, high=180, hall=-9), L("o:METLImpt_MetalObjDrop_OS_03", -5, at=0.7)])
many("marble_aggro", [L("f:environment/stone_open", pitch=0.8, length=1.5, fade=0.7), L("o:CREAHmn_OgreEffort_OS_01", -4, pitch=0.62, low=700)])
many("marble_hurt", *[[L("o:GOREBone_SkullCracking_OS_0%d" % i, pitch=0.62, length=0.7, fade=0.4), L("o:CREAHmn_OgreHurt_OS_0%d" % i, -5, pitch=0.62, low=700)] for i in (1, 2)])
many("marble_death", [L("f:quake", length=1.3, fade=0.8), L("o:GOREBone_SkullCracking_OS_02", -2, pitch=0.55), L("o:CREAHmn_OgreDeath_OS_02", -4, pitch=0.62, low=700)])
# Halvard, forty years on watch, and the Huntsman, who is enjoying himself.
many("captain_aggro", [L("o:VOXMale_GroanCreepy_OS_01", pitch=0.86, length=2.4, fade=0.9, hall=-9), L("o:CLOTHMvmt_MovementWithGear_OS_04", -5, at=0.2)])
many("captain_hurt", *[L("o:VOXMale_Male01Hurt_OS_%02d" % i, pitch=0.76, hall=-10) for i in (1, 2, 3)])
many("captain_death", [L("o:VOXMale_Male01Death_OS_03", pitch=0.78, hall=-7), L("o:METLImpt_MetalObjDrop_OS_04", -5, at=1.6, pitch=0.85)])
many("huntsman_aggro", *[L("o:VOXLaff_EvilLaugh_OS_%02d" % i, pitch=0.94, hall=-8) for i in (1, 3)])
many("huntsman_hurt", *[L("o:VOXMale_Male02Hurt_OS_%02d" % i, pitch=0.88, hall=-9) for i in (1, 2, 3)])
many("huntsman_death", L("o:VOXMale_Male02DeathScream_OS_01", pitch=0.86, hall=-6))
# The Brood Queen: a hiss and clicking jaws over something much too big for a spider.
many("brood_aggro",
     [L("o:CREAMnstr_CreatureCreepy_OS_02", pitch=0.8), L("f:enemies/wyvern_ment", -3, pitch=0.85, high=400), L("f:enemies/antlion_ment", -4, at=0.9, pitch=0.7)],
     [L("o:CREAMnstr_CreatureCreepy_OS_03", pitch=0.9, length=2.4, fade=0.8), L("f:enemies/antlion_phys", -3, at=0.1, pitch=0.7), L("f:enemies/wyvern_phys", -4, at=0.7, pitch=0.75, high=400)])
many("brood_hurt",
     [L("f:enemies/antlion_hit", pitch=0.72), L("o:GORESqsh_BloodSquishSlimy_OS_01", -5, pitch=0.8, length=0.7, fade=0.3)],
     [L("f:enemies/wyvern_hit", pitch=0.75), L("o:GORESqsh_BloodSquishSlimy_OS_02", -5, pitch=0.8, length=0.7, fade=0.3)])
many("brood_death", [L("o:CREAMnstr_CreatureCreepy_OS_02", pitch=0.66, fade=0.8), L("f:enemies/antlion_critdie", -2, pitch=0.6),
                     L("o:GORESqsh_BloodSquishSlimy_OS_03", -3, at=1.5, pitch=0.7, fade=0.5), L("f:enemies/antlion_ment", -9, at=2.3, pitch=0.55)])
# Skrag: a goblin king, deeper than his diggers, with the fire he eats in his throat.
many("skrag_aggro",
     [L("o:CREAHmn_TrollLaugh_OS_03", pitch=0.92, hall=-11), L("f:burn", -7, pitch=0.7)],
     [L("o:CREAHmn_TrollLaugh_OS_02", pitch=0.88, hall=-11), L("f:fireball", -7, pitch=0.7)])
many("skrag_hurt", *[[L("o:CREAHmn_TrollHurt_OS_%02d" % i, pitch=0.9), L("f:burn", -12, pitch=1.2, length=0.6, fade=0.4)] for i in (1, 2, 3)])
many("skrag_death", [L("o:CREAHmn_TrollDeathScream_OS_01", pitch=0.88, hall=-9), L("f:burn", -5, at=1.5, pitch=0.6, fade=0.8)])


def hall(x, gain):
    """The clip and the answer of a stone hall: noise that dies away over about a second. Always the same."""
    n = int(RATE * 1.3)
    t = np.arange(n) / RATE
    ir = np.random.default_rng(12).standard_normal(n) * np.exp(-t * 5.0) * np.minimum(t / 0.02, 1.0)
    size = len(x) + n
    hz = np.fft.rfftfreq(size, 1 / RATE)
    f = np.fft.rfft(x, size) * np.fft.rfft(ir, size) * 1j * hz / np.hypot(hz, 200.0) / np.hypot(1.0, hz / 2500.0)
    wet = np.fft.irfft(f, size)
    out = wet * 10 ** (gain / 20) / max(loudest(wet), 1e-6) * loudest(x)
    out[:len(x)] += x
    out[-n // 4:] *= np.linspace(1, 0, len(out[-n // 4:]))
    return out


def loudest(x):
    """RMS of the loudest 50 ms, with the deep bass counted for less, as the ear (and a laptop) does."""
    f = np.fft.rfft(x, 2 * len(x))
    hz = np.fft.rfftfreq(2 * len(x), 1 / RATE)
    x = np.fft.irfft(f * hz / np.hypot(hz, 200.0))[:len(x)]
    n = int(RATE * 0.05)
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    c = np.cumsum(np.concatenate(([0.0], x * x)))
    return float(np.sqrt(np.max(c[n:] - c[:-n]) / n))


def read(path, ly):
    af = ["aformat=channel_layouts=mono"]
    rate = int(subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                                        "stream=sample_rate", "-of", "csv=p=0", str(path)]).split()[0].strip(b","))
    af.append("asetrate=%d" % round(rate * ly["pitch"]))
    af.append("aresample=%d" % RATE)
    if ly["low"]:
        af.append("lowpass=f=%d" % ly["low"])
    af.append("highpass=f=%d" % (ly["high"] or 35))   # also takes out rumble small speakers can't play
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-af", ",".join(af), "-f", "f32le", "-"])
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    # No dead air in front: a blow has to be heard when it lands.
    loud = np.flatnonzero(np.abs(x) > np.max(np.abs(x)) * 0.02)
    x = x[max(0, loud[0] - int(RATE * 0.004)):np.flatnonzero(np.abs(x) > np.max(np.abs(x)) * 0.003)[-1] + 1]
    x = x[int(ly["start"] * RATE):]
    if ly["length"]:
        x = x[:int(ly["length"] * RATE)]
    x = x.copy()
    n = min(int(ly["fade"] * RATE), len(x))
    x[len(x) - n:] *= np.linspace(1, 0, n) ** 1.5
    m = min(int(ly["rise"] * RATE), len(x))
    x[:m] *= np.linspace(0, 1, m)
    if ly["hall"] is not None:
        x = hall(x, ly["hall"])
    return x / max(loudest(x), 1e-6) * 10 ** (ly["gain"] / 20)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for k in ("oculus", "flare", "kenney"):
        ap.add_argument("--" + k, type=Path, required=True)
    ap.add_argument("only", nargs="*")
    a = ap.parse_args()
    fdir = a.flare / "mods/fantasycore/soundfx"

    def find(src):
        lib, name = src.split(":")
        if lib == "o":
            return a.oculus / "corpora/oculus-audio-pack/ogg" / (name + ".ogg")
        if lib == "k":
            return a.kenney / "addons/kenney rpg audio" / (name + ".ogg")
        p = fdir / (name + ".ogg")
        return p if p.exists() else fdir / "powers" / (name + ".ogg")

    missing = sorted({ly["src"] for r in R.values() for ly in r if not find(ly["src"]).exists()})
    if missing:
        sys.exit("Not found: " + ", ".join(missing))
    OUT.mkdir(parents=True, exist_ok=True)
    for name, layers in R.items():
        if a.only and name not in a.only:
            continue
        parts = [(int(ly["at"] * RATE), read(find(ly["src"]), ly)) for ly in layers]
        x = np.zeros(max(s + len(p) for s, p in parts))
        for s, p in parts:
            x[s:s + len(p)] += p
        x *= 10 ** (LEVEL / 20) / loudest(x)
        # Round off the sharpest peaks instead of turning the whole clip down for them.
        knee = 0.6
        over = np.abs(x) > knee
        x[over] = np.sign(x[over]) * (knee + (PEAK - knee) * np.tanh((np.abs(x[over]) - knee) / (PEAK - knee)))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
                        "-c:a", "libvorbis", "-q:a", "5", str(OUT / (name + ".ogg"))],
                       input=x.astype(np.float32).tobytes(), check=True)
        print("%-18s %.2f s" % (name, len(x) / RATE))
    credits()


def credits():
    libs = {n: {ly["src"][0] for ly in r} for n, r in R.items()}
    row = lambda names: "\n".join("  %-18s = %s" % (n, " + ".join(ly["src"][2:] for ly in R[n])) for n in names)
    flare = sorted(n for n, s in libs.items() if "f" in s)
    ocu = sorted(n for n, s in libs.items() if "o" in s and "f" not in s)
    ken = sorted(n for n, s in libs.items() if s == {"k"})
    (OUT / "CREDITS.txt").write_text("""Recorded sound effects. Made by art-src/audio/build_sfx.py, which writes this file: clips were trimmed,
changed in pitch, layered and levelled for the game. The authors do not endorse this game.

Sources
O  "Oculus Audio Pack 01" by Oculus VR, LLC (https://developers.meta.com/vr/downloads/package/oculus-audio-pack-1/),
   CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/), from https://github.com/facebookincubator/meta-open-sound.
F  Flare: Empyrean Campaign, (c) 2010-2013 Clint Bellanger and contributors (https://github.com/flareteam/flare-game,
   per-file authors: https://github.com/flareteam/flare-game/wiki/Credits),
   CC BY-SA 3.0 (https://creativecommons.org/licenses/by-sa/3.0/).
K  "RPG Audio" by Kenney (www.kenney.nl), CC0.

These files contain Flare clips, so they are themselves licensed CC BY-SA 3.0 (some also contain O or K clips):
%s

These contain Oculus clips (some also K), CC BY 4.0:
%s

These are Kenney clips only, CC0:
%s
""" % (row(flare), row(ocu), row(ken)), encoding="utf-8")


if __name__ == "__main__":
    main()
