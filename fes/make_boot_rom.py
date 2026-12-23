#!/usr/bin/env python3
# Writes rtl/fes_boot_rom.sv from BootROMs/cgb_boot.mif, the Game Boy Color,
# Game Boy and Super Game Boy boot ROMs that upstream builds from
# BootROMs/src (SameBoy's, MIT). Run from the root of the repository.
#
# Copyright (c) 2026 the FES project
# SPDX-License-Identifier: GPL-3.0-or-later
import re
from pathlib import Path

DEPTH = 0xA00  # Game Boy Color at 000, Game Boy at 900; the port has no Super Game Boy

text = Path("BootROMs/cgb_boot.mif").read_text()
rom = {}
for line in text.split("CONTENT BEGIN", 1)[1].splitlines():
    match = re.match(r"\s*([0-9A-F]+)\s*:\s*([0-9A-F ]+);", line)
    if match:
        base = int(match[1], 16)
        for offset, value in enumerate(match[2].split()):
            rom[base + offset] = int(value, 16)
assert set(range(DEPTH)) <= set(rom), "the .mif does not list every address"

notice = Path("BootROMs/src/cgb_boot.asm").read_text().splitlines()
notice = [line[1:] for line in notice[: next(i for i, l in enumerate(notice) if not l.startswith(";"))]]
assert notice[0] == "MIT License" and "Copyright" in notice[2]

out = ["//", "// fes_boot_rom.sv", "//",
       "// The boot ROMs: the Game Boy Color's at 000-8FF, the Game Boy's at 900-9FF.",
       "// Written by fes/make_boot_rom.py from BootROMs/cgb_boot.mif; do not edit.", "//",
       "// SPDX-License-Identifier: MIT", "//"]
out += [("// " + line).rstrip() for line in notice]
out += ["//", "", "module fes_boot_rom", "(", "\tinput             clk,",
        "\tinput      [11:0] addr,", "\toutput reg  [7:0] dout", ");", "",
        f"reg [7:0] rom[{DEPTH}];", "", "always @(posedge clk) dout <= rom[addr];", "",
        "initial begin"]
for base in range(0, DEPTH, 8):
    out.append("\t" + " ".join(f"rom[{a}] = 8'h{rom[a]:02X};" for a in range(base, base + 8)))
out += ["end", "", "endmodule", ""]
Path("rtl/fes_boot_rom.sv").write_text("\n".join(out))
