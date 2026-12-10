
module shoot_control #(
    parameter POWER_TICK_CYCLES = 25000000
)(
    input clk,
    input rst_n,

    input allow_shooting,
    input power_button_n,

    input [1:0] direction_switches,
    input [1:0] height_switches,

    output reg [1:0] direction,
    output reg [1:0] height,
    output reg [1:0] power_level,
    output reg shoot_pulse,
    output reg charging
);

    // ========================================
    // BUTTON SYNCHRONIZATION
    // ========================================

    reg button_sync1;
    reg button_sync2;


    reg [31:0] power_timer;

    // ========================================
    // SHOOTING CONTROL
    // ========================================

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            button_sync1 <= 1'b1;
            button_sync2 <= 1'b1;

            charging <= 1'b0;
            power_timer <= 32'd0;

            direction <= 2'd1;
            height <= 2'd0;
            power_level <= 2'd0;

            shoot_pulse <= 1'b0;

        end

        else begin

            // Synchronize active-low KEY[1]
            button_sync1 <= power_button_n;
            button_sync2 <= button_sync1;

            // Shoot pulse defaults low
            shoot_pulse <= 1'b0;

            // Shooting disabled outside AIMING
            if (!allow_shooting) begin

                charging <= 1'b0;
                power_timer <= 32'd0;

            end

            // Start charging when button pressed
            else if (!button_sync2 && !charging) begin

                charging <= 1'b1;
                power_timer <= 32'd0;
                power_level <= 2'd0;

            end

            // Continue charging while held
            else if (!button_sync2 && charging) begin

                if (power_timer >= POWER_TICK_CYCLES - 1) begin

                    power_timer <= 32'd0;

                    if (power_level < 2'd3)
                        power_level <= power_level + 2'd1;

                end

                else begin

                    power_timer <= power_timer + 32'd1;

                end

            end

            // Release button to take the shot
            else if (button_sync2 && charging) begin

                charging <= 1'b0;
                power_timer <= 32'd0;

                // Capture selected aim
                direction <= direction_switches;
                height <= height_switches;

                // Launch exactly one shot
                shoot_pulse <= 1'b1;

            end

        end

    end

endmodule
