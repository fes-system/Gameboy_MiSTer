// FES: this is SGB_MiSTer's file (GPL-3.0), fitted to this gb.v, which stops the
// CPU by hdma_rd alone and gives the edges of the CPU's bus clock (PHI) and of
// the 2 MHz one the copy runs on. The copy engine below the register writes is
// rewritten for that; see fes/README.md.
module hdma(
	input  reset,
	input  clk,
	input  ce, // 4 or 8 Mhz cpu clock
	input  speed,  // cpu speed mode use for amount of byte cycles
	
	// cpu register interface
	input        sel_reg,
	input  [3:0] addr,
	input        wr,
	output [7:0] dout,
	input  [7:0] din,
	
	// FES: where a CPU bus cycle starts, also in HALT, and the rising edge of the
	// 2 MHz copy clock
	input        cpu_cycle_ce,
	input        hdma_phi_r_ce,
	input        cpu_halt_n,

	input [1:0] lcd_mode, 
	
	// dma connection
	output reg hdma_rd, // FES: also stops the CPU
	output [15:0] hdma_source_addr,
	output [15:0] hdma_target_addr,

	// savestates              
	input  [63:0] SaveStateBus_Din, 
	input  [9:0]  SaveStateBus_Adr, 
	input         SaveStateBus_wren,
	input         SaveStateBus_rst, 
	output [63:0] SaveStateBus_Dout
);

assign SaveStateBus_Dout = 64'd0; // FES: no savestates

// ff51-ff55 HDMA1-5 (GBC)
reg [11:0] hdma_source;  // ff51, ff52 only top 4 bits used
reg [8:0]  hdma_target;  // ff53 only lowest 5 bits used, ff54 only top 4 bits used

reg        hdma_mode;    // ff55 bit 7 - 0 = General Purpose DMA / 1 = H-Blank DMA
reg        hdma_enabled; // ff55 !bit 7 when read
reg [7:0]  hdma_length;  // ff55 bit 6:0 - dma transfer length (hdma_length+1)*16 bytes
reg [3:0] byte_cnt;  // 16bytes

assign hdma_source_addr = {        hdma_source, byte_cnt };
assign hdma_target_addr = { 3'b100,hdma_target, byte_cnt };

// FES: the copy, one byte per cycle of the 2 MHz clock in either CPU speed. It
// takes the bus over when a CPU bus cycle starts, after one bus cycle of
// preparation, and gives it back at the end of a block of 16 bytes (H-blank
// DMA) or of the last one (general DMA). The CPU's bus clock runs on, so the
// CPU resumes where it was in its own cycle.
//
// H-blank DMA looks for the start of H-blank once per CPU bus cycle, and stops
// looking in HALT. So a line whose H-blank passes in HALT gets no block, and a
// CPU that wakes in H-blank gets one only if it went into HALT outside it. The
// first cycle of HALT still counts: a block due there waits for the CPU to wake.
reg       block_due;   // H-blank DMA: a block waits for the CPU's next bus cycle
reg       old_hblank;  // at the last look
reg       old_halt_n;
reg [1:0] prepare;     // 2 MHz cycles left before the first byte

wire      copying = hdma_rd & (prepare == 0);
wire      hblank  = (lcd_mode == 2'b00);
wire      looking = cpu_halt_n | old_halt_n;
wire      start   = ~hdma_mode | block_due | (looking & hblank & ~old_hblank);

always @(posedge clk) begin
	if(reset) begin
		hdma_enabled <= 1'b0;
		hdma_source  <= 12'hFFF;
		hdma_target  <= 9'h1FF;
		hdma_rd      <= 1'b0;
		hdma_mode    <= 1'b0;
		hdma_length  <= 8'd0;
		byte_cnt     <= 4'd0;
		block_due    <= 1'b0;
		old_hblank   <= 1'b0;
		old_halt_n   <= 1'b1;
		prepare      <= 2'd0;
	end
	else begin
		if (cpu_cycle_ce) begin
			old_halt_n <= cpu_halt_n;
			if (looking) old_hblank <= hblank;
			if (hdma_enabled & ~hdma_rd & start) begin
				hdma_rd   <= cpu_halt_n;
				block_due <= ~cpu_halt_n;
				prepare   <= speed ? 2'd1 : 2'd2;
			end
		end

		if (hdma_rd & hdma_phi_r_ce) begin
			if (!copying) prepare <= prepare - 1'd1;
			else begin
				byte_cnt <= byte_cnt + 1'b1;
				if (&byte_cnt) begin
					hdma_source <= hdma_source + 1'b1;
					hdma_target <= hdma_target + 1'b1;
					hdma_length <= hdma_length - 1'd1;
					if (hdma_length == 0) hdma_enabled <= 1'b0;
					if (hdma_length == 0 || hdma_mode) hdma_rd <= 1'b0;
				end
			end
		end

		if(ce && sel_reg && wr) begin
			case (addr)
				4'd1: hdma_source[11:4] <= din;
				4'd2: hdma_source[3:0]  <= din[7:4];
				4'd3: hdma_target[8:4]  <= din[4:0];
				4'd4: hdma_target[3:0]  <= din[7:4];
			 
				// writing the hdma register engages the dma engine
				4'h5: begin
							hdma_length <= {1'b0,din[6:0]};
							if (hdma_mode == 1 && hdma_enabled && !din[7]) begin  //terminate an active H-Blank transfer by writing zero to Bit 7 of FF55
								hdma_enabled <= 1'b0;
							end else begin															  //normal trigger
								hdma_enabled <= 1'b1;
								hdma_mode <= din[7];
								byte_cnt <= 4'd0;
								block_due <= hblank; // the first block at once in H-blank, or with the LCD off
							end
						end
				default: ;
			endcase
		end
	end
end

assign dout = (sel_reg && addr==4'd5) ? {~hdma_enabled, hdma_length[6:0]} : 8'hFF;

endmodule
