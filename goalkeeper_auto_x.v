// Independent horizontal goalkeeper controller for the 160x120 framebuffer.
// NOT connected to penalty_top yet: safe to simulate while static VGA is tested.
module goalkeeper_auto_x #(
    parameter integer EASY_DIVIDER = 6000000,
    parameter integer MEDIUM_DIVIDER = 2962963,
    parameter integer HARD_DIVIDER = 1333333,
    parameter [7:0] LEFT_BOUND = 8'd48,
    parameter [7:0] RIGHT_BOUND = 8'd112,
    parameter [7:0] CENTER = 8'd80
)(
    input wire clk,
    input wire rst_n,
    input wire [1:0] difficulty,
    input wire pause_movement,
    output reg [7:0] keeper_x,
    output reg moving_right
);
    reg [31:0] timer;
    reg [31:0] divider;

    always @(*) begin
        case (difficulty)
            2'b00: divider = EASY_DIVIDER;
            2'b01: divider = MEDIUM_DIVIDER;
            2'b10: divider = HARD_DIVIDER;
            default: divider = EASY_DIVIDER;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            keeper_x <= CENTER;
            moving_right <= 1'b1;
            timer <= 32'd0;
        end else if (pause_movement) begin
            timer <= 32'd0;
        end else if (timer >= divider - 1) begin
            timer <= 32'd0;
            if (moving_right) begin
                if (keeper_x >= RIGHT_BOUND) begin
                    moving_right <= 1'b0;
                    keeper_x <= keeper_x - 8'd1;
                end else
                    keeper_x <= keeper_x + 8'd1;
            end else begin
                if (keeper_x <= LEFT_BOUND) begin
                    moving_right <= 1'b1;
                    keeper_x <= keeper_x + 8'd1;
                end else
                    keeper_x <= keeper_x - 8'd1;
            end
        end else begin
            timer <= timer + 32'd1;
        end
    end
endmodule
