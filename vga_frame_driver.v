module vga_frame_driver(

input clk,
input rst,

input [7:0] keeper_x,
input keeper_diving,
input dive_right,
input [6:0] keeper_y,
input keeper_active,

// Moving soccer ball inputs
input [7:0] ball_x,
input [6:0] ball_y,
input ball_active,

input [2:0] score,
input [2:0] round,
input [1:0] shot_power,
input shot_charging,
input show_result,
input [1:0] shot_result,
input game_over,

output active_pixels, // is on when we're in the active draw space
output frame_done, // is on when we're done writing 640*480

// NOTE x and y that are passed out go greater than 640 for x and 480 for y as those signals need to be sent for hsync and vsync
output [9:0]x, // current x 
output [9:0]y, // current y - 10 bits = 1024 ... a little bit more than we need

//////////// VGA //////////
output		          		VGA_BLANK_N,
output		          		VGA_CLK,
output		          		VGA_HS,
output reg	     [7:0]		VGA_B,
output reg	     [7:0]		VGA_G,
output reg	     [7:0]		VGA_R,
output		          		VGA_SYNC_N,
output		          		VGA_VS,

/* access ports to the frame we draw from */
input [14:0] the_vga_draw_frame_write_mem_address,
input [23:0] the_vga_draw_frame_write_mem_data,
input the_vga_draw_frame_write_a_pixel

);

/* MEMORIES -------------------------------- */
/* signals that will be combinationally swapped in each cycle - this is the double buffer */
reg [1:0] wr_id;
reg [15:0] write_buf_mem_address;
reg [23:0] write_buf_mem_data;
reg write_buf_mem_wren;
reg [23:0] read_buf_mem_q;
reg [15:0] read_buf_mem_address;

/* MEMORY to STORE a the framebuffers.  Problem is the FPGA's on-chip memory can't hold an entire frame 640*480 , so some
form of compression is needed. */
reg [15:0] frame_buf_mem_address0;
reg [23:0] frame_buf_mem_data0;
reg frame_buf_mem_wren0;
wire [23:0]frame_buf_mem_q0;
/* Our reduced RESOLUTION 160 by 120 needs a memory of 19,200 words each 24 bits wide - This memory is 24-bit words of size 32768 spots */
vga_frame vga_memory0(
	frame_buf_mem_address0,
	clk,
	frame_buf_mem_data0,
	frame_buf_mem_wren0,
	frame_buf_mem_q0);
	
reg [15:0] frame_buf_mem_address1;
reg [23:0] frame_buf_mem_data1;
reg frame_buf_mem_wren1;
wire [23:0]frame_buf_mem_q1;
/* Our reduced RESOLUTION 160 by 120 needs a memory of 19,200 words each 24 bits wide - This memory is 24-bit words of size 32768 spots */
vga_frame vga_memory1(
	frame_buf_mem_address1,
	clk,
	frame_buf_mem_data1,
	frame_buf_mem_wren1,
	frame_buf_mem_q1);

/* This is the frame that is written to and readfrom into the double buffering */
reg [15:0] the_vga_draw_frame_mem_address;
reg [23:0] the_vga_draw_frame_mem_data;
reg the_vga_draw_frame_mem_wren;
wire [23:0] the_vga_draw_frame_mem_q;

/* Our reduced RESOLUTION 160 by 120 needs a memory of 19,200 words each 24 bits wide - This memory is 24-bit words of size 32768 spots */
/* This is the main memory to write to */
vga_frame the_vga_draw_frame(
	the_vga_draw_frame_mem_address,
	clk,
	the_vga_draw_frame_mem_data,
	the_vga_draw_frame_mem_wren,
	the_vga_draw_frame_mem_q);
