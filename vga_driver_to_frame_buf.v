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
	
	input            [6:0]         keeper_y,
	input 							keeper_active,
    input keeper_diving, dive_right,

	// Scoreboard
	input menu_visible,
    input shot_start,
    input [1:0] shot_power,
    input shot_charging, meter_visible, meter_aiming,
    input current_team,
    input [2:0] blue_goals, red_goals,
    input [4:0] blue_hit,blue_fail,red_hit,red_fail,
    input game_over
	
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
	 
	 .menu_visible(menu_visible),
    .shot_start(shot_start),
    .shot_power(shot_power),
    .shot_charging(shot_charging),
    .meter_visible(meter_visible),
    .meter_aiming(meter_aiming),
    .current_team(current_team),
    .blue_goals(blue_goals),.red_goals(red_goals),
    .blue_hit(blue_hit),.blue_fail(blue_fail),
    .red_hit(red_hit),.red_fail(red_fail),
    .game_over(game_over),
	 
	  // Soccer ball connections
    .ball_x(ball_x),
    .ball_y(ball_y),
    .ball_active(ball_active),
	 
	 .keeper_y(keeper_y),
	 .keeper_active(keeper_active),
     .keeper_diving(keeper_diving), .dive_right(dive_right),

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

// TV-style soccer penalty field, designed for the 160x120 framebuffer.
// Team scores, goalkeeper, ball and kicker are drawn separately by
// vga_frame_driver.v; they are not modified here.
// The top 29 rows remain dark so the two-team scoreboard is readable.
wire [7:0] stripe_index = draw_y >> 4;
wire grass_dots = ((draw_x[2:0] == 3'd0) && (draw_y[2:0] == 3'd2));
// Straight penalty-area sides outside the widened goal.
wire [7:0] box_left = 8'd23;
wire [7:0] box_right = 8'd137;

always @(*) begin
    // Broadcast-style pitch stripes and small grass highlights.
    pixel_color = stripe_index[0] ? 24'h168242 : 24'h1C9147;
    if (grass_dots)
        pixel_color = stripe_index[0] ? 24'h198849 : 24'h239950;

    // Dark stands behind the net and under the score overlay.
    if (draw_y <= 7'd29)
        pixel_color = 24'h091429;
    else if (draw_y <= 7'd34) begin
        pixel_color = 24'h273443;
        // Small stadium crowd highlights.
        if ((draw_x[2:0] == 3'd1) || (draw_x[3:0] == 4'd9))
            pixel_color = 24'h78818E;
    end
    else if (draw_y <= 7'd39 &&
             ((draw_x < 8'd23) || (draw_x > 8'd137)))
        pixel_color = 24'h4A3838;

    // Advertising boards, outside the goal; text-free for 160x120.
    if ((draw_y >= 7'd40) && (draw_y <= 7'd46) &&
        ((draw_x <= 8'd22) || (draw_x >= 8'd138))) begin
        pixel_color = 24'h183870;
        if (draw_y == 7'd40 || draw_y == 7'd46)
            pixel_color = 24'hD9E0DE;
        else if (draw_x[3:0] == 4'd0)
            pixel_color = 24'hE0D5A0;
    end

    // Wide goal matching Version 12's horizontal extent (23..137).
    // Keep the existing stadium layout and goal height.
    if ((draw_x >= 8'd23) && (draw_x <= 8'd137) &&
        (draw_y >= 7'd33) && (draw_y <= 7'd55))
        pixel_color = 24'h123D30;

    if ((draw_x >= 8'd26) && (draw_x <= 8'd134) &&
        (draw_y >= 7'd35) && (draw_y <= 7'd52)) begin
        pixel_color = 24'h164C39;
        if (((draw_x - 8'd26) % 6 == 0) ||
            ((draw_y - 7'd35) % 4 == 0))
            pixel_color = 24'hA5C5B5;
    end

    // Three-pixel posts, crossbar and ground line.
    if ((((draw_x >= 8'd23) && (draw_x <= 8'd25)) ||
          ((draw_x >= 8'd135) && (draw_x <= 8'd137))) &&
         (draw_y >= 7'd32) && (draw_y <= 7'd53))
        pixel_color = 24'hF4F5F2;
    if ((draw_x >= 8'd23) && (draw_x <= 8'd137) &&
        ((draw_y == 7'd32) || (draw_y == 7'd33) ||
         (draw_y == 7'd53)))
        pixel_color = 24'hFFFFFF;

    // Straight penalty-area markings.
    // Side lines extend vertically from the outer edges of the goalposts.
    if ((draw_y >= 7'd53) && (draw_y <= 7'd82) &&
        ((draw_x == box_left) || (draw_x == box_right)))
        pixel_color = 24'hF5F7EA;
    if ((draw_y == 7'd82) &&
        (draw_x >= box_left) && (draw_x <= box_right))
        pixel_color = 24'hF5F7EA;

    // Lower penalty arc, behind the kicker.
    if ((draw_y == 7'd102 &&
         ((draw_x >= 8'd53 && draw_x <= 8'd57) ||
          (draw_x >= 8'd103 && draw_x <= 8'd107))) ||
        (draw_y == 7'd104 &&
         ((draw_x >= 8'd58 && draw_x <= 8'd63) ||
          (draw_x >= 8'd97 && draw_x <= 8'd102))) ||
        (draw_y == 7'd106 &&
         ((draw_x >= 8'd64 && draw_x <= 8'd69) ||
          (draw_x >= 8'd91 && draw_x <= 8'd96))))
        pixel_color = 24'hEAF0E5;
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