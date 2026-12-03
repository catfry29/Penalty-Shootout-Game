// Keeper commits to a lateral dive as the ball approaches the goal.
// All positions are 160x120 virtual pixels; 50 MHz clock.
module keeper_dive_v10b (
    input wire clk, rst_n, round_restart,
    input wire charging, flying,
    input wire [6:0] ball_y,
    input wire [7:0] ball_x, keeper_patrol_x,
    output reg diving,
    output reg dive_right,
    output reg [4:0] dive_distance,
    output wire [7:0] keeper_effective_x
);
    reg [31:0] dive_timer;
    // Trigger once the ball reaches the keeper approach zone.
    // A dive lasts visually until the next shot is charged.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            diving <= 1'b0;
            dive_right <= 1'b1;
            dive_distance <= 5'd0;
            dive_timer <= 32'd0;
        end else if (charging || round_restart) begin
            diving <= 1'b0;
            dive_distance <= 5'd0;
            dive_timer <= 32'd0;
        end else if (!diving && flying && ball_y <= 7'd67) begin
            diving <= 1'b1;
            dive_right <= ball_x >= keeper_patrol_x;
            dive_distance <= 5'd0;
            dive_timer <= 32'd0;
        end else if (diving && dive_distance < 5'd12) begin
            if (dive_timer >= 32'd624999) begin // one pixel every 12.5 ms
                dive_timer <= 32'd0;
                dive_distance <= dive_distance + 5'd1;
            end else dive_timer <= dive_timer + 32'd1;
        end
    end
    assign keeper_effective_x = diving ?
        (dive_right ? keeper_patrol_x + {3'd0,dive_distance} :
                      keeper_patrol_x - {3'd0,dive_distance}) : keeper_patrol_x;
endmodule
