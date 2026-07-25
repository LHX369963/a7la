`timescale 1ns / 1ps

module validation_top (
    input  wire        clk_50m,
    input  wire [31:0] la_in,
    output wire [3:0]  pwm_out,
    output wire [1:0]  led
);
    reg [31:0] heartbeat = 32'd0;
    reg [5:0] pwm0_count = 6'd0;
    reg [4:0] pwm1_count = 5'd0;
    reg [3:0] pwm2_count = 4'd0;
    reg [3:0] pwm3_count = 4'd0;
    reg [31:0] la_meta = 32'd0;
    reg [31:0] la_sync = 32'd0;

    always @(posedge clk_50m) begin
        heartbeat <= heartbeat + 1'b1;
        la_meta <= la_in;
        la_sync <= la_meta;

        pwm0_count <= (pwm0_count == 6'd49) ? 6'd0 : pwm0_count + 1'b1;
        pwm1_count <= (pwm1_count == 5'd24) ? 5'd0 : pwm1_count + 1'b1;
        pwm2_count <= pwm2_count + 1'b1;
        pwm3_count <= (pwm3_count == 4'd9) ? 4'd0 : pwm3_count + 1'b1;
    end

    // Distinct waveforms make the four unknown loopback positions identifiable.
    // PWM0: 1 MHz, 50%; PWM1: 2 MHz, 32%;
    // PWM2: 3.125 MHz, 31.25%; PWM3: 5 MHz, 70%.
    assign pwm_out[0] = (pwm0_count < 6'd25);
    assign pwm_out[1] = (pwm1_count < 5'd8);
    assign pwm_out[2] = (pwm2_count < 4'd5);
    assign pwm_out[3] = (pwm3_count < 4'd7);
    assign led = heartbeat[25:24];

    ila_inputs capture_ila (
        .clk    (clk_50m),
        .probe0 (la_sync),
        .probe1 (pwm_out)
    );
endmodule
