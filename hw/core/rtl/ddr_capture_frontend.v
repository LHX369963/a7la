`timescale 1ns/1ps
`default_nettype none

// Trigger and pack the 32-bit acquisition stream in the 200 MHz sample domain.
//
// Every output beat contains one to four consecutive samples.  The fixed
// layout lets an asynchronous FIFO move complete 128-bit DDR beats into the
// 100 MHz LiteDRAM user domain:
//   {last, sample_count[2:0], sample3, sample2, sample1, sample0}
//
// Samples are emitted before the trigger as well as after it.  The DDR writer
// treats its storage as a ring, so once the final beat is committed the next
// physical write address is the logical beginning of a full capture.
module ddr_capture_frontend (
    input  wire         clk,
    input  wire         rst,
    input  wire         arm,
    input  wire         stop,
    input  wire [31:0]  sample_in,
    input  wire         sample_valid,
    input  wire [31:0]  trigger_mask,
    input  wire [31:0]  trigger_value,
    input  wire [2:0]   trigger_mode,
    input  wire [31:0]  capture_depth,
    input  wire [31:0]  pretrigger_count,

    output reg          armed,
    output reg          triggered,
    output reg          done,
    output reg          overflow,
    output reg  [31:0]  retained_samples,

    output wire [131:0] packed_data,
    output wire         packed_valid,
    input  wire         packed_ready
);

reg [127:0] pack_data=0;
reg [2:0] pack_count=0;
reg [131:0] pending_data=0;
reg pending_valid=0;
reg [31:0] previous=0;
reg [31:0] sample_pipe=0;
reg sample_pipe_valid=0;
reg trigger_pipe=0;
reg [31:0] pre_available=0;
reg [31:0] pre_post_remaining=0;
reg [31:0] post_remaining=0;
reg abort_pending=0;

wire any_rise = |((~previous & sample_in) & trigger_mask);
wire any_fall = |(( previous & ~sample_in) & trigger_mask);
wire trigger_now =
    trigger_mode==0 ? 1'b1 :
    trigger_mode==1 ? any_rise :
    trigger_mode==2 ? any_fall :
    trigger_mode==3 ? (any_rise|any_fall) :
    trigger_mode==4 ? |(sample_in & trigger_mask) :
    trigger_mode==5 ? |(~sample_in & trigger_mask) :
    trigger_mode==6 ? ((sample_in & trigger_mask)==
                       (trigger_value & trigger_mask)) : 1'b0;

wire output_slot = !pending_valid || packed_ready;
wire [127:0] sample_insert =
    pack_data | ({96'd0,sample_pipe} << (pack_count*32));

assign packed_data = pending_data;
assign packed_valid = pending_valid;

task emit_word;
    input [127:0] value;
    input [2:0] count;
    input is_last;
    begin
        pending_data <= {is_last,count,value};
        pending_valid <= 1'b1;
        pack_data <= 0;
        pack_count <= 0;
    end
endtask

always @(posedge clk) begin
    if (pending_valid && packed_ready)
        pending_valid <= 1'b0;

    if (rst) begin
        armed<=0;triggered<=0;done<=0;overflow<=0;
        retained_samples<=0;pack_data<=0;pack_count<=0;
        pending_data<=0;pending_valid<=0;previous<=0;
        sample_pipe<=0;sample_pipe_valid<=0;trigger_pipe<=0;
        pre_available<=0;pre_post_remaining<=0;
        post_remaining<=0;abort_pending<=0;
    end else if (arm) begin
        armed<=1;triggered<=0;done<=0;overflow<=0;
        retained_samples<=0;pack_data<=0;pack_count<=0;
        pending_valid<=0;previous<=0;sample_pipe_valid<=0;
        trigger_pipe<=0;pre_available<=0;
        pre_post_remaining<=capture_depth-1'b1;
        post_remaining<=0;abort_pending<=0;
    end else begin
        if(sample_pipe_valid)
            sample_pipe_valid<=0;
        if(armed && sample_valid)begin
            sample_pipe<=sample_in;
            trigger_pipe<=trigger_now;
            previous<=sample_in;
            sample_pipe_valid<=1;
        end
        // A stop is represented by a final (possibly empty) beat so the DDR
        // domain can drain the FIFO and acknowledge a precise boundary.
        if (stop && armed) begin
            armed<=0;done<=1;
            if (output_slot)
                emit_word(pack_data,pack_count,1'b1);
            else
                abort_pending<=1'b1;
        end else if (abort_pending && output_slot) begin
            emit_word(pack_data,pack_count,1'b1);
            abort_pending<=1'b0;
        end

        if (armed && sample_pipe_valid && !(stop && armed)) begin
            if (retained_samples < capture_depth)
                retained_samples <= retained_samples+1'b1;

            if (!output_slot) begin
                // Never silently lose alignment.  Terminate with an explicit
                // error marker once the outstanding beat is accepted.
                overflow<=1;armed<=0;done<=1;abort_pending<=1;
            end else if (!triggered && trigger_pipe) begin
                triggered<=1;
                if (pre_post_remaining==0) begin
                    armed<=0;done<=1;retained_samples<=capture_depth;
                    emit_word(sample_insert,pack_count+1'b1,1'b1);
                end else begin
                    post_remaining<=pre_post_remaining;
                    if (pack_count==3)
                        emit_word(sample_insert,3'd4,1'b0);
                    else begin
                        pack_data<=sample_insert;
                        pack_count<=pack_count+1'b1;
                    end
                end
            end else if (triggered) begin
                if (post_remaining<=1) begin
                    armed<=0;done<=1;post_remaining<=0;
                    retained_samples<=capture_depth;
                    emit_word(sample_insert,pack_count+1'b1,1'b1);
                end else begin
                    post_remaining<=post_remaining-1'b1;
                    if (pack_count==3)
                        emit_word(sample_insert,3'd4,1'b0);
                    else begin
                        pack_data<=sample_insert;
                        pack_count<=pack_count+1'b1;
                    end
                end
            end else begin
                if (pre_available < pretrigger_count)begin
                    pre_available<=pre_available+1'b1;
                    if(pre_post_remaining!=0)
                        pre_post_remaining<=pre_post_remaining-1'b1;
                end
                if (pack_count==3)
                    emit_word(sample_insert,3'd4,1'b0);
                else begin
                    pack_data<=sample_insert;
                    pack_count<=pack_count+1'b1;
                end
            end
        end
    end
end
endmodule
`default_nettype wire
