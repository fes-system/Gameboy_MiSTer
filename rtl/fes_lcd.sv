//
// fes_lcd.sv
//
// The LCD: takes the Game Boy's pixels as its video unit makes them and gives
// a steady 160x144 raster.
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

// The picture
//
// The video unit's lines are 456 dots and its frames 154 lines, but its
// pixels come at uneven moments within a line, and it stops whenever a game
// switches the LCD off. The raster here has the same 456x154 shape and never
// stops. It follows the video unit about a line behind, reading each line
// just after it was written, so a picture is shown in the frame it is drawn.
//
// Two banks of memory hold the frame being drawn and the one before. The
// raster keeps to one bank for a whole frame, and the video unit never starts
// a frame in the bank the raster is showing. That keeps a frame whole in fast
// forward too, where frames are drawn faster than they are shown, and leaves
// the previous frame at hand for the frame blend.
//
// Keeping step
//
// The raster has 153 lines of its own and then waits for the video unit to
// reach line 1, which comes one line later when the two are in step. When it
// comes later than that, because a game has switched the LCD off and on, the
// raster waits, up to two frames. With nothing to wait for (LCD off, paused,
// fast forward), it goes on after its 154 lines. The active picture always
// has the same shape; only the vertical blank varies.
//
// LCD off
//
// A switched off LCD is white. The first frame after it is switched on is not
// shown, as on the real screen, which stays white for it. A Game Boy Color's
// screen keeps the last picture over a short pause, so there it stays for up
// to two frames before the white.
module fes_lcd
(
	input             clk_sys,

	// video unit
	input             ce,          // one dot
	input             lcd_on,
	input             lcd_clkena,  // a pixel is on lcd_data
	input      [14:0] lcd_data,    // colour (Game Boy Color) or shade in [1:0]
	input       [1:0] lcd_mode,    // STAT's mode: 1 vertical blank, 2 line start

	input             isGBC,
	input             paused,
	input             fast,        // fast forward

	// settings
	input       [1:0] palette,
	input             invert,
	input             frame_blend,
	input             raw_colors,

	// picture, one pixel per ce_pix
	output reg        ce_pix = 0,
	output reg  [7:0] r,
	output reg  [7:0] g,
	output reg  [7:0] b,
	output reg        de = 0,
	output reg        hs = 0,
	output reg        vs = 0
);

localparam WIDTH      = 160;
localparam HEIGHT     = 144;
localparam LINE_DOTS  = 456;
localparam OWN_LINES  = 153;  // the raster's own lines when it follows
localparam WAIT_LINES = 330;  // the longest wait for the video unit

///////////////////////////  VIDEO UNIT SIDE  ///////////////////////////

reg        wr_bank    = 0;  // the bank of the frame being drawn
reg [14:0] line_addr  = 0;  // the first pixel of the current line
reg  [7:0] wr_x       = 0;
reg  [7:0] wr_y       = 0;  // lines written
reg        in_vblank  = 1;
reg        first      = 1;  // the first frame since the LCD was switched on
reg        was_off    = 1;
reg  [1:0] old_mode   = 0;
reg        line1_tog  = 0;  // turns when the video unit starts line 1
reg        last_bank  = 0;  // the last whole frame
reg        last_valid = 0;

// The raster's side, below
reg        rd_bank    = 0;
reg        white      = 1;
reg [14:0] rd_addr    = 0;

wire        wr_ena  = lcd_clkena & lcd_on & (wr_y < HEIGHT) & (wr_x < WIDTH);
wire [14:0] wr_addr = line_addr + wr_x;

