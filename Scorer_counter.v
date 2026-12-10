
module Scorer_counter (
    input clk,
    input rst_n,

    input goal_pulse,
    input save_pulse,
    input miss_pulse,

    output reg [2:0] blue_goals,
    output reg [2:0] red_goals,

    output reg [2:0] blue_shots,
    output reg [2:0] red_shots,

    output reg [4:0] blue_hit,
    output reg [4:0] blue_fail,
    output reg [4:0] red_hit,
    output reg [4:0] red_fail,

    output reg [3:0] total_shots,

    output current_team,
    output game_finished
);

    wire any_result =
        goal_pulse | save_pulse | miss_pulse;

    // 0 = Blue Team
    // 1 = Red Team
    assign current_team = total_shots[0];

    // Five shots for each team
    assign game_finished = (total_shots >= 4'd10);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin

            blue_goals <= 3'd0;
            red_goals  <= 3'd0;

            blue_shots <= 3'd0;
            red_shots  <= 3'd0;

            blue_hit  <= 5'b00000;
            blue_fail <= 5'b00000;

            red_hit   <= 5'b00000;
            red_fail  <= 5'b00000;

            total_shots <= 4'd0;

        end
        else if (any_result && !game_finished) begin

            total_shots <= total_shots + 4'd1;

            if (!current_team) begin

                blue_shots <= blue_shots + 3'd1;

                if (goal_pulse) begin
                    blue_goals <= blue_goals + 3'd1;
                    blue_hit[blue_shots] <= 1'b1;
                end
                else begin
                    blue_fail[blue_shots] <= 1'b1;
                end

            end
            else begin

                red_shots <= red_shots + 3'd1;

                if (goal_pulse) begin
                    red_goals <= red_goals + 3'd1;
                    red_hit[red_shots] <= 1'b1;
                end
                else begin
                    red_fail[red_shots] <= 1'b1;
                end

            end
        end
    end

endmodule
