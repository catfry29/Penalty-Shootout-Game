
module Game_fsm #(
    parameter RESULT_DELAY = 10000000
)(
    input clk,
    input rst_n,

    input start_button,
    input shoot_pulse,
    input goal_pulse,
    input save_pulse,
    input miss_pulse,

    input [3:0] shots_taken,

    output reg [2:0] game_state,
    output reg [2:0] round_number,
    output reg [1:0] difficulty,

    output reg allow_shooting,
    output reg game_over
);

    // ========================================
    // GAME STATES
    // ========================================

    localparam READY      = 3'd0;
    localparam AIMING     = 3'd1;
    localparam SHOOTING   = 3'd2;
    localparam RESULT     = 3'd3;
    localparam NEXT_ROUND = 3'd4;
    localparam GAME_OVER  = 3'd5;

    reg [2:0] next_state;
    reg [31:0] result_timer;

    // Any completed shot generates a result.
    wire result_received;

    assign result_received =
        goal_pulse || save_pulse || miss_pulse;

    // ========================================
    // NEXT STATE LOGIC
    // ========================================

    always @(*) begin

        next_state = game_state;

        case (game_state)

            // Wait for player to start the game.
            READY: begin
                if (start_button)
                    next_state = AIMING;
            end

            // Wait for an actual shot.
            AIMING: begin
                if (shoot_pulse)
                    next_state = SHOOTING;
            end

            // Wait until collision detection
            // reports GOAL, SAVE, or MISS.
            SHOOTING: begin
                if (result_received)
                    next_state = RESULT;
            end

            // Display the shot result briefly.
            RESULT: begin
                if (result_timer >= RESULT_DELAY - 1)
                    next_state = NEXT_ROUND;
            end

            // Start next shot automatically,
            // or finish after ten penalties.
            NEXT_ROUND: begin
                if (shots_taken >= 4'd10)
                    next_state = GAME_OVER;
                else
                    next_state = AIMING;
            end

            // Stay finished until reset.
            GAME_OVER: begin
                next_state = GAME_OVER;
            end

            default: begin
                next_state = READY;
            end

        endcase

    end

    // ========================================
    // STATE REGISTER AND RESULT TIMER
    // ========================================

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            game_state   <= READY;
            result_timer <= 32'd0;
        end

        else begin

            game_state <= next_state;

            if (game_state == RESULT) begin

                if (result_timer >= RESULT_DELAY - 1)
                    result_timer <= 32'd0;

                else
                    result_timer <= result_timer + 1'b1;

            end

            else begin
                result_timer <= 32'd0;
            end

        end

    end

    // ========================================
    // OUTPUT CONTROL
    // ========================================

    always @(*) begin

        // Defaults
        allow_shooting = 1'b0;
        game_over      = 1'b0;

        // Round number derived from the
        // number of completed shots.
        if (shots_taken >= 4'd10)
            round_number = 3'd5;
        else
            round_number = shots_taken[3:1] + 3'd1;

        // Increase difficulty as game progresses.
        if (shots_taken < 4'd4)
            difficulty = 2'd0;

        else if (shots_taken < 4'd8)
            difficulty = 2'd1;

        else
            difficulty = 2'd2;

        case (game_state)

            AIMING: begin
                allow_shooting = 1'b1;
            end

            GAME_OVER: begin
                game_over = 1'b1;
            end

            default: begin
                allow_shooting = 1'b0;
            end

        endcase

    end

endmodule
