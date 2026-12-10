// Compatible with the existing penalty-view vga_frame_driver.v
// which maps legacy ball coordinates (30..157, 50..70)
// onto visible penalty-screen coordinates (80,96) toward the goal.
module ball_movement #(
    parameter MOVE_DIVIDER = 1500000
)(
    input clk,
    input rst_n,
    input start_shot,
    input [1:0] direction,
    input [1:0] height,
    input [1:0] power_level,
    output reg [7:0] ball_x,
    output reg [6:0] ball_y,
    output reg ball_active,
    output reg ball_done
);

    reg [31:0] move_timer;
    reg [1:0] power_latched;
    reg [6:0] target_y;
    reg [2:0] steer_counter;

    // Larger power => less time between ball positions.
    // Clamping to at least one clock avoids a zero divider.
    wire [31:0] period_unclamped =
        (power_latched == 2'd0) ? (MOVE_DIVIDER * 6) / 5 :
        (power_latched == 2'd1) ? (MOVE_DIVIDER * 3) / 4 :
        (power_latched == 2'd2) ? MOVE_DIVIDER / 2 :
                                  MOVE_DIVIDER / 4;
    wire [31:0] move_period = (period_unclamped == 0) ?
                               32'd1 : period_unclamped;

    // Legacy end positions correspond to left, center and right
    // in the existing VGA coordinate translator.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ball_x <= 8'd30;
            ball_y <= 7'd60;
            ball_active <= 1'b0;
            ball_done <= 1'b0;
            move_timer <= 0;
            power_latched <= 0;
            target_y <= 7'd60;
            steer_counter <= 0;
        end else if (start_shot && !ball_active) begin
            ball_x <= 8'd30;
            ball_y <= 7'd60;
            ball_active <= 1'b1;
            ball_done <= 1'b0;
            move_timer <= 0;
            power_latched <= power_level;
            steer_counter <= 0;
            case (direction)
                2'b00: target_y <= 7'd36; // left
                2'b01: target_y <= 7'd60; // center
                2'b10: target_y <= 7'd84; // right
                default: target_y <= 7'd60;
            endcase
        end else if (ball_active) begin
            if (move_timer >= move_period - 1'b1) begin
                move_timer <= 0;
                if (ball_x >= 8'd155) begin
                    // The VGA translator places x=157 on the goal line.
                    ball_x <= 8'd157;
                    ball_y <= target_y;
                    ball_active <= 1'b0;
                    ball_done <= 1'b1;
                end else begin
                    ball_x <= ball_x + 8'd2;
                    // Gradually steer to the selected left/center/right
                    // destination over approximately 60 movement ticks.
                    if (steer_counter == 3'd1) begin
                        steer_counter <= 0;
                        if (ball_y < target_y)
                            ball_y <= ball_y + 7'd1;
                        else if (ball_y > target_y)
                            ball_y <= ball_y - 7'd1;
                    end else begin
                        steer_counter <= steer_counter + 3'd1;
                    end
                end
            end else begin
                move_timer <= move_timer + 1'b1;
            end
        end
    end

    // Height remains reserved for the later trajectory and collision
    // update; this first movement test targets left/center/right.
endmodule
