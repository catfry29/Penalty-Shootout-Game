// Five-shot arcade game: shot_done is a one-clock pulse.
module arcade_rounds_v7 (
 input wire clk, rst_n, shot_done,
 input wire [1:0] shot_result,
 output reg [2:0] shots_taken,
 output reg [2:0] goals,
 output wire [2:0] current_round,
 output wire [1:0] difficulty,
 output wire game_over
);
 assign game_over = (shots_taken == 3'd5);
 assign current_round = game_over ? 3'd5 : shots_taken + 3'd1;
 assign difficulty = (current_round <= 3'd2) ? 2'b00 :
                     (current_round <= 3'd4) ? 2'b01 : 2'b10;
 always @(posedge clk or negedge rst_n) begin
   if (!rst_n) begin shots_taken<=0; goals<=0; end
   else if (shot_done && !game_over) begin
     shots_taken <= shots_taken + 3'd1;
     if (shot_result == 2'b01) goals <= goals + 3'd1;
   end
 end
endmodule
