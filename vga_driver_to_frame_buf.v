module vga_driver_to_frame_buf	(
    	//////////// ADC //////////
	//output		          		ADC_CONVST,
	//output		          		ADC_DIN,
	//input 		          		ADC_DOUT,
	//output		          		ADC_SCLK,

	//////////// Audio //////////
	//input 		          		AUD_ADCDAT,
	//inout 		          		AUD_ADCLRCK,
	//inout 		          		AUD_BCLK,
	//output		          		AUD_DACDAT,
	//inout 		          		AUD_DACLRCK,
	//output		          		AUD_XCK,

	//////////// CLOCK //////////
	//input 		          		CLOCK2_50,
	//input 		          		CLOCK3_50,
	//input 		          		CLOCK4_50,
	input 		          		CLOCK_50,

	//////////// SDRAM //////////
	//output		    [12:0]		DRAM_ADDR,
	//output		     [1:0]		DRAM_BA,
	//output		          		DRAM_CAS_N,
	//output		          		DRAM_CKE,
	//output		          		DRAM_CLK,
	//output		          		DRAM_CS_N,
	//inout 		    [15:0]		DRAM_DQ,
	//output		          		DRAM_LDQM,
	//output		          		DRAM_RAS_N,
	//output		          		DRAM_UDQM,
	//output		          		DRAM_WE_N,

	//////////// I2C for Audio and Video-In //////////
	//output		          		FPGA_I2C_SCLK,
	//inout 		          		FPGA_I2C_SDAT,

	//////////// SEG7 //////////
	output		     [6:0]		HEX0,
	output		     [6:0]		HEX1,
	output		     [6:0]		HEX2,
	output		     [6:0]		HEX3,
	//output		     [6:0]		HEX4,
	//output		     [6:0]		HEX5,

	//////////// IR //////////
	//input 		          		IRDA_RXD,
	//output		          		IRDA_TXD,

	//////////// KEY //////////
	input 		     [3:0]		KEY,

	//////////// LED //////////
	output		     [9:0]		LEDR,

	//////////// PS2 //////////
	//inout 		          		PS2_CLK,
	//inout 		          		PS2_CLK2,
	//inout 		          		PS2_DAT,
	//inout 		          		PS2_DAT2,

	//////////// SW //////////
	input 		     [9:0]		SW,

	//////////// Video-In //////////
	//input 		          		TD_CLK27,
	//input 		     [7:0]		TD_DATA,
	//input 		          		TD_HS,
	//output		          		TD_RESET_N,
	//input 		          		TD_VS,

	//////////// VGA //////////
	output		          		VGA_BLANK_N,
	output		     [7:0]		VGA_B,
	output		          		VGA_CLK,
	output		     [7:0]		VGA_G,
	output		          		VGA_HS,
	output		     [7:0]		VGA_R,
	output		          		VGA_SYNC_N,
	output		          		VGA_VS,

	// Soccer ball inputs
	input 			 [7:0] 		ball_x,
	input 			 [6:0] 		ball_y,
	input 							ball_active,
	
	input            [7:0]       keeper_x,
    input                        keeper_diving,
    input                        dive_right,
	input 			 [6:0] 	   keeper_y,
	input 							keeper_active,

	// Scoreboard
	input 			 [2:0] 		score,
	input            [1:0]       shot_power,
    input                        shot_charging,
    input                        show_result,
    input [1:0]                  shot_result,
    input                        game_over,
    input 			 [2:0] 		round
	
	//////////// GPIO_0, GPIO_0 connect to GPIO Default //////////
	//inout 		    [35:0]		GPIO_0,

	//////////// GPIO_1, GPIO_1 connect to GPIO Default //////////
	//inout 		    [35:0]		GPIO_1

);

// Turn off all displays.
assign HEX0 = 7'h00;
assign HEX1 = 7'h00;
assign HEX2 = 7'h00;
assign HEX3 = 7'h00;

// Clock and reset
wire clk;
wire rst;

assign clk = CLOCK_50;
assign rst = KEY[0];

// VGA signals
wire active_pixels;
wire frame_done;
wire [9:0] x;
wire [9:0] y;

// Framebuffer write signals
reg [14:0] the_vga_draw_frame_write_mem_address;
reg [23:0] the_vga_draw_frame_write_mem_data;
reg the_vga_draw_frame_write_a_pixel;

// Connect to the original VGA frame driver
vga_frame_driver my_frame_driver(
    .clk(clk),
    .rst(rst),
	 
	 .score(score),
    .round(round),
    .shot_power(shot_power),
    .shot_charging(shot_charging),
    .show_result(show_result), .shot_result(shot_result), .game_over(game_over),
	 
	  // Soccer ball connections
    .ball_x(ball_x),
    .ball_y(ball_y),
    .ball_active(ball_active),
	 
	 .keeper_x(keeper_x),
     .keeper_diving(keeper_diving), .dive_right(dive_right),
	 .keeper_y(keeper_y),
	 .keeper_active(keeper_active),

    .active_pixels(active_pixels),
    .frame_done(frame_done),

    .x(x),
    .y(y),

    .VGA_BLANK_N(VGA_BLANK_N),
    .VGA_CLK(VGA_CLK),
    .VGA_HS(VGA_HS),
    .VGA_SYNC_N(VGA_SYNC_N),
    .VGA_VS(VGA_VS),

    .VGA_B(VGA_B),
    .VGA_G(VGA_G),
    .VGA_R(VGA_R),

    .the_vga_draw_frame_write_mem_address(
        the_vga_draw_frame_write_mem_address
    ),

    .the_vga_draw_frame_write_mem_data(
        the_vga_draw_frame_write_mem_data
    ),

    .the_vga_draw_frame_write_a_pixel(
        the_vga_draw_frame_write_a_pixel
    )
);

