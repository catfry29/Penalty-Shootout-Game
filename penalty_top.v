// Soccer Penalty Shootout - integration for the legacy-coordinate
// penalty-view VGA driver and updated movement/collision modules.
// Replace the contents of the existing penalty_top.v with this code.
module penalty_top (
    input CLOCK_50,
    input [3:0] KEY,
    input [9:0] SW,
    output [9:0] LEDR,
    output [6:0] HEX0,
    output [6:0] HEX1,
    output [6:0] HEX2,
    output [6:0] HEX3,
    output VGA_BLANK_N,
    output [7:0] VGA_B,
    output VGA_CLK,
    output [7:0] VGA_G,
    output VGA_HS,
    output [7:0] VGA_R,
    output VGA_SYNC_N,
    output VGA_VS
);
    wire clk = CLOCK_50;
    wire rst_n = KEY[0];  // active-low pushbutton reset

    // Synchronize KEY[3] and produce one start pulse on press.
    reg start_sync1, start_sync2, start_previous;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start_sync1 <= 1'b1;
            start_sync2 <= 1'b1;
            start_previous <= 1'b1;
        end else begin
            start_sync1 <= KEY[3];
            start_sync2 <= start_sync1;
            start_previous <= start_sync2;
        end
    end
    wire start_pulse = start_previous && !start_sync2;

    wire [1:0] direction, height, power_level, difficulty;
    wire shoot_pulse, allow_shooting, game_over, game_finished;
    wire charging;
    wire [2:0] game_state, round_number;
    // Legacy score and per-team round diagnostic.
    wire [2:0] score, shots_taken;

    // Two-team scoring signals; these will feed the new scoreboard later.
    wire [2:0] blue_goals, red_goals;
    wire [2:0] blue_shots, red_shots;
    wire [4:0] blue_hit, blue_fail, red_hit, red_fail;
    wire [3:0] total_shots;
    wire current_team;
    wire goal_pulse, save_pulse, miss_pulse;
    wire [1:0] shot_result;
    wire [7:0] ball_x;
    wire [6:0] ball_y, keeper_y;
    wire ball_active, ball_done, keeper_active;
    wire keeper_diving, dive_right;

    shoot_control shooting_unit (
        .clk(clk),
        .rst_n(rst_n),
        .allow_shooting(allow_shooting),
        .power_button_n(KEY[1]),
        .direction_switches(SW[1:0]),
        .height_switches(SW[3:2]),
        .direction(direction),
        .height(height),
        .power_level(power_level),
        .charging(charging),
        .shoot_pulse(shoot_pulse)
    );

    Game_fsm game_fsm_unit (
        .clk(clk),
        .rst_n(rst_n),
        .start_button(start_pulse),
        .shoot_pulse(shoot_pulse),
        .goal_pulse(goal_pulse),
        .save_pulse(save_pulse),
        .miss_pulse(miss_pulse),
        .shots_taken(total_shots),
        .game_state(game_state),
        .round_number(round_number),
        .difficulty(difficulty),
        .allow_shooting(allow_shooting),
        .game_over(game_over)
    );

    // Current movement modules use legacy coordinates.
    // The VGA sprite driver maps them to the top-centered penalty view.
    ball_movement ball_movement_unit (
        .clk(clk),
        .rst_n(rst_n),
        .start_shot(shoot_pulse),
        .direction(direction),
        .height(height),
        .power_level(power_level),
        .ball_x(ball_x),
        .ball_y(ball_y),
        .ball_active(ball_active),
        .ball_done(ball_done)
    );

    goalkeeper_movement goalkeeper_movement_unit (
        .clk(clk),
        .rst_n(rst_n),
        .start_shot(shoot_pulse),
        .difficulty(difficulty),
        .shot_height(height),
        .ball_x(ball_x), .ball_y(ball_y), .ball_active(ball_active),
        .aiming(allow_shooting), .game_started(game_state == 3'd1 || game_state == 3'd2),
        .keeper_diving(keeper_diving), .dive_right(dive_right),
        .keeper_y(keeper_y),
        .keeper_active(keeper_active)
    );

    Collision_detection collision_detection_unit (
        .clk(clk),
        .rst_n(rst_n),
        .ball_active(ball_active),
        .ball_done(ball_done),
        .keeper_diving(keeper_diving),
        .ball_y(ball_y),
        .keeper_y(keeper_y),
        .goal_pulse(goal_pulse),
        .save_pulse(save_pulse),
        .miss_pulse(miss_pulse),
        .shot_result(shot_result)
    );

    Scorer_counter scorer_counter_unit (
        .clk(clk),
        .rst_n(rst_n),
        .goal_pulse(goal_pulse),
        .save_pulse(save_pulse),
        .miss_pulse(miss_pulse),
        .blue_goals(blue_goals),
        .red_goals(red_goals),
        .blue_shots(blue_shots),
        .red_shots(red_shots),
        .blue_hit(blue_hit),
        .blue_fail(blue_fail),
        .red_hit(red_hit),
        .red_fail(red_fail),
        .total_shots(total_shots),
        .current_team(current_team),
        .game_finished(game_finished)
    );

    // Legacy display: show Blue goals and completed penalty attempts.
    // Show completed pairs of penalties on the diagnostic LEDs.
    assign score = blue_goals;
    assign shots_taken = total_shots[3:1];

    // Sprites appear after starting, including between shots.
    wire sprites_visible = (game_state != 3'd0);
    wire [9:0] unused_display_leds;

    vga_driver_to_frame_buf display_system (
        .CLOCK_50(CLOCK_50),
        .KEY(KEY),
        .SW(SW),
        .HEX0(HEX0),
        .HEX1(HEX1),
        .HEX2(HEX2),
        .HEX3(HEX3),
        .LEDR(unused_display_leds),
        .ball_x(ball_x),
        .ball_y(ball_y),
        .ball_active(sprites_visible),
        .keeper_y(keeper_y),
        .keeper_active(sprites_visible),
        .keeper_diving(keeper_diving), .dive_right(dive_right),

        // Two-team Champions League-style scoreboard
        .menu_visible(game_state == 3'd0),
        .shot_start(shoot_pulse),
        .shot_power(power_level),
        .shot_charging(charging),
        .meter_visible(sprites_visible && !game_over),
        .meter_aiming(allow_shooting),
        .current_team(current_team),
        .blue_goals(blue_goals),
        .red_goals(red_goals),
        .blue_hit(blue_hit),
        .blue_fail(blue_fail),
        .red_hit(red_hit),
        .red_fail(red_fail),
        .game_over(game_over),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_B(VGA_B),
        .VGA_CLK(VGA_CLK),
        .VGA_G(VGA_G),
        .VGA_HS(VGA_HS),
        .VGA_R(VGA_R),
        .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_VS(VGA_VS)
    );

    // TEMPORARY LED DIAGNOSTICS - restore score LEDs after testing.
    assign LEDR[1:0] = direction;       // captured on KEY[1] release
    assign LEDR[3:2] = SW[1:0];        // live direction switch setting
    assign LEDR[4]   = ball_active;
    assign LEDR[5]   = allow_shooting;
    assign LEDR[6]   = game_over;
    assign LEDR[9:7] = shots_taken;
endmodule
