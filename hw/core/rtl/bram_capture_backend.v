`timescale 1ns/1ps
`default_nettype none

// Clock-domain bridge and 4096-sample backend used by the small, DDR-free
// image.  All configuration originates in ctrl_clk and remains stable from
// arm until completion.  Toggle handshakes carry arm, stop and random reads
// without relying on coincident clock edges.
module bram_capture_backend (
    input  wire        ctrl_clk,
    input  wire        ctrl_rst,
    input  wire        sample_clk,
    input  wire        sample_rst,
    input  wire [31:0] logic_inputs,

    input  wire [31:0] cfg_sample_rate,
    input  wire [31:0] cfg_depth,
    input  wire [31:0] cfg_channel_mask,
    input  wire [31:0] cfg_trigger_value,
    input  wire [31:0] cfg_trigger_mask,
    input  wire [2:0]  cfg_trigger_mode,
    input  wire [7:0]  cfg_pretrigger_percent,
    input  wire        arm_pulse,
    input  wire        stop_pulse,

    input  wire        read_req,
    input  wire [31:0] read_index,
    output reg  [31:0] read_data,
    output reg         read_valid,
    output wire        armed,
    output wire        triggered,
    output wire        done,
    output wire [31:0] sample_count
);

reg arm_toggle=0, stop_toggle=0, read_toggle=0;
always @(posedge ctrl_clk) begin
    if (ctrl_rst) begin
        arm_toggle<=0; stop_toggle<=0; read_toggle<=0;
    end else begin
        if (arm_pulse) arm_toggle<=~arm_toggle;
        if (stop_pulse) stop_toggle<=~stop_toggle;
        if (read_req) read_toggle<=~read_toggle;
    end
end

(* ASYNC_REG = "TRUE" *) reg [2:0] arm_sync=0,stop_sync=0,read_req_sync=0;
wire sample_arm=arm_sync[2]^arm_sync[1];
wire sample_stop=stop_sync[2]^stop_sync[1];

reg [18:0] pre_dividend=0;
reg [12:0] calculated_pre_samples=0;
reg [11:0] sample_pre_count=0;
reg [7:0] pre_add_remaining=0;
reg [1:0] pre_state=0;
reg capture_arm_internal=0;
reg [12:0] sample_depth=13'd4096;
reg [31:0] sample_channel_mask=32'hffffffff;
reg [31:0] sample_trigger_value=0,sample_trigger_mask=0;
reg [2:0] sample_trigger_mode=0;
reg [31:0] sample_rate=32'd100000000;
reg [11:0] bram_read_index=0;
reg [1:0] read_delay=0;
reg read_ack_toggle=0;

always @(posedge sample_clk) begin
    if(sample_rst)begin
        arm_sync<=0;stop_sync<=0;read_req_sync<=0;
        pre_dividend<=0;calculated_pre_samples<=0;sample_pre_count<=0;
        pre_add_remaining<=0;pre_state<=0;capture_arm_internal<=0;
        sample_depth<=13'd4096;sample_channel_mask<=32'hffffffff;
        sample_trigger_value<=0;sample_trigger_mask<=0;sample_trigger_mode<=0;
        sample_rate<=32'd100000000;bram_read_index<=0;
        read_delay<=0;read_ack_toggle<=0;
    end else begin
        arm_sync<={arm_sync[1:0],arm_toggle};
        stop_sync<={stop_sync[1:0],stop_toggle};
        read_req_sync<={read_req_sync[1:0],read_toggle};
        capture_arm_internal<=0;

        if(read_req_sync[2]^read_req_sync[1])begin
            bram_read_index<=read_index[11:0];
            read_delay<=2;
        end else if(read_delay!=0)begin
            read_delay<=read_delay-1'b1;
            if(read_delay==1)read_ack_toggle<=~read_ack_toggle;
        end

        if(sample_arm)begin
            sample_depth<=cfg_depth[12:0];
            sample_channel_mask<=cfg_channel_mask;
            sample_trigger_value<=cfg_trigger_value;
            sample_trigger_mask<=cfg_trigger_mask;
            sample_trigger_mode<=cfg_trigger_mode;
            sample_rate<=cfg_sample_rate;
            pre_dividend<=0;
            pre_add_remaining<=cfg_pretrigger_percent;
            calculated_pre_samples<=0;
            pre_state<=1;
        end else if(pre_state==1)begin
            if(pre_add_remaining!=0)begin
                pre_dividend<=pre_dividend+sample_depth;
                pre_add_remaining<=pre_add_remaining-1'b1;
            end else pre_state<=2;
        end else if(pre_state==2)begin
            if(pre_dividend>=100)begin
                pre_dividend<=pre_dividend-100;
                calculated_pre_samples<=calculated_pre_samples+1'b1;
            end else begin
                sample_pre_count<=calculated_pre_samples>=sample_depth ?
                    sample_depth[11:0]-1'b1 : calculated_pre_samples[11:0];
                pre_state<=3;
            end
        end else if(pre_state==3)begin
            pre_state<=0;
            capture_arm_internal<=1;
        end
    end
