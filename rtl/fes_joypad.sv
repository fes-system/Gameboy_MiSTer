//
// fes_joypad.sv
//
// The joypad matrix behind the P1 register (FF00).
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

// P14 (p54[0]) low selects the direction keys and P15 (p54[1]) low the
// buttons. A pressed key of a selected group pulls its line low, so with both
// groups selected a line is low when either of its two keys is pressed.
module fes_joypad
(
	input        clk_sys,
	input  [7:0] joystick, // Start, Select, B, A, Up, Down, Left, Right
	input  [1:0] p54,
	output [3:0] p1
);

reg [7:0] keys;
always @(posedge clk_sys) keys <= joystick;

// P10 Right / A, P11 Left / B, P12 Up / Select, P13 Down / Start
wire [3:0] directions = {keys[2], keys[3], keys[1], keys[0]};
wire [3:0] buttons    = keys[7:4];

assign p1 = ~(({4{~p54[0]}} & directions) | ({4{~p54[1]}} & buttons));

endmodule