/* ALWAYS block writes to the memory or otherwise is just being read into the framebuffer */
always @(*)
begin
	/* writing from external code */
	if (the_vga_draw_frame_write_a_pixel == 1'b1) 
	begin
		the_vga_draw_frame_mem_address = the_vga_draw_frame_write_mem_address;
		the_vga_draw_frame_mem_data = the_vga_draw_frame_write_mem_data;
		the_vga_draw_frame_mem_wren = 1'b1;
	end
	else
	begin
		/* just reading */
		the_vga_draw_frame_mem_address = (x/PIXEL_VIRTUAL_SIZE) * VIRTUAL_PIXEL_HEIGHT + (y/PIXEL_VIRTUAL_SIZE);
		the_vga_draw_frame_mem_data = 14'd0;
		the_vga_draw_frame_mem_wren = 1'b0;	
	end
end

reg [7:0]S;
reg [7:0]NS;

parameter 
	START 			= 8'd0,
	// W2M is write to memory
	W2M_DONE 		= 8'd4, // skipped since using mif file
	// The RFM = READ_FROM_MEMOERY reading cycles
	RFM_INIT_START 	= 8'd5,
	RFM_INIT_WAIT 	= 8'd6,
	RFM_DRAWING 	= 8'd7,
	ERROR 			= 8'hFF;

parameter MEMORY_SIZE = 16'd19200; // 160*120 // Number of memory spots ... highly reduced since memory is slow
parameter PIXEL_VIRTUAL_SIZE = 16'd4; // Pixels per spot - therefore 4x4 pixels per memory location

/* ACTUAL VGA RESOLUTION */
parameter VGA_WIDTH = 16'd640; 
parameter VGA_HEIGHT = 16'd480;

/* Our reduced RESOLUTION 160 by 120 needs a memory of 19,200 words each 24 bits wide */
parameter VIRTUAL_PIXEL_WIDTH = VGA_WIDTH/PIXEL_VIRTUAL_SIZE; // 160
parameter VIRTUAL_PIXEL_HEIGHT = VGA_HEIGHT/PIXEL_VIRTUAL_SIZE; // 120

vga_driver the_vga(
.clk(clk),
.rst(rst),

.vga_clk(VGA_CLK),

.hsync(VGA_HS),
.vsync(VGA_VS),

.active_pixels(active_pixels),
.frame_done(frame_done),

.xPixel(x),
.yPixel(y),

.VGA_BLANK_N(VGA_BLANK_N),
.VGA_SYNC_N(VGA_SYNC_N)
);

// -----------------------------------------
// SOCCER BALL GRAPHICS
// -----------------------------------------

// Delay the screen coordinates by one clock
// to align the overlay with framebuffer reads.

reg [9:0] x_pixel_d;
reg [9:0] y_pixel_d;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        x_pixel_d <= 10'd0;
        y_pixel_d <= 10'd0;
    end
    else begin
        x_pixel_d <= x;
        y_pixel_d <= y;
    end
end

// -----------------------------------------
// GOALKEEPER GRAPHICS
// -----------------------------------------

// Animated keeper sprite uses the original arcade art dimensions.
wire keeper_arms = virtual_x >= keeper_x-7 && virtual_x <= keeper_x+7 &&
                   virtual_y >= 36 && virtual_y <= 41;
wire keeper_torso = virtual_x >= keeper_x-3 && virtual_x <= keeper_x+3 &&
                    virtual_y >= 34 && virtual_y <= 43;
wire keeper_head = virtual_x >= keeper_x-2 && virtual_x <= keeper_x+2 &&
                   virtual_y >= 29 && virtual_y <= 33;
wire keeper_shorts = virtual_x >= keeper_x-3 && virtual_x <= keeper_x+3 &&
                     virtual_y >= 44 && virtual_y <= 46;
wire keeper_legs = ((virtual_x >= keeper_x-3 && virtual_x <= keeper_x-1) ||
                    (virtual_x >= keeper_x+1 && virtual_x <= keeper_x+3)) &&
                   virtual_y >= 47 && virtual_y <= 51;
wire keeper_gloves = ((virtual_x >= keeper_x-9 && virtual_x <= keeper_x-7) ||
                      (virtual_x >= keeper_x+7 && virtual_x <= keeper_x+9)) &&
                     virtual_y >= 36 && virtual_y <= 39;
// Horizontal diving silhouette: body stretched in the direction of the dive.
// Uses the same orange kit; the dive pose replaces the standing sprite.
wire signed [10:0] dive_dx = $signed({3'b000,virtual_x}) - $signed({3'b000,keeper_x});
wire signed [10:0] dive_front = dive_right ? dive_dx : -dive_dx;
wire dive_body = (dive_dx >= -11'sd7 && dive_dx <= 11'sd7) &&
                 (virtual_y >= 39 && virtual_y <= 43);
wire dive_head = (dive_front >= 11'sd4 && dive_front <= 11'sd8) &&
                 (virtual_y >= 36 && virtual_y <= 40);
wire dive_gloves = (dive_front >= 11'sd9 && dive_front <= 11'sd13) &&
                   (virtual_y >= 39 && virtual_y <= 42);
wire dive_legs = (dive_front >= -11'sd14 && dive_front <= -11'sd8) &&
                 (virtual_y >= 41 && virtual_y <= 44);
wire keeper_pixel = keeper_diving ?
    (dive_body || dive_head || dive_gloves || dive_legs) :
    (keeper_arms || keeper_torso || keeper_head || keeper_shorts || keeper_legs || keeper_gloves);

// Convert VGA coordinates into virtual pixels.
// The framebuffer uses 4 x 4 VGA pixel blocks.

wire [7:0] virtual_x = x_pixel_d[9:2];
wire [7:0] virtual_y = y_pixel_d[9:2];

// Calculate distance between current pixel
// and the center of the soccer ball.

wire signed [9:0] dx =
    $signed({2'b00, virtual_x}) -
    $signed({2'b00, ball_x});

wire signed [9:0] dy =
    $signed({2'b00, virtual_y}) -
    $signed({3'b000, ball_y});

// Absolute distances

wire [9:0] abs_dx = dx[9] ? -dx : dx;
wire [9:0] abs_dy = dy[9] ? -dy : dy;

// Small circular/diamond-shaped ball.
// Approximately 5 virtual pixels wide.

wire ball_pixel =
    ((abs_dy == 0) && (abs_dx <= 2)) ||
    ((abs_dy == 1) && (abs_dx <= 1)) ||
    ((abs_dy == 2) && (abs_dx == 0));
	 
// =============================================
// VGA SCOREBOARD GRAPHICS
// =============================================

// Scoreboard background panel
wire scoreboard_panel =
    (virtual_x >= 8'd5) &&
    (virtual_x <= 8'd70) &&
    (virtual_y >= 8'd7) &&
    (virtual_y <= 8'd28);

// Five scoreboard slots across the screen.
// Each slot has a unique number from 1 to 5.

reg [2:0] slot_number;

always @(*) begin

    if (virtual_x >= 23 && virtual_x <= 29)
        slot_number = 3'd1;

    else if (virtual_x >= 32 && virtual_x <= 38)
        slot_number = 3'd2;

    else if (virtual_x >= 41 && virtual_x <= 47)
        slot_number = 3'd3;

    else if (virtual_x >= 50 && virtual_x <= 56)
        slot_number = 3'd4;

    else if (virtual_x >= 59 && virtual_x <= 65)
        slot_number = 3'd5;

    else
        slot_number = 3'd0;

end

// Top row: goals scored
wire goal_slot =
    (slot_number != 3'd0) &&
    (virtual_y >= 8'd11) &&
    (virtual_y <= 8'd15);

// Bottom row: rounds completed
wire round_slot =
    (slot_number != 3'd0) &&
    (virtual_y >= 8'd20) &&
    (virtual_y <= 8'd24);

// Active score indicators
wire goal_filled =
    goal_slot && (score >= slot_number);

wire round_filled =
    round_slot && (round >= slot_number);

// Draw a simple G label
wire g_label =
    (
        (virtual_x == 11 &&
         virtual_y >= 10 && virtual_y <= 16) ||

        (virtual_y == 10 &&
         virtual_x >= 11 && virtual_x <= 15) ||

        (virtual_y == 16 &&
         virtual_x >= 11 && virtual_x <= 15) ||

        (virtual_y == 13 &&
         virtual_x >= 13 && virtual_x <= 15) ||

        (virtual_x == 15 &&
         virtual_y >= 13 && virtual_y <= 16)
    );

// Draw a simple R label
wire r_label =
    (
        (virtual_x == 11 &&
         virtual_y >= 19 && virtual_y <= 25) ||

        (virtual_y == 19 &&
         virtual_x >= 11 && virtual_x <= 14) ||

        (virtual_y == 22 &&
         virtual_x >= 11 && virtual_x <= 14) ||

        (virtual_x == 15 &&
         virtual_y >= 20 && virtual_y <= 21) ||

        (virtual_x == 13 && virtual_y == 23) ||
        (virtual_x == 14 && virtual_y == 24) ||
        (virtual_x == 15 && virtual_y == 25)
    );

wire scoreboard_label = g_label || r_label;

// Power meter near bottom left: outline and three charge segments.
// The meter is visible throughout play, and fills while KEY1 is held.
wire meter_panel = (virtual_x >= 8'd8 && virtual_x <= 8'd47 &&
                    virtual_y >= 8'd103 && virtual_y <= 8'd115);
wire meter_border = meter_panel &&
    ((virtual_x == 8'd8) || (virtual_x == 8'd47) ||
     (virtual_y == 8'd103) || (virtual_y == 8'd115));
wire meter_segment = (virtual_y >= 8'd106 && virtual_y <= 8'd112) &&
  (((virtual_x >= 8'd11 && virtual_x <= 8'd20) && shot_power >= 2'd1) ||
   ((virtual_x >= 8'd22 && virtual_x <= 8'd32) && shot_power >= 2'd2) ||
   ((virtual_x >= 8'd34 && virtual_x <= 8'd44) && shot_power >= 2'd3));

function [4:0] arcade_font;
 input [7:0] ch;
 input [2:0] row_id;
 begin
  arcade_font = 5'b00000;
  case (ch)
   8'd32: case (row_id)
    default: arcade_font = 5'b00000;
   endcase
   8'd33: case (row_id)
    3'd0: arcade_font = 5'b00100;
    3'd1: arcade_font = 5'b00100;
    3'd2: arcade_font = 5'b00100;
    3'd3: arcade_font = 5'b00100;
    3'd4: arcade_font = 5'b00100;
    3'd6: arcade_font = 5'b00100;
    default: arcade_font = 5'b00000;
   endcase
   8'd65: case (row_id)
    3'd0: arcade_font = 5'b01110;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b10001;
    3'd3: arcade_font = 5'b11111;
    3'd4: arcade_font = 5'b10001;
    3'd5: arcade_font = 5'b10001;
    3'd6: arcade_font = 5'b10001;
    default: arcade_font = 5'b00000;
   endcase
   8'd67: case (row_id)
    3'd0: arcade_font = 5'b01111;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b10000;
    3'd4: arcade_font = 5'b10000;
    3'd5: arcade_font = 5'b10000;
    3'd6: arcade_font = 5'b01111;
    default: arcade_font = 5'b00000;
   endcase
   8'd69: case (row_id)
    3'd0: arcade_font = 5'b11111;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b11110;
    3'd4: arcade_font = 5'b10000;
    3'd5: arcade_font = 5'b10000;
    3'd6: arcade_font = 5'b11111;
    default: arcade_font = 5'b00000;
   endcase
   8'd70: case (row_id)
    3'd0: arcade_font = 5'b11111;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b11110;
    3'd4: arcade_font = 5'b10000;
    3'd5: arcade_font = 5'b10000;
    3'd6: arcade_font = 5'b10000;
    default: arcade_font = 5'b00000;
   endcase
   8'd71: case (row_id)
    3'd0: arcade_font = 5'b01111;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b10111;
    3'd4: arcade_font = 5'b10001;
    3'd5: arcade_font = 5'b10001;
    3'd6: arcade_font = 5'b01111;
    default: arcade_font = 5'b00000;
   endcase
   8'd73: case (row_id)
    3'd0: arcade_font = 5'b11111;
    3'd1: arcade_font = 5'b00100;
    3'd2: arcade_font = 5'b00100;
    3'd3: arcade_font = 5'b00100;
    3'd4: arcade_font = 5'b00100;
    3'd5: arcade_font = 5'b00100;
    3'd6: arcade_font = 5'b11111;
    default: arcade_font = 5'b00000;
   endcase
   8'd75: case (row_id)
    3'd0: arcade_font = 5'b10001;
    3'd1: arcade_font = 5'b10010;
    3'd2: arcade_font = 5'b10100;
    3'd3: arcade_font = 5'b11000;
    3'd4: arcade_font = 5'b10100;
    3'd5: arcade_font = 5'b10010;
    3'd6: arcade_font = 5'b10001;
    default: arcade_font = 5'b00000;
   endcase
   8'd76: case (row_id)
    3'd0: arcade_font = 5'b10000;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b10000;
    3'd4: arcade_font = 5'b10000;
    3'd5: arcade_font = 5'b10000;
    3'd6: arcade_font = 5'b11111;
    default: arcade_font = 5'b00000;
   endcase
   8'd77: case (row_id)
    3'd0: arcade_font = 5'b10001;
    3'd1: arcade_font = 5'b11011;
    3'd2: arcade_font = 5'b10101;
    3'd3: arcade_font = 5'b10101;
    3'd4: arcade_font = 5'b10001;
    3'd5: arcade_font = 5'b10001;
    3'd6: arcade_font = 5'b10001;
    default: arcade_font = 5'b00000;
   endcase
   8'd79: case (row_id)
    3'd0: arcade_font = 5'b01110;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b10001;
    3'd3: arcade_font = 5'b10001;
    3'd4: arcade_font = 5'b10001;
    3'd5: arcade_font = 5'b10001;
    3'd6: arcade_font = 5'b01110;
    default: arcade_font = 5'b00000;
   endcase
   8'd80: case (row_id)
    3'd0: arcade_font = 5'b11110;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b10001;
    3'd3: arcade_font = 5'b11110;
    3'd4: arcade_font = 5'b10000;
    3'd5: arcade_font = 5'b10000;
    3'd6: arcade_font = 5'b10000;
    default: arcade_font = 5'b00000;
   endcase
   8'd82: case (row_id)
    3'd0: arcade_font = 5'b11110;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b10001;
    3'd3: arcade_font = 5'b11110;
    3'd4: arcade_font = 5'b10100;
    3'd5: arcade_font = 5'b10010;
    3'd6: arcade_font = 5'b10001;
    default: arcade_font = 5'b00000;
   endcase
   8'd83: case (row_id)
    3'd0: arcade_font = 5'b01111;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b01110;
    3'd4: arcade_font = 5'b00001;
    3'd5: arcade_font = 5'b00001;
    3'd6: arcade_font = 5'b11110;
    default: arcade_font = 5'b00000;
   endcase
   8'd84: case (row_id)
    3'd0: arcade_font = 5'b11111;
    3'd1: arcade_font = 5'b00100;
    3'd2: arcade_font = 5'b00100;
    3'd3: arcade_font = 5'b00100;
    3'd4: arcade_font = 5'b00100;
    3'd5: arcade_font = 5'b00100;
    3'd6: arcade_font = 5'b00100;
    default: arcade_font = 5'b00000;
   endcase
   8'd86: case (row_id)
    3'd0: arcade_font = 5'b10001;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b10001;
    3'd3: arcade_font = 5'b10001;
    3'd4: arcade_font = 5'b10001;
    3'd5: arcade_font = 5'b01010;
    3'd6: arcade_font = 5'b00100;
    default: arcade_font = 5'b00000;
   endcase
   8'd89: case (row_id)
    3'd0: arcade_font = 5'b10001;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b01010;
    3'd3: arcade_font = 5'b00100;
    3'd4: arcade_font = 5'b00100;
    3'd5: arcade_font = 5'b00100;
    3'd6: arcade_font = 5'b00100;
    default: arcade_font = 5'b00000;
   endcase
   8'd48: case (row_id)
    3'd0: arcade_font = 5'b01110;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b10011;
    3'd3: arcade_font = 5'b10101;
    3'd4: arcade_font = 5'b11001;
    3'd5: arcade_font = 5'b10001;
    3'd6: arcade_font = 5'b01110;
    default: arcade_font = 5'b00000;
   endcase
   8'd49: case (row_id)
    3'd0: arcade_font = 5'b00100;
    3'd1: arcade_font = 5'b01100;
    3'd2: arcade_font = 5'b00100;
    3'd3: arcade_font = 5'b00100;
    3'd4: arcade_font = 5'b00100;
    3'd5: arcade_font = 5'b00100;
    3'd6: arcade_font = 5'b01110;
    default: arcade_font = 5'b00000;
   endcase
   8'd50: case (row_id)
    3'd0: arcade_font = 5'b01110;
    3'd1: arcade_font = 5'b10001;
    3'd2: arcade_font = 5'b00001;
    3'd3: arcade_font = 5'b00010;
    3'd4: arcade_font = 5'b00100;
    3'd5: arcade_font = 5'b01000;
    3'd6: arcade_font = 5'b11111;
    default: arcade_font = 5'b00000;
   endcase
   8'd51: case (row_id)
    3'd0: arcade_font = 5'b11110;
    3'd1: arcade_font = 5'b00001;
    3'd2: arcade_font = 5'b00001;
    3'd3: arcade_font = 5'b01110;
    3'd4: arcade_font = 5'b00001;
    3'd5: arcade_font = 5'b00001;
    3'd6: arcade_font = 5'b11110;
    default: arcade_font = 5'b00000;
   endcase
   8'd52: case (row_id)
    3'd0: arcade_font = 5'b00010;
    3'd1: arcade_font = 5'b00110;
    3'd2: arcade_font = 5'b01010;
    3'd3: arcade_font = 5'b10010;
    3'd4: arcade_font = 5'b11111;
    3'd5: arcade_font = 5'b00010;
    3'd6: arcade_font = 5'b00010;
    default: arcade_font = 5'b00000;
   endcase
   8'd53: case (row_id)
    3'd0: arcade_font = 5'b11111;
    3'd1: arcade_font = 5'b10000;
    3'd2: arcade_font = 5'b10000;
    3'd3: arcade_font = 5'b11110;
    3'd4: arcade_font = 5'b00001;
    3'd5: arcade_font = 5'b00001;
    3'd6: arcade_font = 5'b11110;
    default: arcade_font = 5'b00000;
   endcase
   default: arcade_font = 5'b00000;
  endcase
 end
endfunction

// Text is drawn as a combinational VGA overlay; the framebuffer is never rewritten.
wire result_visible = show_result && !game_over;
wire final_visible = game_over;
wire message_panel = result_visible && virtual_x >= 8'd46 && virtual_x <= 8'd113 &&
                     virtual_y >= 8'd55 && virtual_y <= 8'd77;
wire final_panel = final_visible && virtual_x >= 8'd14 && virtual_x <= 8'd146 &&
                   virtual_y >= 8'd53 && virtual_y <= 8'd99;
reg [7:0] glyph_char;
reg [2:0] glyph_row;
reg [2:0] glyph_col;
reg glyph_on;
reg [7:0] text_index;
reg [7:0] text_x;
reg [7:0] text_y;
reg [7:0] text_len;
reg [7:0] text_scale;
reg [2:0] text_line;
reg [7:0] offset_x;
reg [7:0] offset_y;
reg [4:0] glyph_bits;
always @(*) begin
 glyph_char = 8'd32;
 glyph_row = 3'd0;
 glyph_col = 3'd0;
 glyph_on = 1'b0;
 text_index = 8'd0;
 text_x = 8'd0;
 text_y = 8'd0;
 text_len = 8'd0;
 text_scale = 8'd1;
 text_line = 3'd0;
 offset_x = 8'd0;
 offset_y = 8'd0;
 glyph_bits = 5'd0;
 if (result_visible) begin
    text_x = 8'd50;
    text_y = 8'd59;
    text_len = 8'd5;
    text_scale = 8'd2;
    text_line = 3'd0;
 end else if (final_visible) begin
    if (virtual_y >= 8'd58 && virtual_y < 8'd72) begin
      text_x = 8'd50; text_y = 8'd58; text_len = 8'd9; text_scale = 8'd1; text_line = 3'd1;
    end else if (virtual_y >= 8'd76 && virtual_y < 8'd83) begin
      text_x = 8'd57; text_y = 8'd76; text_len = 8'd7; text_scale = 8'd1; text_line = 3'd2;
    end else if (virtual_y >= 8'd88 && virtual_y < 8'd95) begin
      text_x = 8'd17; text_y = 8'd88; text_len = 8'd21; text_scale = 8'd1; text_line = 3'd3;
    end
 end
 if (text_len != 0 && virtual_x >= text_x && virtual_y >= text_y) begin
   offset_x = virtual_x - text_x;
   offset_y = virtual_y - text_y;
   if (offset_x < text_len * (6 * text_scale) && offset_y < (7 * text_scale)) begin
      text_index = offset_x / (6 * text_scale);
      glyph_col = (offset_x / text_scale) % 6;
      glyph_row = offset_y / text_scale;
      case (text_line)
       3'd0: begin
          case (text_index)
           0: glyph_char = (shot_result == 2'b01) ? "G" : (shot_result == 2'b10) ? "S" : "M";
           1: glyph_char = (shot_result == 2'b01) ? "O" : (shot_result == 2'b10) ? "A" : "I";
           2: glyph_char = (shot_result == 2'b01) ? "A" : (shot_result == 2'b10) ? "V" : "S";
           3: glyph_char = (shot_result == 2'b01) ? "L" : (shot_result == 2'b10) ? "E" : "S";
           4: glyph_char = "!";
          endcase
       end
       3'd1: begin
          case (text_index)
           0: glyph_char="G"; 1: glyph_char="A"; 2: glyph_char="M";
           3: glyph_char="E"; 4: glyph_char=" "; 5: glyph_char="O";
           6: glyph_char="V"; 7: glyph_char="E"; 8: glyph_char="R";
          endcase
       end
       3'd2: begin
          case (text_index)
           0: glyph_char="S"; 1: glyph_char="C"; 2: glyph_char="O";
           3: glyph_char="R"; 4: glyph_char="E"; 5: glyph_char=" ";
           6: glyph_char=8'd48 + {5'd0,score};
          endcase
       end
       3'd3: begin
          case (text_index)
           0: glyph_char="P"; 1: glyph_char="R"; 2: glyph_char="E";
           3: glyph_char="S"; 4: glyph_char="S"; 5: glyph_char=" ";
           6: glyph_char="K"; 7: glyph_char="E"; 8: glyph_char="Y";
           9: glyph_char="0"; 10: glyph_char=" "; 11: glyph_char="T";
           12: glyph_char="O"; 13: glyph_char=" "; 14: glyph_char="R";
           15: glyph_char="E"; 16: glyph_char="S"; 17: glyph_char="T";
           18: glyph_char="A"; 19: glyph_char="R"; 20: glyph_char="T";
          endcase
       end
      endcase
      glyph_bits = arcade_font(glyph_char,glyph_row);
      if (glyph_col < 5) glyph_on = glyph_bits[4-glyph_col];
   end
 end
end

// =============================================
// FINAL VGA COLOR OUTPUT
// =============================================

always @(*) begin

    if (S == RFM_INIT_WAIT ||
        S == RFM_INIT_START ||
        S == RFM_DRAWING) begin

        // Scoreboard has highest priority
        if (active_pixels && (message_panel || final_panel)) begin
            if (glyph_on) begin
                if (final_visible) {VGA_R, VGA_G, VGA_B} = 24'hFFFFFF;
                else if (shot_result == 2'b01) {VGA_R, VGA_G, VGA_B} = 24'h62FF8E;
                else if (shot_result == 2'b10) {VGA_R, VGA_G, VGA_B} = 24'hFFE05C;
                else {VGA_R, VGA_G, VGA_B} = 24'hFF8888;
            end else {VGA_R, VGA_G, VGA_B} = 24'h142238;
        end
        else if (active_pixels && scoreboard_panel) begin

            // White letters G and R
            if (scoreboard_label) begin
                {VGA_R, VGA_G, VGA_B} = 24'hFFFFFF;
            end

            // Goals scored: green
            else if (goal_filled) begin
                {VGA_R, VGA_G, VGA_B} = 24'h00FF55;
            end

            // Completed rounds: yellow
            else if (round_filled) begin
                {VGA_R, VGA_G, VGA_B} = 24'hFFD030;
            end

            // Unfilled scoreboard slots: gray
            else if (goal_slot || round_slot) begin
                {VGA_R, VGA_G, VGA_B} = 24'h526057;
            end

            // Dark scoreboard background
            else begin
                {VGA_R, VGA_G, VGA_B} = 24'h102B22;
            end
        end

        // Power meter: a VGA overlay; no framebuffer rewrites.
        else if (active_pixels && meter_panel) begin
            if (meter_border) {VGA_R, VGA_G, VGA_B} = 24'hFFFFFF;
            else if (meter_segment)
                {VGA_R, VGA_G, VGA_B} = shot_charging ? 24'hFFE04A : 24'h45D76C;
            else {VGA_R, VGA_G, VGA_B} = 24'h163524;
        end

        // Goalkeeper: blue
        else if (keeper_active &&
                 keeper_pixel &&
                 active_pixels) begin

            if (keeper_diving && dive_gloves) {VGA_R, VGA_G, VGA_B} = 24'hE7E7E7;
            else if (keeper_diving && dive_legs) {VGA_R, VGA_G, VGA_B} = 24'hF1C59A;
            else if (keeper_diving && dive_head) {VGA_R, VGA_G, VGA_B} = 24'hF1C59A;
            else if (keeper_diving) {VGA_R, VGA_G, VGA_B} = 24'hF4B12F;
            else if (keeper_gloves) {VGA_R, VGA_G, VGA_B} = 24'hE7E7E7;
            else if (keeper_legs) {VGA_R, VGA_G, VGA_B} = 24'hF1C59A;
            else if (keeper_shorts) {VGA_R, VGA_G, VGA_B} = 24'h283D57;
            else if (keeper_head) {VGA_R, VGA_G, VGA_B} = 24'hF1C59A;
            else if (keeper_torso) {VGA_R, VGA_G, VGA_B} = 24'hF4B12F;
            else {VGA_R, VGA_G, VGA_B} = 24'hF2A12C;
        end

        // Soccer ball: white
        else if (ball_active &&
                 ball_pixel &&
                 active_pixels) begin

            {VGA_R, VGA_G, VGA_B} = 24'hFFFFFF;
        end

        // Original soccer field
        else begin

            {VGA_R, VGA_G, VGA_B} = read_buf_mem_q;

        end
    end
    else begin

        {VGA_R, VGA_G, VGA_B} = 24'hFFFFFF;
    end
end

/* -------------------------------- */
/* 	FSM to control the writing and reading of the framebuffer. */

/* Calculate NS */
always @(*)
	case (S)
		START: NS = W2M_DONE;
		W2M_DONE: 
			if (frame_done == 1'b1)
				NS = RFM_INIT_START;
			else
				NS = W2M_DONE;
	
		RFM_INIT_START: NS = RFM_INIT_WAIT;
		RFM_INIT_WAIT: 
			if (frame_done == 1'b0)
				NS = RFM_DRAWING;
			else	
				NS = RFM_INIT_WAIT;
		RFM_DRAWING:
			if (frame_done == 1'b1)
				NS = RFM_INIT_START;
			else
				NS = RFM_DRAWING;
		default:	NS = ERROR;
	endcase

always @(posedge clk or negedge rst)
begin
	if (rst == 1'b0)
	begin
			S <= START;
	end
	else
	begin
			S <= NS;
	end
end

/* 
The code goes through a write phase (after reset) and an endless read phase once writing is done.

The W2M (write to memory) code is roughly:
for (i = 0; i < MEMORY_SIZE; i++)
	mem[i] = color // where color is a mif file

The RFM (read from memory) is synced with the VGA display (via vga_driver modules x and y) which goes row by row
for (y = 0; y < 480; y++) // height
	for (x = 0; x < 640; x++) // width
		color = mem[(x/4 * VP_HEIGHT) + j/4] reads from one of the buffers while you can write to the other buffer
*/
always @(posedge clk or negedge rst)
begin
	if (rst == 1'b0)
	begin
		write_buf_mem_address <= 14'd0;
		write_buf_mem_data <= 24'd0;
		write_buf_mem_wren <= 1'd0;
		wr_id <= MEM_INIT_WRITE;
	end
	else
	begin
		case (S)
			START:
			begin
				write_buf_mem_address <= 14'd0;
				write_buf_mem_data <= 24'd0;
				write_buf_mem_wren <= 1'd0;
				wr_id <= MEM_INIT_WRITE;
			end
			W2M_DONE: write_buf_mem_wren <= 1'd0; // turn off writing to memory
			
			RFM_INIT_START: 
			begin
				write_buf_mem_wren <= 1'd0; // turn off writing to memory
				
				/* swap the buffers after each frame...the double buffer */
				if (wr_id == MEM_INIT_WRITE)
					wr_id <= MEM_M0_READ_M1_WRITE;
				else if (wr_id == MEM_M0_READ_M1_WRITE)
					wr_id <= MEM_M0_WRITE_M1_READ;
				else
					wr_id <= MEM_M0_READ_M1_WRITE;
								
				if (y < VGA_HEIGHT-1 && x < VGA_WIDTH-1) // or use the active_pixels signal
					read_buf_mem_address <= (x/PIXEL_VIRTUAL_SIZE) * VIRTUAL_PIXEL_HEIGHT + (y/PIXEL_VIRTUAL_SIZE) ;
			end
			RFM_INIT_WAIT:
			begin
				if (y < VGA_HEIGHT-1 && x < VGA_WIDTH-1) // or use the active_pixels signal
					read_buf_mem_address <= (x/PIXEL_VIRTUAL_SIZE) * VIRTUAL_PIXEL_HEIGHT + (y/PIXEL_VIRTUAL_SIZE) ;
			end
			RFM_DRAWING:
			begin		
				if (y < VGA_HEIGHT-1 && x < VGA_WIDTH-1)
					read_buf_mem_address <= (x/PIXEL_VIRTUAL_SIZE) * VIRTUAL_PIXEL_HEIGHT + (y/PIXEL_VIRTUAL_SIZE) ;
				
				write_buf_mem_address <= (x/PIXEL_VIRTUAL_SIZE) * VIRTUAL_PIXEL_HEIGHT + (y/PIXEL_VIRTUAL_SIZE);
				write_buf_mem_data <= the_vga_draw_frame_mem_q;
				write_buf_mem_wren <= 1'b1;
						
			end	
		endcase
	end
end

parameter MEM_INIT_WRITE = 2'd0,
		  MEM_M0_READ_M1_WRITE = 2'd1,
		  MEM_M0_WRITE_M1_READ = 2'd2,
		  MEM_ERROR = 2'd3;

/* signals that will be combinationally swapped in each buffer output that swaps between wr_id where wr_id = 0 is for initialize */
always @(*)
begin
	if (wr_id == MEM_INIT_WRITE) // WRITING to BOTH
	begin
		frame_buf_mem_address0 = write_buf_mem_address;
		frame_buf_mem_data0 = write_buf_mem_data;
		frame_buf_mem_wren0 = write_buf_mem_wren;
		frame_buf_mem_address1 = write_buf_mem_address;
		frame_buf_mem_data1 = write_buf_mem_data;
		frame_buf_mem_wren1 = write_buf_mem_wren;
		
		read_buf_mem_q = frame_buf_mem_q1; // doesn't matter
	end
	else if (wr_id == MEM_M0_WRITE_M1_READ) // WRITING to MEM 0 READING FROM MEM 1
	begin
		// MEM 0 - WRITE
		frame_buf_mem_address0 = write_buf_mem_address;
		frame_buf_mem_data0 = write_buf_mem_data;
		frame_buf_mem_wren0 = write_buf_mem_wren;
		// MEM 1 - READ
		frame_buf_mem_address1 = read_buf_mem_address;
		frame_buf_mem_data1 = 24'd0;
		frame_buf_mem_wren1 = 1'b0;
		read_buf_mem_q = frame_buf_mem_q1;
	end
	else //if (wr_id == MEM_M0_READ_M1_WRITE) WRITING to MEM 1 READING FROM MEM 0
	begin
		// MEM 0 - READ
		frame_buf_mem_address0 = read_buf_mem_address;
		frame_buf_mem_data0 = 24'd0;
		frame_buf_mem_wren0 = 1'b0;
		read_buf_mem_q = frame_buf_mem_q0;
		// MEM 1 - WRITE
		frame_buf_mem_address1 = write_buf_mem_address;
		frame_buf_mem_data1 = write_buf_mem_data;
		frame_buf_mem_wren1 = write_buf_mem_wren;
	end
end

endmodule