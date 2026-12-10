module vga_frame_driver(

input clk,
input rst,

input [6:0] keeper_y,
input keeper_active,
input keeper_diving, dive_right,

// Moving soccer ball inputs
input [7:0] ball_x,
input [6:0] ball_y,
input ball_active,

input menu_visible,
input shot_start,
input [1:0] shot_power,
input shot_charging, meter_visible, meter_aiming,
input current_team,
input [2:0] blue_goals, red_goals,
input [4:0] blue_hit,blue_fail,red_hit,red_fail,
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
// PENALTY-VIEW SPRITE COORDINATES
// -----------------------------------------
// Keep the existing module interfaces unchanged for this stage.
// Old ball position: (30,60) at the penalty spot and x=157 at goal.
// Map old rightward travel to upward on-screen travel.
// Later we will update ball_movement and goalkeeper_movement
// to generate these screen coordinates directly.

// Convert VGA coordinates into virtual pixels (160 x 120).
wire [7:0] virtual_x = x_pixel_d[9:2];
wire [7:0] virtual_y = y_pixel_d[9:2];

// Temporary display-only conversion for the original movement module.
// The ball starts at (80,96) and travels upward toward the goal at y=52.
// The movement module supplies a real legacy aim coordinate:
//   ball_y=50 -> x=65, ball_y=60 -> x=80, ball_y=70 -> x=95.
// Use the entire coordinate, not just its sign relative to 60.
// This lets the ball move smoothly sideways while it travels upward.
wire [7:0] ball_progress = (ball_x <= 8'd30) ? 8'd0 :
                           (ball_x >= 8'd157) ? 8'd127 :
                           ball_x - 8'd30;
wire [15:0] ball_travel = ball_progress * 8'd44;
wire [7:0] display_ball_y = 8'd96 - (ball_travel / 16'd127);

wire signed [10:0] aim_delta =
    $signed({4'b0000,ball_y}) - 11'sd60;
wire signed [10:0] mapped_ball_x =
    11'sd80 + ((aim_delta * 11'sd3) / 11'sd2);

// Old keeper_y: 50 = left, 60 = center, 70 = right.
wire signed [10:0] mapped_keeper_x =
    11'sd80 + $signed({4'b0000, keeper_y}) - 11'sd60;

// Keeper sprite: 13 wide x 17 high, centered on mapped_keeper_x.
// Its top row is y=38 and bottom row y=54, near the goal line.
// 0 is transparent; other values are palette indexes.
wire signed [10:0] keeper_local_x =
    $signed({3'b000,virtual_x}) - mapped_keeper_x + 11'sd6;
wire keeper_sprite_bounds =
    (keeper_local_x >= 0) && (keeper_local_x < 13) &&
    (virtual_y >= 8'd38) && (virtual_y <= 8'd54);
wire [4:0] keeper_row = virtual_y - 8'd38;
reg [51:0] keeper_row_data;
reg [3:0] keeper_color_id;
reg [23:0] keeper_rgb;

// Each 4-bit nibble represents one virtual pixel, from left to right.
always @(*) begin
    case (keeper_row)
        5'd0: keeper_row_data = 52'h0000011100000;
        5'd1: keeper_row_data = 52'h0000122210000;
        5'd2: keeper_row_data = 52'h0001233321000;
        5'd3: keeper_row_data = 52'h0001234321000;
        5'd4: keeper_row_data = 52'h0000133310000;
        5'd5: keeper_row_data = 52'h0000155510000;
        5'd6: keeper_row_data = 52'h0BB0157510BB0;
        5'd7: keeper_row_data = 52'hB33115555133B;
        5'd8: keeper_row_data = 52'hB34156665143B;
        5'd9: keeper_row_data = 52'h0BB1655561BB0;
        5'd10: keeper_row_data = 52'h0001655561000;
        5'd11: keeper_row_data = 52'h0000188810000;
        5'd12: keeper_row_data = 52'h0000181810000;
        5'd13: keeper_row_data = 52'h0000181810000;
        5'd14: keeper_row_data = 52'h0000171710000;
        5'd15: keeper_row_data = 52'h0000191910000;
        5'd16: keeper_row_data = 52'h000AA00AA0000;
        default: keeper_row_data = 52'h0000000000000;
    endcase
end

// Select the pixel without variable indexing outside the sprite.
always @(*) begin
    keeper_color_id = 4'd0;
    if (keeper_sprite_bounds)
        keeper_color_id = (keeper_row_data >>
                           ((12 - keeper_local_x) * 4)) & 4'hF;
end

always @(*) begin
    case (keeper_color_id)
        4'h1: keeper_rgb = 24'h24232B; // dark outline
        4'h2: keeper_rgb = 24'h35271E; // dark brown hair
        4'h3: keeper_rgb = 24'hE6B187; // skin highlights
        4'h4: keeper_rgb = 24'hB87957; // skin shadow
        4'h5: keeper_rgb = current_team ? 24'h2368D9 : 24'hE12B35; // opposing team jersey
        4'h6: keeper_rgb = current_team ? 24'h17428C : 24'h981B2B; // jersey shadow
        4'h7: keeper_rgb = 24'hF0F0E8; // jersey trim/socks
        4'h8: keeper_rgb = 24'h262A36; // shorts
        4'h9: keeper_rgb = 24'h36425C; // lower socks
        4'hA: keeper_rgb = 24'h17191E; // boots
        4'hB: keeper_rgb = 24'hE9D33B; // yellow gloves
        default: keeper_rgb = 24'h000000;
    endcase
end

wire signed [10:0] dive_dx = $signed({3'b0,virtual_x}) - mapped_keeper_x;
wire signed [10:0] dive_front = dive_right ? dive_dx : -dive_dx;
wire dive_body = dive_dx >= -11'sd7 && dive_dx <= 11'sd7 && virtual_y >= 49 && virtual_y <= 53;
wire dive_head = dive_front >= 11'sd4 && dive_front <= 11'sd8 && virtual_y >= 46 && virtual_y <= 50;
wire dive_gloves = dive_front >= 11'sd9 && dive_front <= 11'sd13 && virtual_y >= 49 && virtual_y <= 52;
wire dive_legs = dive_front >= -11'sd14 && dive_front <= -11'sd8 && virtual_y >= 51 && virtual_y <= 54;
wire keeper_pixel = keeper_diving ? (dive_body || dive_head || dive_gloves || dive_legs) :
                    (keeper_sprite_bounds && keeper_color_id != 4'd0);

// Seven-by-seven black-and-white soccer ball sprite.
// Palette: 0 = transparent, 1 = black, 2 = white, 3 = light gray.
// Brief visual contact hold: the movement engine is unchanged.
// During the first 0.08 s after release, show the ball at the
// penalty spot so the player's boot visibly meets it.
wire contact_hold;
wire signed [10:0] visible_ball_x = contact_hold ? 11'sd80 : mapped_ball_x;
wire [7:0] visible_ball_y = contact_hold ? 8'd96 : display_ball_y;
wire signed [10:0] dx =
    $signed({3'b000,virtual_x}) - visible_ball_x;
wire signed [10:0] dy =
    $signed({3'b000,virtual_y}) - $signed({3'b000,visible_ball_y});
wire ball_sprite_bounds =
    (dx >= -11'sd3) && (dx <= 11'sd3) &&
    (dy >= -11'sd3) && (dy <= 11'sd3);
wire [2:0] ball_row = dy + 11'sd3;
wire [2:0] ball_col = dx + 11'sd3;
reg [13:0] ball_row_data;
reg [1:0] ball_color_id;
reg [23:0] ball_rgb;

// Two bits per pixel, left to right. 7 pixels per row.
always @(*) begin
    case (ball_row)
        3'd0: ball_row_data = 14'b00_00_01_01_01_00_00;
        3'd1: ball_row_data = 14'b00_01_10_10_10_01_00;
        3'd2: ball_row_data = 14'b01_10_01_01_01_10_01;
        3'd3: ball_row_data = 14'b01_10_01_01_01_10_01;
        3'd4: ball_row_data = 14'b01_10_01_01_01_10_01;
        3'd5: ball_row_data = 14'b00_01_10_10_10_01_00;
        3'd6: ball_row_data = 14'b00_00_01_01_01_00_00;
        default: ball_row_data = 14'd0;
    endcase
end

always @(*) begin
    ball_color_id = 2'd0;
    if (ball_sprite_bounds)
        ball_color_id = (ball_row_data >> ((6-ball_col)*2)) & 2'b11;
    case (ball_color_id)
        2'd1: ball_rgb = 24'h17191E;
        2'd2: ball_rgb = 24'hFFFFFF;
        2'd3: ball_rgb = 24'hB9BEC6;
        default: ball_rgb = 24'h000000;
    endcase
end
wire ball_pixel = ball_sprite_bounds && (ball_color_id != 2'd0);

// =============================================
// TEAM PENALTY TAKER (BACK VIEW)
// =============================================
// Power meter near bottom left: outline and three charge segments.
// The meter is visible throughout play, and fills while KEY1 is held.
wire meter_panel = (virtual_x >= 8'd8 && virtual_x <= 8'd47 &&
                    virtual_y >= 8'd103 && virtual_y <= 8'd115);
wire meter_border = meter_panel &&
    ((virtual_x == 8'd8) || (virtual_x == 8'd47) ||
     (virtual_y == 8'd103) || (virtual_y == 8'd115));
wire [1:0] displayed_power = (meter_aiming && !shot_charging) ? 2'd0 : shot_power;
wire meter_segment = (virtual_y >= 8'd106 && virtual_y <= 8'd112) &&
  (((virtual_x >= 8'd11 && virtual_x <= 8'd20) && displayed_power >= 2'd1) ||
   ((virtual_x >= 8'd22 && virtual_x <= 8'd32) && displayed_power >= 2'd2) ||
   ((virtual_x >= 8'd34 && virtual_x <= 8'd44) && displayed_power >= 2'd3));

// Static 13 x 16 pixel sprite behind the ball.
// Center x = 80; visible y = 103..118.
// Reuses the current game visibility signal, so the player appears
// when play begins. 0 = transparent palette entry.
wire player_sprite_bounds =
    (virtual_x >= 8'd74) && (virtual_x <= 8'd86) &&
    (virtual_y >= 8'd103) && (virtual_y <= 8'd118);
wire [3:0] player_row = virtual_y - 8'd103;
wire [3:0] player_col = virtual_x - 8'd74;
reg [51:0] player_row_data;
reg [3:0] player_color_id;
reg [23:0] player_rgb;

always @(*) begin
    case (player_row)
        4'd0: player_row_data = 52'h0000011100000;
        4'd1: player_row_data = 52'h0000122210000;
        4'd2: player_row_data = 52'h0001233321000;
        4'd3: player_row_data = 52'h0001333331000;
        4'd4: player_row_data = 52'h0000133310000;
        4'd5: player_row_data = 52'h0001144411000;
        4'd6: player_row_data = 52'h0031444441300;
        4'd7: player_row_data = 52'h0031445441300;
        4'd8: player_row_data = 52'h0031444441300;
        4'd9: player_row_data = 52'h0001444441000;
        4'd10: player_row_data = 52'h0001666661000;
        4'd11: player_row_data = 52'h0001777771000;
        4'd12: player_row_data = 52'h0001777771000;
        4'd13: player_row_data = kick_active ? 52'h0001880000000 : 52'h0001880881000;
        4'd14: player_row_data = kick_active ? 52'h0001880000000 : 52'h0001880881000;
        4'd15: player_row_data = kick_active ? 52'h0009900000000 : 52'h0009900990000;
        default: player_row_data = 52'd0;
    endcase
end

always @(*) begin
    player_color_id = 4'd0;
    if (player_sprite_bounds)
        player_color_id =
            (player_row_data >> ((12 - player_col) * 4)) & 4'hF;
end

always @(*) begin
    case (player_color_id)
        4'h1: player_rgb = 24'h23252A; // outline
        4'h2: player_rgb = 24'h30241F; // dark hair
        4'h3: player_rgb = 24'hC88F6A; // skin / arms
        4'h4: player_rgb = current_team ? 24'hE12B35 : 24'h2368D9; // shooter jersey
        4'h5: player_rgb = current_team ? 24'hF3767D : 24'h69A9F3; // jersey highlight
        4'h6: player_rgb = current_team ? 24'h981B2B : 24'h17428C; // jersey shadow
        4'h7: player_rgb = 24'hF3F3EE; // white shorts
        4'h8: player_rgb = 24'h252D43; // socks / legs
        4'h9: player_rgb = 24'h151515; // boots
        default: player_rgb = 24'h000000;
    endcase
end
wire player_pixel = player_sprite_bounds && (player_color_id != 4'd0);

// =============================================
// TWO TEAM SCOREBOARD, styled as a broadcast penalty display.
// Virtual area 160x120; strip is y=3..29.
// Five boxes per team: green=GOAL, red=SAVE/MISS, dark=waiting.
// =============================================
wire scoreboard_panel=(virtual_y>=8'd3 && virtual_y<=8'd29 &&
                        virtual_x>=8'd3 && virtual_x<=8'd156);
wire blue_row=(virtual_y>=8'd5 && virtual_y<=8'd15);
wire red_row=(virtual_y>=8'd17 && virtual_y<=8'd27);
wire [7:0] row_base=blue_row ? 8'd6 : 8'd18;
wire [7:0] row_y=virtual_y-row_base;
wire [7:0] slot_start=8'd48;
wire [7:0] slot_pitch=8'd13;
wire [7:0] slot_from_start=virtual_x-slot_start;
wire [2:0] slot_idx=slot_from_start / slot_pitch;
wire [3:0] slot_local=slot_from_start % slot_pitch;
wire in_slot=(virtual_x>=slot_start && virtual_x<8'd113 &&
              slot_idx<5 && (blue_row || red_row) &&
              slot_local<=9 && row_y<=7);
wire on_slot_border=in_slot &&
                    (slot_local==0 || slot_local==9 || row_y==0 || row_y==7);
wire slot_goal=blue_row ? blue_hit[slot_idx] : red_hit[slot_idx];
wire slot_fail=blue_row ? blue_fail[slot_idx] : red_fail[slot_idx];
wire turn_marker=(virtual_x>=8'd38 && virtual_x<=8'd42 &&
                  ((current_team==0 && blue_row) ||
                   (current_team==1 && red_row)) && !game_over &&
                  (virtual_y==row_base+3 || virtual_y==row_base+4));

// Minimal 5 x 7 uppercase glyph function; each result is a row of pixels.
// 1:B 2:L 3:U 4:E 5:R 6:D 7:W 8:I 9:N 10:0 11:1 ... 15:5
function [4:0] glyph;
 input [3:0] letter;
 input [2:0] yy;
 reg [34:0] bitmap;
 begin
  case(letter)
   4'd1: bitmap=35'b11110_10001_10001_11110_10001_10001_11110; // B
   4'd2: bitmap=35'b10000_10000_10000_10000_10000_10000_11111; // L
   4'd3: bitmap=35'b10001_10001_10001_10001_10001_10001_01110; // U
   4'd4: bitmap=35'b11111_10000_10000_11110_10000_10000_11111; // E
   4'd5: bitmap=35'b11110_10001_10001_11110_10100_10010_10001; // R
   4'd6: bitmap=35'b11110_10001_10001_10001_10001_10001_11110; // D
   4'd7: bitmap=35'b10001_10001_10001_10101_10101_10101_01010; // W
   4'd8: bitmap=35'b11111_00100_00100_00100_00100_00100_11111; // I
   4'd9: bitmap=35'b10001_11001_10101_10101_10011_10001_10001; // N
   4'd10:bitmap=35'b01110_10001_10011_10101_11001_10001_01110; // 0
   4'd11:bitmap=35'b00100_01100_00100_00100_00100_00100_01110; // 1
   4'd12:bitmap=35'b01110_10001_00001_00010_00100_01000_11111; // 2
   4'd13:bitmap=35'b11110_00001_00001_01110_00001_00001_11110; // 3
   4'd14:bitmap=35'b00010_00110_01010_10010_11111_00010_00010; // 4
   4'd15:bitmap=35'b11111_10000_10000_11110_00001_00001_11110; // 5
   default:bitmap=35'd0;
  endcase
  glyph=(bitmap >> ((6-yy)*5)) & 5'b11111;
 end
endfunction
reg [3:0] label_char;
wire [7:0] label_dx=virtual_x-8'd7;
wire [2:0] label_idx=label_dx/8'd6;
wire [2:0] label_col=label_dx%8'd6;
always @(*) begin
 label_char=4'd0;
 if(blue_row) begin
  case(label_idx)
   0:label_char=1; 1:label_char=2; 2:label_char=3; 3:label_char=4;
   default:label_char=0;
  endcase
 end else if(red_row) begin
  case(label_idx)
   0:label_char=5; 1:label_char=4; 2:label_char=6;
   default:label_char=0;
  endcase
 end
end
wire label_pixel=(virtual_x>=8'd7 && virtual_x<8'd31 &&
                  (blue_row||red_row) && row_y<7 && label_col<5 &&
                  ((glyph(label_char,row_y[2:0]) >> (4-label_col)) & 1'b1));
// Number at right hand edge, displayed as one large 5x7 digit.
wire [2:0] current_goals=blue_row ? blue_goals : red_goals;
wire [3:0] score_char=4'd10+{1'b0,current_goals};
wire digit_pixel=(virtual_x>=8'd139 && virtual_x<=8'd143 &&
                  (blue_row||red_row) && row_y<7 &&
                  ((glyph(score_char,row_y[2:0]) >> (143-virtual_x)) & 1'b1));
wire score_box=(virtual_x>=8'd134 && virtual_x<=8'd150 &&
                 (blue_row||red_row));
wire score_border=score_box &&
                  (virtual_x==8'd134 || virtual_x==8'd150 ||
                   virtual_y==(blue_row ? 8'd5:8'd17) ||
                   virtual_y==(blue_row ? 8'd15:8'd27));
wire winner_on_blue=game_over && (blue_goals>red_goals);
wire winner_on_red=game_over && (red_goals>blue_goals);
// End-of-game text: WIN on winning row; DRAW on upper row for a tie.
wire draw_result=game_over && (blue_goals==red_goals) && blue_row;
wire winner_row=(winner_on_blue && blue_row) || (winner_on_red && red_row);
wire [7:0] result_start=draw_result ? 8'd109 : 8'd115;
wire [7:0] result_dx=virtual_x-result_start;
wire [2:0] result_char_idx=result_dx/8'd6;
wire [2:0] result_col=result_dx%8'd6;
reg [3:0] result_letter;
always @(*) begin
 result_letter=0;
 if(draw_result) begin
  case(result_char_idx)
   0:result_letter=6;  // D
   1:result_letter=5;  // R
   2:result_letter=0;  // A (separate bitmap below)
   3:result_letter=7;  // W
   default:result_letter=0;
  endcase
 end else if(winner_row) begin
  case(result_char_idx)
   0:result_letter=7; // W
   1:result_letter=8; // I
   2:result_letter=9; // N
   default:result_letter=0;
  endcase
 end
end
wire [4:0] result_bits=(draw_result && result_char_idx==2) ?
           (5'b01110 & {5{row_y==0 || row_y==3}}) |
           (5'b10001 & {5{row_y==1 || row_y==2 || row_y==4 || row_y==5 || row_y==6}}) :
           glyph(result_letter,row_y[2:0]);
wire winner_marker=(draw_result || winner_row) && row_y<7 &&
                   result_col<5 &&
                   virtual_x>=result_start && virtual_x<8'd134 &&
                   ((result_bits >> (4-result_col)) & 1'b1);
// =============================================
// PENALTY TAKER KICK ANIMATION
// =============================================
// Existing shot_start input is the one-cycle pulse generated when
// KEY[1] is released. No other module or port changes are necessary.
// At 50 MHz: windup (0.08s), strike (0.10s), recovery (0.06s).
reg [23:0] kick_timer;
wire kick_active = (kick_timer != 24'd0);
// 50 MHz: early windup 0.04s, contact/strike 0.04s,
// ball departure/recovery 0.16s.
wire kick_windup  = (kick_timer > 24'd10000000);
wire kick_strike  = (kick_timer <= 24'd10000000) &&
                    (kick_timer > 24'd8000000);
wire kick_recover = (kick_timer <= 24'd8000000) && kick_active;
assign contact_hold = (kick_timer > 24'd8000000);

always @(posedge clk or negedge rst) begin
    if (!rst)
        kick_timer <= 24'd0;
    else if (shot_start)
        kick_timer <= 24'd12000000;
    else if (kick_active)
        kick_timer <= kick_timer - 24'd1;
end

// Animate the right leg from a supporting knee down to the toe.
// During the strike, boot pixels touch the ball at (80,96)
// (ball radius 3 => lower edge y=99).
reg [23:0] kick_leg_rgb;
reg kick_leg_pixel;
always @(*) begin
    kick_leg_pixel = 1'b0;
    kick_leg_rgb = 24'h252D43;
    if (kick_active &&
        (virtual_x >= 8'd78) && (virtual_x <= 8'd89) &&
        (virtual_y >= 8'd99) && (virtual_y <= 8'd118)) begin
        if (kick_windup) begin
            if (((virtual_y >= 8'd113 && virtual_y <= 8'd116) &&
                 (virtual_x >= 8'd83 && virtual_x <= 8'd85)) ||
                ((virtual_y >= 8'd116 && virtual_y <= 8'd117) &&
                 (virtual_x >= 8'd85 && virtual_x <= 8'd89))) begin
                kick_leg_pixel = 1'b1;
                if (virtual_y >= 8'd117) kick_leg_rgb = 24'h151515;
            end
        end
        else if (kick_strike) begin
            // Right leg up toward the penalty spot.
            if (((virtual_y >= 8'd109 && virtual_y <= 8'd114) &&
                 (virtual_x >= 8'd83 && virtual_x <= 8'd84)) ||
                ((virtual_y >= 8'd103 && virtual_y <= 8'd108) &&
                 (virtual_x >= 8'd82 && virtual_x <= 8'd84)) ||
                ((virtual_y >= 8'd101 && virtual_y <= 8'd102) &&
                 (virtual_x >= 8'd80 && virtual_x <= 8'd82)) ||
                ((virtual_y >= 8'd99 && virtual_y <= 8'd100) &&
                 (virtual_x >= 8'd79 && virtual_x <= 8'd81))) begin
                kick_leg_pixel = 1'b1;
                if (virtual_y <= 8'd100) kick_leg_rgb = 24'h151515;
            end
        end
        else if (kick_recover) begin
            if (((virtual_y >= 8'd112 && virtual_y <= 8'd115) &&
                 (virtual_x >= 8'd83 && virtual_x <= 8'd85)) ||
                ((virtual_y >= 8'd116 && virtual_y <= 8'd118) &&
                 (virtual_x >= 8'd84 && virtual_x <= 8'd86))) begin
                kick_leg_pixel = 1'b1;
                if (virtual_y >= 8'd117) kick_leg_rgb = 24'h151515;
            end
        end
    end
end

// =============================================
// FINAL VGA COLOR OUTPUT
// =============================================

// Start menu: constant bitmap text, in virtual pixel coordinates.
reg [159:0] menu_row;
reg [23:0] menu_ink;
always @(*) begin
    menu_row = 160'd0;
    menu_ink = 24'hFFFFFF;
    case (virtual_y)
        8'd13, 8'd14, 8'd15: begin menu_row = 160'h00003ffc0fffe380381ff038000fffe380380000; menu_ink = 24'hFFFFFF; end
        8'd16, 8'd17, 8'd18: begin menu_row = 160'h000038038e0003f038e00e380000380380380000; menu_ink = 24'hFFFFFF; end
        8'd19, 8'd20, 8'd21: begin menu_row = 160'h000038038e00038e38e00e380000380071c00000; menu_ink = 24'hFFFFFF; end
        8'd22, 8'd23, 8'd24: begin menu_row = 160'h00003ffc0fff0381f8fffe38000038000e000000; menu_ink = 24'hFFFFFF; end
        8'd25, 8'd26, 8'd27: begin menu_row = 160'h000038000e00038038e00e38000038000e000000; menu_ink = 24'hFFFFFF; end
        8'd28, 8'd29, 8'd30: begin menu_row = 160'h000038000e00038038e00e38000038000e000000; menu_ink = 24'hFFFFFF; end
        8'd31, 8'd32, 8'd33: begin menu_row = 160'h000038000fffe38038e00e3fff8038000e000000; menu_ink = 24'hFFFFFF; end
        8'd38, 8'd39, 8'd40: begin menu_row = 160'h000fff1c01c0ff803fe07fff03fe070071fffc00; menu_ink = 24'hFFFFFF; end
        8'd41, 8'd42, 8'd43: begin menu_row = 160'h0070001c01c70071c01c01c01c01c70070070000; menu_ink = 24'hFFFFFF; end
        8'd44, 8'd45, 8'd46: begin menu_row = 160'h0070001c01c70071c01c01c01c01c70070070000; menu_ink = 24'hFFFFFF; end
        8'd47, 8'd48, 8'd49: begin menu_row = 160'h000ff81fffc70071c01c01c01c01c70070070000; menu_ink = 24'hFFFFFF; end
        8'd50, 8'd51, 8'd52: begin menu_row = 160'h0000071c01c70071c01c01c01c01c70070070000; menu_ink = 24'hFFFFFF; end
        8'd53, 8'd54, 8'd55: begin menu_row = 160'h0000071c01c70071c01c01c01c01c70070070000; menu_ink = 24'hFFFFFF; end
        8'd56, 8'd57, 8'd58: begin menu_row = 160'h007ff81c01c0ff803fe001c003fe00ff80070000; menu_ink = 24'hFFFFFF; end
        8'd64: begin menu_row = 160'h000000000001e4117c044f01e7de000000000000; menu_ink = 24'hB8D9FF; end
        8'd65: begin menu_row = 160'h0000000000011411400450011411000000000000; menu_ink = 24'hB8D9FF; end
        8'd66: begin menu_row = 160'h0000000000011411400450011411000000000000; menu_ink = 24'hB8D9FF; end
        8'd67: begin menu_row = 160'h000000000001e41178044e01e791000000000000; menu_ink = 24'hB8D9FF; end
        8'd68: begin menu_row = 160'h0000000000011411400441014411000000000000; menu_ink = 24'hB8D9FF; end
        8'd69: begin menu_row = 160'h0000000000011411400281012411000000000000; menu_ink = 24'hB8D9FF; end
        8'd70: begin menu_row = 160'h000000000001e7ce7c011e0117de000000000000; menu_ink = 24'hB8D9FF; end
        8'd75: begin menu_row = 160'h00000000000f807a273e780f9c7a200000000000; menu_ink = 24'hFFFFFF; end
        8'd76: begin menu_row = 160'h0000000000080082288880082282200000000000; menu_ink = 24'hFFFFFF; end
        8'd77: begin menu_row = 160'h0000000000080082288880082282200000000000; menu_ink = 24'hFFFFFF; end
        8'd78: begin menu_row = 160'h00000000000f0073e888700f3e83e00000000000; menu_ink = 24'hFFFFFF; end
        8'd79: begin menu_row = 160'h000000000000800a288808082282200000000000; menu_ink = 24'hFFFFFF; end
        8'd80: begin menu_row = 160'h000000000000800a288808082282200000000000; menu_ink = 24'hFFFFFF; end
        8'd81: begin menu_row = 160'h00000000000f00f22708f00fa27a200000000000; menu_ink = 24'hFFFFFF; end
        8'd91: begin menu_row = 160'h000001e79f3cf0117d17807ce00f7ce79f000000; menu_ink = 24'hFFE04A; end
        8'd92: begin menu_row = 160'h0000011450410012411040111010111444000000; menu_ink = 24'hFFE04A; end
        8'd93: begin menu_row = 160'h000001145041001440a040111010111444000000; menu_ink = 24'hFFE04A; end
        8'd94: begin menu_row = 160'h000001e79e38e01878438011100e11f784000000; menu_ink = 24'hFFE04A; end
        8'd95: begin menu_row = 160'h0000010510041014404040111001111504000000; menu_ink = 24'hFFE04A; end
        8'd96: begin menu_row = 160'h0000010490041012404040111001111484000000; menu_ink = 24'hFFE04A; end
        8'd97: begin menu_row = 160'h000001045f79e0117c478010e01e111444000000; menu_ink = 24'hFFE04A; end
        8'd105: begin menu_row = 160'h00000022720f008be88803e7007a271cf8000000; menu_ink = 24'hFFFFFF; end
        8'd106: begin menu_row = 160'h000000228a08809208980088808228a220000000; menu_ink = 24'hFFFFFF; end
        8'd107: begin menu_row = 160'h000000228a0880a205080088808228a220000000; menu_ink = 24'hFFFFFF; end
        8'd108: begin menu_row = 160'h0000003e8a0880c3c20800888073e8a220000000; menu_ink = 24'hFFFFFF; end
        8'd109: begin menu_row = 160'h000000228a0880a202080088800a28a220000000; menu_ink = 24'hFFFFFF; end
        8'd110: begin menu_row = 160'h000000228a08809202080088800a28a220000000; menu_ink = 24'hFFFFFF; end
        8'd111: begin menu_row = 160'h0000002273ef008be21c008700f2271c20000000; menu_ink = 24'hFFFFFF; end
        default: begin end
    endcase
end
wire menu_text = (virtual_x < 160) ? menu_row[159-virtual_x] : 1'b0;
wire menu_button = virtual_x >= 18 && virtual_x <= 141 && virtual_y >= 87 && virtual_y <= 101;
wire menu_border = virtual_x == 3 || virtual_x == 156 || virtual_y == 3 || virtual_y == 116;

always @(*) begin

    if (active_pixels && menu_visible) begin
        if (menu_text) {VGA_R,VGA_G,VGA_B} = menu_ink;
        else if (menu_border) {VGA_R,VGA_G,VGA_B} = 24'h5D88A8;
        else if (menu_button) {VGA_R,VGA_G,VGA_B} = 24'h234B68;
        else {VGA_R,VGA_G,VGA_B} = 24'h101F35;
    end
    else if (S == RFM_INIT_WAIT ||
        S == RFM_INIT_START ||
        S == RFM_DRAWING) begin

        // Broadcast-style BLUE/RED penalty scoreboard.
        if(active_pixels && scoreboard_panel) begin
            if(label_pixel || digit_pixel)
                {VGA_R,VGA_G,VGA_B}=24'hFFFFFF;
            else if(turn_marker)
                {VGA_R,VGA_G,VGA_B}=24'hFFE35A;
            else if(winner_marker)
                {VGA_R,VGA_G,VGA_B}=24'hFFD84D;
            else if(score_border)
                {VGA_R,VGA_G,VGA_B}=24'hA9B8D5;
            else if(on_slot_border)
                {VGA_R,VGA_G,VGA_B}=24'hB4C4E0;
            else if(in_slot && slot_goal)
                {VGA_R,VGA_G,VGA_B}=24'h19B45C;
            else if(in_slot && slot_fail)
                {VGA_R,VGA_G,VGA_B}=24'hD64B51;
            else if(in_slot)
                {VGA_R,VGA_G,VGA_B}=24'h152442;
            else if(blue_row)
                {VGA_R,VGA_G,VGA_B}=24'h152953;
            else if(red_row)
                {VGA_R,VGA_G,VGA_B}=24'h401C35;
            else
                {VGA_R,VGA_G,VGA_B}=24'h0A142B;
        end

        // Live power meter, using the existing shot power signal.
        else if (active_pixels && meter_visible && meter_panel) begin
            if (meter_border) {VGA_R,VGA_G,VGA_B} = 24'hFFFFFF;
            else if (meter_segment)
                {VGA_R,VGA_G,VGA_B} = shot_charging ? 24'hFFE04A : 24'h45D76C;
            else {VGA_R,VGA_G,VGA_B} = 24'h163524;
        end
        else if(ball_active && kick_leg_pixel && active_pixels)
            {VGA_R,VGA_G,VGA_B}=kick_leg_rgb;

        // Multicolored goalkeeper sprite
        else if (keeper_active &&
                 keeper_pixel &&
                 active_pixels) begin

            {VGA_R, VGA_G, VGA_B} = !keeper_diving ? keeper_rgb :
                dive_gloves ? 24'hE9D33B : dive_head ? 24'hE6B187 :
                dive_legs ? 24'h262A36 :
                (current_team ? 24'h2368D9 : 24'hE12B35);
        end

        // Black-and-white soccer ball
        else if (ball_active &&
                 ball_pixel &&
                 active_pixels) begin

            {VGA_R, VGA_G, VGA_B} = ball_rgb;
        end

        // Penalty taker: current team shirt, white shorts, behind the ball.
        else if (ball_active && player_pixel && active_pixels) begin
            {VGA_R, VGA_G, VGA_B} = player_rgb;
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