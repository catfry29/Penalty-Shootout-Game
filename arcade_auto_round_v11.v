// Hold the result for 1.5 seconds, then prepare the next shot automatically.
// The round counter advances independently on shot_done; do not count twice.
module arcade_auto_round_v11 #(
    parameter integer RESULT_HOLD_TICKS = 75000000
)(
    input wire clk, rst_n, shot_done, game_over,
    output reg hold_result,
    output reg restart
);
    reg [26:0] timer;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hold_result <= 1'b0;
            restart <= 1'b0;
            timer <= 27'd0;
        end else begin
            restart <= 1'b0;
            if (shot_done) begin
                hold_result <= 1'b1;
                timer <= 27'd0;
            end else if (hold_result && !game_over) begin
                if (timer >= RESULT_HOLD_TICKS-1) begin
                    hold_result <= 1'b0;
                    restart <= 1'b1;
                    timer <= 27'd0;
                end else timer <= timer + 27'd1;
            end
        end
    end
endmodule
