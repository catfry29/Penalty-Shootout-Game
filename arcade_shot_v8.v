// Standalone arcade-perspective shot controller (160x120 coordinates).
// Does not connect to VGA or replace existing gameplay modules.
module arcade_shot_v8 #(
    parameter integer POWER_TICK = 33333333, // ~0.667 seconds per level; full in ~2 seconds
    parameter integer BALL_TICK = 250000, // base tick; overridden by power-specific dividers
    parameter integer LAUNCH_DELAY_TICKS = 17500000 // 350 ms at 50 MHz
)(
    input wire clk, rst_n, button_n, round_restart,
    input wire [1:0] direction, height,
    input wire [7:0] keeper_x,
    input wire keeper_diving,
    output reg [7:0] ball_x,
    output reg [6:0] ball_y,
    output reg [1:0] power,
    output reg charging, flying, waiting_launch,
    output reg shot_done,
    output reg [1:0] result
);
    localparam [7:0] START_X=8'd86;
    localparam [6:0] START_Y=7'd82, END_Y=7'd35;
    reg sync1, sync2, prev_button;
    reg [31:0] power_count, ball_count, launch_count;
    reg signed [9:0] vx;
    reg [1:0] latched_height;
    wire near_keeper = (ball_x >= keeper_x) ?
      ((ball_x - keeper_x) <= (keeper_diving ? 8'd12 : 8'd8)) :
      ((keeper_x - ball_x) <= (keeper_diving ? 8'd12 : 8'd8));
    reg [6:0] steps;
    reg [31:0] ball_divider;
    reg [1:0] speed_step;
    wire press = prev_button && !sync2;
    wire release_button = !prev_button && sync2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync1<=1'b1; sync2<=1'b1; prev_button<=1'b1;
            ball_x<=START_X; ball_y<=START_Y; power<=0;
            charging<=0; flying<=0; waiting_launch<=0; launch_count<=0; shot_done<=0; result<=0;
            power_count<=0; ball_count<=0; vx<=0;
            latched_height<=0; steps<=0; speed_step<=1; ball_divider<=500000;
        end else begin
            sync1<=button_n; sync2<=sync1; prev_button<=sync2;
            shot_done<=0;
            if (round_restart) begin
                ball_x<=START_X; ball_y<=START_Y; power<=0;
                charging<=0; flying<=0; waiting_launch<=0;
                power_count<=0; ball_count<=0; launch_count<=0;
                steps<=0; vx<=0;
            end else if (press && !flying && !waiting_launch) begin
                charging<=1; power<=0; power_count<=0; result<=0;
                ball_x<=START_X; ball_y<=START_Y; steps<=0;
            end else if (charging && !sync2) begin
                if (power_count >= POWER_TICK-1) begin
                    power_count<=0;
                    if (power<3) power<=power+1'b1;
                end else power_count<=power_count+1'b1;
            end else if (charging && release_button) begin
                charging<=0; waiting_launch<=1; launch_count<=0; ball_count<=0;
                latched_height<=height;
                // Four distinct travel speeds, with 0 the slowest and 3 the fastest.
                speed_step<=2'd1;
                case (power)
                    2'd0: ball_divider<=32'd500000;
                    2'd1: ball_divider<=32'd350000;
                    2'd2: ball_divider<=32'd250000;
                    default: ball_divider<=32'd150000;
                endcase
                case (direction)
                    2'b00: vx<=-10'sd1;
                    2'b10: vx<=10'sd1;
                    default: vx<=10'sd0;
                endcase
            end else if (waiting_launch) begin
                if (launch_count >= LAUNCH_DELAY_TICKS-1) begin
                    waiting_launch<=0;
                    flying<=1;
                    ball_count<=0;
                end else launch_count<=launch_count+1'b1;
            end else if (flying) begin
                if (ball_count >= ball_divider-1) begin
                    ball_count<=0;
                    // Horizontal displacement advances every other movement tick.
                    if (steps[0]) ball_x <= ball_x + vx;
                    if (ball_y <= 7'd51 + speed_step &&
                        ball_y >= 7'd51 && latched_height != 2'b11 &&
                        near_keeper) begin
                        ball_y<=7'd51;
                        flying<=0;
                        shot_done<=1;
                        result<=2'b10;
                    end else if (ball_y <= END_Y+speed_step) begin
                        ball_y<=END_Y;
                        flying<=0;
                        shot_done<=1;
                        result <= (latched_height == 2'b11) ? 2'b11 : 2'b01;
                    end else ball_y<=ball_y-speed_step;
                    steps<=steps+1'b1;
                end else ball_count<=ball_count+1'b1;
            end
        end
    end
endmodule
