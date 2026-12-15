# Inputs, OSD and DIP defaults (CPS1 port)
Pad (USB, through the FPGA-Companion; SNES-like pads report buttons 1-4 in the joystick byte and L, R, Select, Start in the "extra buttons" byte, per Companion `hid.c`):
- D-pad = joystick; button 1..4 = fire 1..4; L = fire 5; R = fire 6 (Final Fight: attack = fire 1, jump = fire 2; SF2-style games use all six).
- Start = 1P/2P start (pad 1 / pad 2); Select = coin 1 / coin 2; **Select+Start = open the OSD** (it also gives a coin and a start pulse, harmless in free play).
- Keyboard: arrows, Z X C = fire 1-3, A S D = fire 4-6, 1 / 2 = start, 5 / 6 = coin 1 / 2. DB9 port 1: stick + fire/fire2 = fire 1/2. USER button = coin 1 and OSD (companion).
- Pad 2 and the second DB9 are not wired yet (pad 2 works through USB).
OSD (`cps1.xml`): Game (.cps1) image (default `game.cps1`), DIP switches: Free play (default ON for bring-up), Flip screen (default off), Save settings (cps1.ini), Reset.
DIP defaults = the jtbin MRA defaults of the game (Final Fight: DSWA ff, DSWB f4, DSWC 9f: Normal difficulty, 3 lives, demo sounds on, no flip) with free play switched on in the FPGA
(DSWC bit 2 cleared), so no coin is needed to start. Other games: DIP bytes come from their MRA `default=`; currently hard-wired for Final Fight in `cps1_ecp5_top.sv`.
Status of the sources: `hid_cps1.v` is derived from the Neo Geo repo's `hid_neo.v` with the mapping above (the Neo version used L/R as start/select, which does not match the Companion report).
Not yet verified on hardware.
