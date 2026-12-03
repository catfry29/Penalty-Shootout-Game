// Version 4 isolated VGA ball animation test. Original penalty_top is untouched.
module arcade_vga_ball_top (
 input CLOCK_50, input [3:0] KEY, input [9:0] SW,
 output [9:0] LEDR, output [6:0] HEX0, HEX1, HEX2, HEX3,
 output VGA_BLANK_N, output [7:0] VGA_B, output VGA_CLK,
 output [7:0] VGA_G, output VGA_HS, output [7:0] VGA_R,
 output VGA_SYNC_N, output VGA_VS
);
 wire [7:0] ball_x;
 wire [6:0] ball_y;
 wire [1:0] power;
 wire charging, flying, waiting_launch, shot_done;
 wire [1:0] shot_result;
 wire [2:0] shots_taken, goals, current_round;
 wire [1:0] auto_difficulty;
 wire game_over;
 wire round_hold, round_restart;
 arcade_auto_round_v11 auto_round (
   .clk(CLOCK_50), .rst_n(KEY[0]), .shot_done(shot_done),
   .game_over(game_over), .hold_result(round_hold), .restart(round_restart)
 );
 wire [6:0] graphics_hex0, graphics_hex1, graphics_hex2, graphics_hex3;
 arcade_rounds_v7 rounds (
   .clk(CLOCK_50), .rst_n(KEY[0]), .shot_done(shot_done),
   .shot_result(shot_result), .shots_taken(shots_taken),
   .goals(goals), .current_round(current_round),
   .difficulty(auto_difficulty), .game_over(game_over)
 );
 hex7seg_v7 score_display (.digit({1'b0, goals}), .segments(HEX0));
 hex7seg_v7 round_display (.digit({1'b0, current_round}), .segments(HEX2));
 assign HEX1 = 7'b1111111;
 assign HEX3 = 7'b1111111;
 arcade_shot_v8 shot (
   .clk(CLOCK_50), .rst_n(KEY[0]), .button_n(KEY[1] | game_over | round_hold), .round_restart(round_restart),
   .direction(SW[1:0]), .height(SW[3:2]),
   .keeper_x(keeper_effective_x), .keeper_diving(keeper_diving), .result(shot_result),
   .ball_x(ball_x), .ball_y(ball_y), .power(power),
   .charging(charging), .flying(flying), .waiting_launch(waiting_launch), .shot_done(shot_done)
 );
 wire [7:0] keeper_x;
 wire [7:0] keeper_effective_x;
 wire keeper_diving, dive_right;
 wire [4:0] dive_distance;
 keeper_dive_v10b dive (
   .clk(CLOCK_50), .rst_n(KEY[0]), .round_restart(round_restart), .charging(charging), .flying(flying),
   .ball_y(ball_y), .ball_x(ball_x), .keeper_patrol_x(keeper_x),
   .diving(keeper_diving), .dive_right(dive_right),
   .dive_distance(dive_distance), .keeper_effective_x(keeper_effective_x)
 );
 wire keeper_moving_right;
 goalkeeper_auto_x keeper (
   .clk(CLOCK_50), .rst_n(KEY[0]), .difficulty(auto_difficulty),
   .pause_movement(keeper_diving),
   .keeper_x(keeper_x), .moving_right(keeper_moving_right)
 );
 // Show the moving ball without writing it into the framebuffer.
 // Version 5: moving goalkeeper overlay; static keeper removed from background.
 wire [9:0] unused_leds;
 vga_driver_to_frame_buf graphics (
   .CLOCK_50(CLOCK_50), .KEY(KEY), .SW(SW),
   .LEDR(unused_leds), .HEX0(graphics_hex0), .HEX1(graphics_hex1),
   .HEX2(graphics_hex2), .HEX3(graphics_hex3),
   .ball_x(ball_x), .ball_y(ball_y), .ball_active(1'b1),
   .keeper_x(keeper_effective_x), .keeper_y(7'd40), .keeper_active(1'b1),
   .keeper_diving(keeper_diving), .dive_right(dive_right),
   .score(goals), .round(shots_taken),
   .shot_power(power), .shot_charging(charging),
   .show_result(round_hold), .shot_result(shot_result), .game_over(game_over),
   .VGA_BLANK_N(VGA_BLANK_N), .VGA_B(VGA_B),
   .VGA_CLK(VGA_CLK), .VGA_G(VGA_G), .VGA_HS(VGA_HS),
   .VGA_R(VGA_R), .VGA_SYNC_N(VGA_SYNC_N), .VGA_VS(VGA_VS)
 );
 // LEDR[8:7] latched result: 01 goal, 10 save, 11 miss.
 assign LEDR = {game_over, shot_result, keeper_x[5],
                power, waiting_launch, shot_done, flying, charging};
endmodule
