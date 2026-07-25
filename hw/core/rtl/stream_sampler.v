`timescale 1ns/1ps
`default_nettype none

// Raw 32-channel incremental sampler with a deep asynchronous elasticity
// FIFO. The network domain can sustain the advertised 20 MS/s raw mode while
// the sample domain remains capable of the finite-capture 200 MHz rate.
module stream_sampler (
    input  wire        ctrl_clk,
    input  wire        ctrl_rst,
    input  wire        sample_clk,
    input  wire        sample_rst,
    input  wire [31:0] logic_inputs,
    input  wire [31:0] cfg_sample_rate,
    input  wire [31:0] cfg_channel_mask,
    input  wire        start_pulse,
    input  wire        stop_pulse,
    output wire [31:0] data,
    output wire        valid,
    input  wire        ready,
    output wire        overflow,
    output wire        running
);

reg start_toggle=0,stop_toggle=0;
reg [4:0] m_flush=0;
always @(posedge ctrl_clk)begin
    if(ctrl_rst)begin start_toggle<=0;stop_toggle<=0;m_flush<=0;end
    else begin
        if(start_pulse)begin start_toggle<=~start_toggle;m_flush<=16;end
        if(stop_pulse)stop_toggle<=~stop_toggle;
        if(m_flush!=0)m_flush<=m_flush-1'b1;
    end
end

(* ASYNC_REG = "TRUE" *) reg [2:0] start_sync=0,stop_sync=0;
reg [4:0] s_flush=0;
reg [5:0] start_delay=0;
reg active=0;
wire start_event=start_sync[2]^start_sync[1];
wire stop_event=stop_sync[2]^stop_sync[1];
always @(posedge sample_clk)begin
    if(sample_rst)begin
        start_sync<=0;stop_sync<=0;s_flush<=0;start_delay<=0;active<=0;
    end else begin
        start_sync<={start_sync[1:0],start_toggle};
        stop_sync<={stop_sync[1:0],stop_toggle};
        if(s_flush!=0)s_flush<=s_flush-1'b1;
        if(start_delay!=0)begin
            start_delay<=start_delay-1'b1;
            if(start_delay==1)active<=1;
        end
        if(start_event)begin s_flush<=16;start_delay<=32;active<=0;end
        if(stop_event)active<=0;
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
      32'd200000000:sample_divider=1;default:sample_divider=200;
    endcase end
endfunction
wire tick;
wire [7:0] active_divider;
sample_tick tickgen(
    .clk(sample_clk),.rst(sample_rst),.cfg_strobe(start_event),
    .cfg_divider(sample_divider(cfg_sample_rate)),.tick(tick),
    .active_divider(active_divider));

wire fifo_ready;
reg overflow_toggle=0;
always @(posedge sample_clk)begin
    if(sample_rst||start_event)overflow_toggle<=0;
    else if(active&&tick&&!fifo_ready)overflow_toggle<=~overflow_toggle;
end
(* ASYNC_REG = "TRUE" *) reg [1:0] overflow_sync=0;
reg overflow_sticky=0;
(* ASYNC_REG = "TRUE" *) reg [1:0] running_sync=0;
always @(posedge ctrl_clk)begin
    if(ctrl_rst||start_pulse)begin
        overflow_sync<=0;overflow_sticky<=0;
        running_sync<=0;
    end
    else begin
        overflow_sync<={overflow_sync[0],overflow_toggle};
        running_sync<={running_sync[0],active};
        if(overflow_sync[1]^overflow_sync[0])overflow_sticky<=1;
    end
end
assign overflow=overflow_sticky;
assign running=running_sync[1];

axis_async_fifo #(
    .DEPTH(4096),.DATA_WIDTH(32),.KEEP_ENABLE(0),.KEEP_WIDTH(1),
    .LAST_ENABLE(0),.ID_ENABLE(0),.DEST_ENABLE(0),.USER_ENABLE(0),
    .RAM_PIPELINE(1),.OUTPUT_FIFO_ENABLE(1),.FRAME_FIFO(0)
) stream_fifo(
    .s_clk(sample_clk),.s_rst(sample_rst||s_flush!=0),
    .s_axis_tdata(logic_inputs&cfg_channel_mask),.s_axis_tkeep(1'b1),
    .s_axis_tvalid(active&&tick),.s_axis_tready(fifo_ready),
    .s_axis_tlast(1'b0),.s_axis_tid(8'd0),.s_axis_tdest(8'd0),
    .s_axis_tuser(1'b0),
    .m_clk(ctrl_clk),.m_rst(ctrl_rst||m_flush!=0),
    .m_axis_tdata(data),.m_axis_tkeep(),.m_axis_tvalid(valid),
    .m_axis_tready(ready),.m_axis_tlast(),.m_axis_tid(),.m_axis_tdest(),
    .m_axis_tuser(),.s_pause_req(1'b0),.s_pause_ack(),
    .m_pause_req(1'b0),.m_pause_ack(),.s_status_depth(),
    .s_status_depth_commit(),.s_status_overflow(),.s_status_bad_frame(),
    .s_status_good_frame(),.m_status_depth(),.m_status_depth_commit(),
    .m_status_overflow(),.m_status_bad_frame(),.m_status_good_frame());

endmodule
`default_nettype wire
