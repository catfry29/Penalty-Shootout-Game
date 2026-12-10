// Adapter between the original game coordinates and Version 12 keeper logic.
module goalkeeper_movement (
 input clk, rst_n, start_shot,
 input [1:0] difficulty, shot_height,
 input [7:0] ball_x,
 input [6:0] ball_y,
 input ball_active, aiming, game_started,
 output [6:0] keeper_y,
 output keeper_active, keeper_diving, dive_right
);
 wire [7:0] patrol_x, effective_x;
 wire [7:0] progress = ball_x <= 30 ? 0 : ball_x >= 157 ? 127 : ball_x-30;
 wire [15:0] travel = progress * 16'd44;
 wire [6:0] screen_y = 7'd96 - travel / 16'd127;
 wire signed [10:0] aim_delta = $signed({4'b0,ball_y}) - 11'sd60;
 wire signed [10:0] screen_x = 11'sd80 + (aim_delta * 11'sd3)/11'sd2;
 wire [4:0] dive_distance;
 goalkeeper_auto_x patrol (.clk(clk),.rst_n(rst_n),.difficulty(difficulty),
   .pause_movement(keeper_diving || !game_started),.keeper_x(patrol_x),.moving_right());
 keeper_dive_v10b dive (.clk(clk),.rst_n(rst_n),.round_restart(aiming || start_shot),
   .charging(1'b0),.flying(ball_active),.ball_y(screen_y),.ball_x(screen_x[7:0]),
   .keeper_patrol_x(patrol_x),.diving(keeper_diving),.dive_right(dive_right),
   .dive_distance(dive_distance),.keeper_effective_x(effective_x));
 // Existing renderer maps keeper_y + 20 to screen X.
 // Keep the full diving sprite (up to 14 pixels from center) inside the posts.
 wire [7:0] bounded_x = effective_x < 8'd40 ? 8'd40 :
                        effective_x > 8'd120 ? 8'd120 : effective_x;
 assign keeper_y = bounded_x - 8'd20;
 assign keeper_active = 1'b1;
endmodule
