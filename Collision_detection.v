
module Collision_detection #(
    parameter [6:0] GOAL_LEFT  = 7'd24,
    parameter [6:0] GOAL_RIGHT = 7'd96,
    parameter [6:0] KEEPER_REACH = 7'd6
)(
    input clk,
    input rst_n,

    input ball_active,
    input ball_done,
    input keeper_diving,

    input [6:0] ball_y,
    input [6:0] keeper_y,

    output reg goal_pulse,
    output reg save_pulse,
    output reg miss_pulse,

    output reg [1:0] shot_result
);

    // Result encoding:
    // 00 = NONE
    // 01 = GOAL
    // 10 = SAVE
    // 11 = MISS

    reg shot_evaluated;

    // Distance between the ball and goalkeeper
    // in the temporary legacy aiming coordinates.
    wire [10:0] distance;
    wire signed [10:0] aim_delta = $signed({4'b0,ball_y}) - 11'sd60;
    wire signed [10:0] screen_ball = 11'sd80 + (aim_delta * 11'sd3)/11'sd2;
    wire signed [10:0] screen_keeper = 11'sd20 + $signed({4'b0,keeper_y});

    assign distance =
        (screen_ball >= screen_keeper) ?
        (screen_ball - screen_keeper) :
        (screen_keeper - screen_ball);

    // Ball is within goal opening
    wire inside_goal;

    assign inside_goal =
        (ball_y >= GOAL_LEFT) &&
        (ball_y <= GOAL_RIGHT);

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            goal_pulse     <= 1'b0;
            save_pulse     <= 1'b0;
            miss_pulse     <= 1'b0;

            shot_result    <= 2'b00;
            shot_evaluated <= 1'b0;
        end

        else begin

            // Default: one-clock result pulses
            goal_pulse <= 1'b0;
            save_pulse <= 1'b0;
            miss_pulse <= 1'b0;

            // Re-arm collision detection
            // when a new shot begins.
            if (ball_active) begin
                shot_evaluated <= 1'b0;
                shot_result    <= 2'b00;
            end

            // Evaluate the result only once
            // after the ball finishes moving.
            else if (ball_done && !shot_evaluated) begin

                shot_evaluated <= 1'b1;

                if (!inside_goal) begin
                    miss_pulse  <= 1'b1;
                    shot_result <= 2'b11;
                end

                else if (distance <= (keeper_diving ? 11'd12 : 11'd8)) begin
                    save_pulse  <= 1'b1;
                    shot_result <= 2'b10;
                end

                else begin
                    goal_pulse  <= 1'b1;
                    shot_result <= 2'b01;
                end

            end

        end
    end

endmodule
