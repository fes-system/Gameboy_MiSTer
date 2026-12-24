//
// fes_speed.sv
//
// The clock enables: normal speed, fast forward and pause.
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

// clk_sys is 33.55 MHz, eight clocks per dot of the 4.19 MHz Game Boy. A dot
// has two halves: ce and ce_2x open the first, ce_n and ce_2x the second.
//
//   normal         4 clocks a half
//   fast forward   1 clock a half, four times the speed. While the SDRAM
//                  fetches a byte of the cartridge's ROM, a half waits for it
//                  (mem_wait), which makes one half in a bus cycle 4 clocks:
//                  2.9 times the speed, or 2.3 with the CPU at double speed.
//
// The core refreshes the SDRAM on bus cycles that need no read. While it is
// paused, or idle long enough otherwise (idle), refresh asks for one at the
// chip's rate of 8192 in 64 ms.
module fes_speed
(
	input      clk_sys,
	input      pause,
	input      speedup,
	input      mem_wait,
	input      idle,

	output reg ce      = 0,
	output reg ce_n    = 0,
	output reg ce_2x   = 0,
	output reg refresh = 0
);

reg       half   = 0;    // the half that comes next
reg [2:0] cnt    = 0;    // clocks since the last one opened
reg       paused = 0;
reg [4:0] resume = 0;    // clocks since the pause ended

// An enable is registered: the core acts on it a clock after this decision.
wire step = !paused && (speedup ? !mem_wait : cnt >= 3'd3);

always @(posedge clk_sys) begin
	ce    <= 0;
	ce_n  <= 0;
	ce_2x <= 0;

	if (step) begin
		cnt   <= 0;
		half  <= ~half;
		ce    <= ~half;
		ce_n  <= half;
		ce_2x <= 1;
	end
	else if (~&cnt) cnt <= cnt + 1'd1;

	// Pause between dots. A resume waits, so that a refresh under way ends
	// before the first bus cycle.
	if (step & half & pause) paused <= 1;
	if (paused) begin
		resume <= pause ? 5'd0 : resume + 1'd1;
		if (&resume & ~pause) paused <= 0;
	end
end

reg [7:0] rcnt = 0;
always @(posedge clk_sys) begin
	rcnt <= rcnt + 1'd1; // 7.6 us
	refresh <= (idle || (paused && pause)) && (rcnt[7:2] == 0);
end

endmodule