always @(posedge clk_sys) begin
	if (white) last_valid <= 0;

	if (ce) begin
		old_mode <= lcd_mode;

		if (wr_ena) wr_x <= wr_x + 1'd1;

		// A new line. Its first pixel is some eighty dots away.
		if (old_mode != 2'd2 && lcd_mode == 2'd2 && wr_x != 0 && !in_vblank) begin
			wr_x      <= 0;
			wr_y      <= wr_y + 1'd1;
			line_addr <= line_addr + 15'(WIDTH);
			if (wr_y == 0) line1_tog <= ~line1_tog;
		end

		if (!lcd_on) begin
			in_vblank <= 1;
			first     <= 1;
			was_off   <= 1;
		end
		else if (lcd_mode == 2'd1) begin
			if (!in_vblank && !first) begin
				last_bank  <= wr_bank;
				last_valid <= 1;
			end
			in_vblank <= 1;
		end
		else if (in_vblank) begin
			// a new frame
			in_vblank <= 0;
			first     <= was_off;
			was_off   <= 0;
			wr_x      <= 0;
			wr_y      <= 0;
			line_addr <= 0;
			wr_bank   <= ~rd_bank;
			if (last_bank != rd_bank) last_bank <= rd_bank;
		end
	end
end

///////////////////////////////  RASTER  ////////////////////////////////

reg [2:0] div = 0;
always @(posedge clk_sys) div <= div + 1'd1;
wire tick = &div;

reg [8:0] h = 0;
reg [8:0] v = 0;
reg       line1_old  = 0;
reg       line1_seen = 0;
reg [1:0] off_frames = 2'd2; // raster frames without a picture to show, up to 2
reg       blend      = 0;

wire line1   = line1_tog ^ line1_old;
wire waiting = (v >= OWN_LINES);
wire follow  = lcd_on & ~paused & ~fast;
wire eol     = (h == LINE_DOTS - 1);
wire start   = waiting & ((line1_seen & follow) |
                          (eol & (~follow | (v == OWN_LINES + WAIT_LINES))));

// The frame being drawn can be shown from its second line on, and whole until
// the next one starts. A paused one is shown only when it is whole.
wire show_new  = lcd_on & ~first & (in_vblank | ((wr_y != 0) & ~paused));
wire show_last = last_valid & ((lcd_on & ~first) | (isGBC & (off_frames < 2)));

always @(posedge clk_sys) begin
	line1_old <= line1_tog;
	if (!waiting)   line1_seen <= 0;
	else if (line1) line1_seen <= 1;

	if (tick) begin
		if (start) begin
			h          <= 0;
			v          <= 0;
			rd_addr    <= 0;
			line1_seen <= 0;
			rd_bank    <= show_new ? wr_bank : show_last ? last_bank : rd_bank;
			white      <= ~(show_new | show_last);
			blend      <= frame_blend & ~white & ~paused;
			if (lcd_on & ~first)      off_frames <= 0;
			else if (off_frames != 2) off_frames <= off_frames + 1'd1;
		end
		else begin
			h <= eol ? 9'd0 : h + 1'd1;
			if (eol) v <= v + 1'd1;
			if (h < WIDTH && v < HEIGHT) rd_addr <= rd_addr + 1'd1;
		end
	end
end

///////////////////////////  FRAME MEMORY  //////////////////////////////

localparam WORDS = WIDTH * HEIGHT;

(* ramstyle = "no_rw_check" *) reg [14:0] bank0[WORDS];
(* ramstyle = "no_rw_check" *) reg [14:0] bank1[WORDS];

reg [14:0] q0, q1;

always @(posedge clk_sys) begin
	if (ce & wr_ena & ~wr_bank) bank0[wr_addr] <= lcd_data;
	q0 <= bank0[rd_addr];
end

always @(posedge clk_sys) begin
	if (ce & wr_ena & wr_bank) bank1[wr_addr] <= lcd_data;
	q1 <= bank1[rd_addr];
end

///////////////////////////////  COLOURS  ///////////////////////////////

// Four shades, lightest first
function [23:0] shade_rgb(input [1:0] pal, input [1:0] shade);
	case ({pal, shade})
		// grey
		4'h0: shade_rgb = 24'hFFFFFF;
		4'h1: shade_rgb = 24'hAAAAAA;
		4'h2: shade_rgb = 24'h555555;
		4'h3: shade_rgb = 24'h000000;
		// the first Game Boy's green
		4'h4: shade_rgb = 24'h9BBC0F;
		4'h5: shade_rgb = 24'h8BAC0F;
		4'h6: shade_rgb = 24'h306230;
		4'h7: shade_rgb = 24'h0F380F;
		// Game Boy Pocket
		4'h8: shade_rgb = 24'hC4CFA1;
		4'h9: shade_rgb = 24'h8B956D;
		4'hA: shade_rgb = 24'h4D533C;
		4'hB: shade_rgb = 24'h1F1F1F;
		// Game Boy Light
		4'hC: shade_rgb = 24'h00B581;
		4'hD: shade_rgb = 24'h009A71;
		4'hE: shade_rgb = 24'h00694A;
		4'hF: shade_rgb = 24'h004F3B;
	endcase
endfunction

// A Game Boy Color pixel, blue on top. Its screen is dim and mixes the three
// colours; the weights are those of Talarubi's correction for higan.
function [23:0] color_rgb(input [14:0] c, input raw);
	reg [10:0] mr, mg, mb;
	begin
		mr = c[4:0] * 11'd26 + c[9:5] * 11'd4  + c[14:10] * 11'd2;
		mg =                   c[9:5] * 11'd24 + c[14:10] * 11'd8;
		mb = c[4:0] * 11'd6  + c[9:5] * 11'd4  + c[14:10] * 11'd22;
		if (mr > 11'd960) mr = 11'd960;
		if (mg > 11'd960) mg = 11'd960;
		if (mb > 11'd960) mb = 11'd960;
		color_rgb = raw ? {c[4:0], c[4:2], c[9:5], c[9:7], c[14:10], c[14:12]}
		                : {mr[9:2], mg[9:2], mb[9:2]};
	end
endfunction

wire [14:0] px_now  = white ? (isGBC ? 15'h7FFF : 15'd0) : rd_bank ? q1 : q0;
wire [14:0] px_prev = blend ? (rd_bank ? q0 : q1) : px_now;

reg [23:0] rgb_now, rgb_prev;
always @(posedge clk_sys) begin
	rgb_now  <= isGBC ? color_rgb(px_now,  raw_colors) ^ {24{invert}}
	                  : shade_rgb(palette, px_now[1:0]  ^ {2{invert}});
	rgb_prev <= isGBC ? color_rgb(px_prev, raw_colors) ^ {24{invert}}
	                  : shade_rgb(palette, px_prev[1:0] ^ {2{invert}});
end

function [7:0] mean(input [7:0] a, input [7:0] c);
	reg [8:0] sum;
	begin
		sum  = a + c;
		mean = sum[8:1];
	end
endfunction

always @(posedge clk_sys) begin
	ce_pix <= tick;
	if (tick) begin
		de <= (h < WIDTH) && (v < HEIGHT);
		hs <= (h >= 200) && (h < 232);
		vs <= (v >= 146) && (v < 149);
		r  <= mean(rgb_now[23:16], rgb_prev[23:16]);
		g  <= mean(rgb_now[15:8],  rgb_prev[15:8]);
		b  <= mean(rgb_now[7:0],   rgb_prev[7:0]);
	end
end

endmodule
