//
// fes_ram.sv
//
// The core's block RAMs, in the forms Agilex 5 has.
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

// One port. The write is gated by the caller; the read is a register, and
// what it shows in the clock after a write is not used by any caller.
module fes_ram #(parameter AW = 8, DW = 8)
(
	input               clk,
	input      [AW-1:0] addr,
	input               we,
	input      [DW-1:0] din,
	output reg [DW-1:0] dout
);

(* ramstyle = "no_rw_check" *) reg [DW-1:0] mem[2**AW];

// Known contents for simulation; a block RAM powers up as zeros.
integer i;
initial for (i = 0; i < 2**AW; i = i + 1) mem[i] = '0;

always @(posedge clk) begin
	if (we) mem[addr] <= din;
	dout <= mem[addr];
end

endmodule

// Two ports on one clock, each reading and writing.
module fes_ram2 #(parameter AW = 8, DW = 8)
(
	input               clk,

	input      [AW-1:0] a_addr,
	input               a_we,
	input      [DW-1:0] a_din,
	output reg [DW-1:0] a_dout,

	input      [AW-1:0] b_addr,
	input               b_we,
	input      [DW-1:0] b_din,
	output reg [DW-1:0] b_dout
);

(* ramstyle = "no_rw_check" *) reg [DW-1:0] mem[2**AW];

always @(posedge clk) begin
	if (a_we) mem[a_addr] <= a_din;
	a_dout <= mem[a_addr];
end

always @(posedge clk) begin
	if (b_we) mem[b_addr] <= b_din;
	b_dout <= mem[b_addr];
end

endmodule