// ------------------------------------------------
// SOCCER FIELD DRAWING
// ------------------------------------------------

// The framebuffer resolution is 160 x 120.
// Each stored pixel represents a 4 x 4 VGA block.

reg [7:0] draw_x;
reg [6:0] draw_y;

reg draw_active;

// Current pixel color
reg [23:0] pixel_color;

// Arcade penalty-shootout scene, 160 x 120 virtual pixels.
// Static-only test: do not continually rewrite the framebuffer.
always @(*) begin
    // Alternating horizontal grass stripes.
    if ((draw_y / 12) % 2 == 0)
        pixel_color = 24'h218F32;
    else
        pixel_color = 24'h2BA43B;

    // Distant goal shadow and net interior.
    if (draw_x >= 25 && draw_x <= 135 && draw_y >= 13 && draw_y <= 45)
        pixel_color = 24'h315D35;

    // Net vertical strands, then horizontal strands.
    if (draw_x >= 27 && draw_x <= 133 && draw_y >= 14 && draw_y <= 43 &&
        ((draw_x % 7) == 0 || (draw_y % 6) == 0))
        pixel_color = 24'hA9BCA7;

    // Goal frame: thick white posts and crossbar.
    if ((draw_y >= 11 && draw_y <= 13 && draw_x >= 23 && draw_x <= 137) ||
        (draw_x >= 23 && draw_x <= 25 && draw_y >= 11 && draw_y <= 46) ||
        (draw_x >= 135 && draw_x <= 137 && draw_y >= 11 && draw_y <= 46))
        pixel_color = 24'hFFFFFF;

    // Goal line and penalty area perspective markings.
    if ((draw_y == 47 && draw_x >= 15 && draw_x <= 145) ||
        (draw_y == 84 && draw_x >= 5 && draw_x <= 155) ||
        (draw_x == 5 && draw_y >= 84 && draw_y <= 119) ||
        (draw_x == 155 && draw_y >= 84 && draw_y <= 119))
        pixel_color = 24'hE8F4E8;

    // Goalkeeper is rendered as a moving overlay in Version 5.

    // Penalty taker: red jersey, white shorts, red socks.
    if (draw_x >= 74 && draw_x <= 81 && draw_y >= 89 && draw_y <= 101)
        pixel_color = 24'hC92730;
    if (draw_x >= 75 && draw_x <= 80 && draw_y >= 84 && draw_y <= 88)
        pixel_color = 24'hE8B48B;
    if (draw_x >= 74 && draw_x <= 81 && draw_y >= 102 && draw_y <= 106)
        pixel_color = 24'hF5F5F5;
    if ((draw_x >= 74 && draw_x <= 76 && draw_y >= 107 && draw_y <= 115) ||
        (draw_x >= 79 && draw_x <= 81 && draw_y >= 107 && draw_y <= 115))
        pixel_color = 24'hC92730;
    if (draw_x >= 82 && draw_x <= 84 && draw_y >= 93 && draw_y <= 102)
        pixel_color = 24'hE8B48B;

    // The ball is now a moving VGA overlay at (86,82), not a static
    // framebuffer sprite. Keep the penalty spot unobtrusive.
    // No static white ball/spot; the animated ball is the only ball.
end

// ------------------------------------------------
// FRAMEBUFFER DRAWING COUNTER
// ------------------------------------------------

always @(posedge clk or negedge rst) begin

    if (rst == 1'b0) begin

        draw_x <= 8'd0;
        draw_y <= 7'd0;

        draw_active <= 1'b1;

        the_vga_draw_frame_write_mem_address <= 15'd0;
        the_vga_draw_frame_write_mem_data <= 24'd0;
        the_vga_draw_frame_write_a_pixel <= 1'b0;

    end

    else begin

        if (draw_active) begin

            // Calculate the framebuffer address.
            // Preserve the original column-major layout.
            the_vga_draw_frame_write_mem_address
                <= (draw_x * 15'd120) + draw_y;

            // Write the current pixel color.
            the_vga_draw_frame_write_mem_data <= pixel_color;

            the_vga_draw_frame_write_a_pixel <= 1'b1;

            // Move to the next framebuffer coordinate.
            if (draw_y == 7'd119) begin

                draw_y <= 7'd0;

                if (draw_x == 8'd159) begin

                    draw_x <= 8'd0;
                    draw_active <= 1'b0;

                end
                else begin

                    draw_x <= draw_x + 1'b1;

                end

            end
            else begin

                draw_y <= draw_y + 1'b1;

            end

        end

        else begin

            // Stop writing after the entire field is drawn.
            the_vga_draw_frame_write_a_pixel <= 1'b0;

        end

    end

end

// Show drawing progress on LEDs
assign LEDR = {
    draw_active,
    draw_x[3:0],
    draw_y[4:0]
};

endmodule