end

function [7:0] sample_divider;
    input [31:0] rate;
    begin case(rate)
      32'd1000000:sample_divider=200;32'd2000000:sample_divider=100;
      32'd4000000:sample_divider=50;32'd5000000:sample_divider=40;
      32'd10000000:sample_divider=20;32'd20000000:sample_divider=10;
      32'd25000000:sample_divider=8;32'd40000000:sample_divider=5;
      32'd50000000:sample_divider=4;32'd100000000:sample_divider=2;
      32'd200000000:sample_divider=1;default:sample_divider=2;
    endcase end
endfunction

wire sample_tick_enable;
wire [7:0] active_sample_divider;
sample_tick tickgen(
    .clk(sample_clk),.rst(sample_rst),.cfg_strobe(capture_arm_internal),
    .cfg_divider(sample_divider(sample_rate)),.tick(sample_tick_enable),
    .active_divider(active_sample_divider));

(* IOB = "TRUE" *) reg [31:0] sampled_inputs=0;
always @(posedge sample_clk) begin
    if(sample_rst)sampled_inputs<=0;
    else if(sample_tick_enable)sampled_inputs<=logic_inputs;
end

wire cap_armed_sample,cap_triggered_sample,cap_done_sample;
wire [12:0] bram_count;
wire [31:0] cap_read_data_sample;
bram_capture #(.ADDR_WIDTH(12)) capture (
    .clk(sample_clk),.rst(sample_rst),.arm(capture_arm_internal),
    .stop(sample_stop),.sample_in(sampled_inputs&sample_channel_mask),
    .sample_valid(sample_tick_enable),.trigger_mask(sample_trigger_mask),
    .trigger_value(sample_trigger_value),.trigger_mode(sample_trigger_mode),
    .capture_depth(sample_depth),.pretrigger_count(sample_pre_count),
    .armed(cap_armed_sample),.triggered(cap_triggered_sample),
    .done(cap_done_sample),.sample_count(bram_count),
    .rd_index(bram_read_index),.rd_data(cap_read_data_sample));

(* ASYNC_REG = "TRUE" *) reg [1:0] armed_sync=0,triggered_sync=0,done_sync=0;
(* ASYNC_REG = "TRUE" *) reg [2:0] read_ack_sync=0;
reg [31:0] count_meta=0, count_sync=0;
reg [31:0] read_meta=0;
always @(posedge ctrl_clk) begin
    if(ctrl_rst)begin
        armed_sync<=0;triggered_sync<=0;done_sync<=0;
        read_ack_sync<=0;count_meta<=0;count_sync<=0;
        read_meta<=0;read_data<=0;read_valid<=0;
    end else begin
        armed_sync<={armed_sync[0],cap_armed_sample};
        triggered_sync<={triggered_sync[0],cap_triggered_sample};
        done_sync<={done_sync[0],cap_done_sample};
        count_meta<={19'd0,bram_count};
        count_sync<=count_meta;
        read_meta<=cap_read_data_sample;
        read_ack_sync<={read_ack_sync[1:0],read_ack_toggle};
        read_valid<=0;
        if(read_ack_sync[2]^read_ack_sync[1])begin
            read_data<=read_meta;
            read_valid<=1;
        end
    end
end

assign armed=armed_sync[1];
assign triggered=triggered_sync[1];
assign done=done_sync[1];
assign sample_count=count_sync;

endmodule
`default_nettype wire
