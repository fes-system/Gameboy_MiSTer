//
// fes_ssreg.sv
//
// The reset value of a group of registers, where upstream has a savestate register.
//
// Part of the FES port of Gameboy_MiSTer, written for it from the Game Boy's
// published hardware documentation (Pan Docs) and the interfaces of the
// core around it.
//
// Copyright (c) 2026 the FES project
// SPDX-License-Identifier: GPL-3.0-or-later
//
// This source file is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published
// by the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This source file is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

// Upstream resets its registers from "savestate registers", which hold either
// the reset value or the value a savestate loads. The FES port has no
// savestates, so what is left is the reset value. The ports are those of the
// VHDL entity that upstream's Verilog instantiates under this name; the VHDL
// files use eReg_Savestate in bus_savestates.vhd, cut down the same way.
module eReg_SavestateV #(
	parameter        index = 0,
	parameter        Adr   = 0,
	parameter        upper = 0,
	parameter        lower = 0,
	parameter [63:0] def   = 64'd0
)
(
	input                clk,
	input         [63:0] BUS_Din,
	input          [9:0] BUS_Adr,
	input                BUS_wren,
	input                BUS_rst,
	output        [63:0] BUS_Dout,
	input  [upper:lower] Din,
	output [upper:lower] Dout
);

assign BUS_Dout = 64'd0;
assign Dout     = def[upper:lower];

endmodule
