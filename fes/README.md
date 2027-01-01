# FES port

This repository builds the Game Boy for the FES DE25 against the FES MiSTer shell
(fes-system/fes ADR 0011). Upstream: https://github.com/MiSTer-devel/Gameboy_MiSTer.
Port work is on `fes`. Port files live
under `fes/` and in `rtl/fes_*`; every edit to an upstream file is marked
`FES:` with its reason.

## Not a plain fork

Upstream's history holds Nintendo's boot ROM as a source file, and builds made with
it. `master` here is upstream's history without that file and upstream's
built cores (`releases/*.rbf`), rewritten by `fes/mirror.sh`:
the same commits, authors and dates under new ids, each ending with the id of
the upstream commit it came from. Commits on `fes` from before the rewrite end
with their old id.

## Files left out, because no licence was found for them

Upstream has no root licence file and many files without a header. Most of
those are published under GPL version 3 in MiSTer-devel's SGB_MiSTer, which
the same maintainer keeps; `fes/port.toml` names the source of each. The rest
are not compiled here and were deleted from this branch:

| Upstream file | Here |
| --- | --- |
| `rtl/lcd.v`, `rtl/lcd_color_lut.mif` | `rtl/fes_lcd.sv`, our own LCD stage |
| `rtl/speedcontrol.vhd` | `rtl/fes_speed.sv`, our own clock enables |
| `rtl/sgb.v` | no Super Game Boy; `rtl/fes_joypad.sv` is the joypad matrix it held |
| `rtl/dpram.vhd`, `rtl/spram.vhd` | `rtl/fes_ram.sv`, inferred block RAMs |
| `rtl/ig_kb.sv`, `rtl/workboy.sv`, `rtl/megaduck_laptop.sv` | none: no keyboard accessories or MegaDuck laptop |

The LCD stage, the clock enables and the joypad matrix were written from the
Game Boy's published documentation and the way the core uses them, without
reading upstream's files. `dpram.vhd` was only a wrapper around Altera's
`altsyncram`.

`rtl/cart.v`, `rtl/hdma.v`, `rtl/megaswizzle.sv`, `rtl/reg_savestates.vhd` and
`mappers.v`, `megaduck.v` and `tama.v` in `rtl/mappers/` differ between the two
repositories. This port took SGB_MiSTer's and fitted them to the rest:

- `cart.v` keeps the cartridge's RAM (128 KB) in block RAM, where newer
  upstream has it in SDRAM. The SDRAM then holds only the ROM. The RAM starts
  at FF for each cartridge loaded.
- `hdma.v` has a new copy engine for this `gb.v`, which works on the edges of
  the CPU's bus clock and stops the CPU by `hdma_rd` alone. H-blank DMA does
  not look for H-blank in HALT, as on the real machine: a line that passes in
  HALT gets no block, where upstream copies one as the CPU wakes.
- `megaswizzle.sv` gains the MegaDuck's sound register differences (swapped
  halves, NR32's volume order, NR33 and NR34 swapped), from GBDK-2020's
  MegaDuck `hardware.h`.
- `tama.v` acts once per write, as `gb.v` holds the write for the whole cycle.

## Changes from upstream

- LCD stage (`rtl/fes_lcd.sv`): FES scales and places the picture itself, so
  the core gives the shell its native 160x144 picture and 10:9 shape, with no
  `video_mixer` or `video_freak`. The raster never stops and follows the video
  unit about a line behind. The file's header says how it treats an LCD that is
  switched off, fast forward and pause. The menu has four built-in palettes for
  the Game Boy in place of palette files, and no screen shadow, colour LUT,
  buffer, scandoubler, scale, analog width or ARC options.
- No savestates or rewind, and no DDRAM: `DDRAM_*` are tied off, `ddram`,
  `savestate_ui`, `gb_savestates` and `gb_statemanager` are not built, and the
  "savestate registers" upstream resets the core from are constants
  (`rtl/fes_ssreg.sv`, `rtl/bus_savestates.vhd`).
- Boot ROMs: the built-in ones only, SameBoy's (MIT), as a Verilog ROM that
  `fes/make_boot_rom.py` writes from `BootROMs/cgb_boot.mif`. Fast boot and the
  GBA mode are kept. FES ships no Nintendo boot ROM.
- No gated clocks. Upstream clocks the work, video and high RAMs with
  `clk_sys & ce_cpu`, whose edge comes at the start of the enabled clock. Here
  they run on the 67 MHz clock, whose edge in the middle of the enabled clock
  reads the same address and leaves half a `clk_sys` period on either side.
- SDRAM: upstream's controller at its CAS latency 2 and 67.1 MHz
  (`fes/sdram.toml`). It drives `SDRAM_DQ` from a registered word and enable,
  as Quartus Pro drives no inout procedurally. It waits two clocks between
  ACTIVE and READ or WRITE where upstream waits one (14.9 ns): the DE25's chip
  asks for 18 ns, and for 42 ns before the auto precharge. It also refreshes
  the chip before it sets the mode register.
- Fast forward (`rtl/fes_speed.sv`) runs at the core's full rate of one clock a
  half dot and waits for the SDRAM on each read from the cartridge's ROM.
- Quartus Pro (the DE25's toolchain) is stricter than Quartus Standard: nets
  and variables are declared before their first use (Warning 16746), registers
  with an initial value sit at module scope (Warning 16754), only variables are
  assigned procedurally, and VHDL packages come first in the `.qip` files.
- Quartus Pro also makes a selector of each net the mappers share and ignores
  its `tri0` or `tri1` pull: with no mapper driving it, such a net carries the
  value of one that is not selected. `rtl/mappers/mappers.v` therefore reads
  each only while a mapper drives it, and gives the pull's value otherwise.
- `Gameboy.sdc` keeps only the derives. Upstream's multicycle paths are not
  used; the port's own constraints are in `fes/port.sdc`, if there are any.
- Pad: FES names a pad's buttons by place: A is the bottom one, B the right, X the
  left and Y the top. The `jn` line puts A on the right button and B
  on the bottom one, so B is left of A as on a real Game Boy. Fast forward is X.
