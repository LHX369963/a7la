`timescale 1ns/1ps
`default_nettype none

// Complete three-clock-domain DDR capture backend.
//
// ctrl_clk owns the UDP-visible configuration and random-read handshake,
// sample_clk owns the 32/64-channel sampler/trigger/packer, and mem_clk owns the
// LiteDRAM AXI port.  Configuration buses are held stable by the control
// endpoint while toggle synchronizers carry the three commands.
module ddr_capture_engine #(
    parameter integer SAMPLE_WIDTH = 32
) (
    input  wire         ctrl_clk,
    input  wire         ctrl_rst,
    input  wire         sample_clk,
    input  wire         sample_rst,
    input  wire         mem_clk,
    input  wire         mem_rst,
    input  wire         mem_init_done,
    input  wire [SAMPLE_WIDTH-1:0] logic_inputs,

    input  wire [31:0]  cfg_sample_rate,
    input  wire [31:0]  cfg_depth,
    input  wire [SAMPLE_WIDTH-1:0] cfg_channel_mask,
    input  wire [SAMPLE_WIDTH-1:0] cfg_trigger_value,
    input  wire [SAMPLE_WIDTH-1:0] cfg_trigger_mask,
    input  wire [2:0]   cfg_trigger_mode,
    input  wire [7:0]   cfg_pretrigger_percent,
    input  wire         arm_pulse,
    input  wire         stop_pulse,
    input  wire         read_req,
    input  wire [31:0]  read_index,

    output wire         armed,
    output wire         triggered,
    output wire         done,
    output wire         error,
    output wire [31:0]  sample_count,
    output reg  [SAMPLE_WIDTH-1:0] read_data,
    output reg          read_valid,

    output wire [28:0]  m_axi_awaddr,
    output wire [1:0]   m_axi_awburst,
    output wire [2:0]   m_axi_awid,
    output wire [7:0]   m_axi_awlen,
    input  wire         m_axi_awready,
    output wire [2:0]   m_axi_awsize,
    output wire         m_axi_awvalid,
    input  wire [2:0]   m_axi_bid,
    output wire         m_axi_bready,
    input  wire [1:0]   m_axi_bresp,
    input  wire         m_axi_bvalid,
    output wire [127:0] m_axi_wdata,
    output wire         m_axi_wlast,
    input  wire         m_axi_wready,
    output wire [15:0]  m_axi_wstrb,
    output wire         m_axi_wvalid,
    output wire [28:0]  m_axi_araddr,
    output wire [1:0]   m_axi_arburst,
    output wire [2:0]   m_axi_arid,
    output wire [7:0]   m_axi_arlen,
    input  wire         m_axi_arready,
    output wire [2:0]   m_axi_arsize,
    output wire         m_axi_arvalid,
    input  wire [127:0] m_axi_rdata,
    input  wire [2:0]   m_axi_rid,
    input  wire         m_axi_rlast,
    output wire         m_axi_rready,
    input  wire [1:0]   m_axi_rresp,
    input  wire         m_axi_rvalid
);

reg arm_toggle=0, stop_toggle=0, read_toggle=0;
always @(posedge ctrl_clk) begin
    if(ctrl_rst)begin
        arm_toggle<=0;stop_toggle<=0;read_toggle<=0;
    end else begin
        if(arm_pulse)arm_toggle<=~arm_toggle;
        if(stop_pulse)stop_toggle<=~stop_toggle;
        if(read_req)read_toggle<=~read_toggle;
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

// Sample-domain command/configuration pipeline.
(* ASYNC_REG = "TRUE" *) reg [2:0] sample_arm_sync=0,sample_stop_sync=0;
reg [31:0] sample_depth=4;
reg [SAMPLE_WIDTH-1:0] sample_mask={SAMPLE_WIDTH{1'b1}};
reg [SAMPLE_WIDTH-1:0] sample_trigger_value=0,sample_trigger_mask=0;
reg [2:0] sample_trigger_mode=0;
reg [39:0] pre_product=0;
reg [39:0] pre_quotient=0;
reg [6:0] pre_remainder=0;
reg [5:0] pre_div_bit=0;
reg pre_div_active=0;
reg [31:0] sample_pre_count=0;
reg [6:0] sample_start_delay=0;
reg [4:0] sample_flush=0;
reg frontend_arm=0;
wire frontend_stop=sample_stop_sync[2]^sample_stop_sync[1];
wire fifo_s_rst=sample_rst || sample_flush!=0;

wire sample_arm_event=sample_arm_sync[2]^sample_arm_sync[1];
always @(posedge sample_clk) begin
    frontend_arm<=0;
    if(sample_rst)begin
        sample_arm_sync<=0;sample_stop_sync<=0;sample_depth<=4;
        sample_mask<={SAMPLE_WIDTH{1'b1}};sample_trigger_value<=0;
        sample_trigger_mask<=0;sample_trigger_mode<=0;pre_product<=0;
        pre_quotient<=0;pre_remainder<=0;pre_div_bit<=0;
        pre_div_active<=0;sample_pre_count<=0;
        sample_start_delay<=0;sample_flush<=0;
    end else begin
        sample_arm_sync<={sample_arm_sync[1:0],arm_toggle};
        sample_stop_sync<={sample_stop_sync[1:0],stop_toggle};
        if(sample_flush!=0)sample_flush<=sample_flush-1'b1;
        if(sample_start_delay!=0)begin
            sample_start_delay<=sample_start_delay-1'b1;
            if(sample_start_delay==1)
                frontend_arm<=1;
        end
        // Exact restoring divide by 100, one bit per sample clock.  This
        // avoids the large combinational divider that a Verilog "/" creates
        // while fitting comfortably in the 64-cycle arm pipeline.
        if(sample_start_delay==7'd63)begin
            pre_quotient<=0;
            pre_remainder<=0;
            pre_div_bit<=6'd39;
            pre_div_active<=1;
        end else if(pre_div_active)begin
            if({pre_remainder,pre_product[pre_div_bit]}>=8'd100)begin
                pre_remainder<={pre_remainder,
                               pre_product[pre_div_bit]}-8'd100;
                pre_quotient[pre_div_bit]<=1;
            end else begin
                pre_remainder<={pre_remainder,
                               pre_product[pre_div_bit]};
                pre_quotient[pre_div_bit]<=0;
            end
            if(pre_div_bit==0)begin
                pre_div_active<=0;
                sample_pre_count<=
                    {pre_remainder,pre_product[0]}>=8'd100 ?
                    (pre_quotient[31:0]|32'd1) : pre_quotient[31:0];
            end else pre_div_bit<=pre_div_bit-1'b1;
        end
        if(sample_arm_event)begin
            sample_depth<=cfg_depth;
            sample_mask<=cfg_channel_mask;
            sample_trigger_value<=cfg_trigger_value;
            sample_trigger_mask<=cfg_trigger_mask;
            sample_trigger_mode<=cfg_trigger_mode;
            pre_product<={8'd0,cfg_depth}*cfg_pretrigger_percent;
            sample_flush<=16;
            // Delay the producer until both sides of the asynchronous FIFO
            // and the AXI writer have completed their arm reset.
            sample_start_delay<=64;
        end
    end
end

wire sample_tick_enable;
wire [7:0] active_sample_divider;
sample_tick tickgen(
    .clk(sample_clk),.rst(sample_rst),.cfg_strobe(sample_arm_event),
    .cfg_divider(sample_divider(cfg_sample_rate)),.tick(sample_tick_enable),
    .active_divider(active_sample_divider));
(* IOB = "TRUE" *) reg [SAMPLE_WIDTH-1:0] sampled_inputs=0;
always @(posedge sample_clk) begin
    if(sample_rst)sampled_inputs<=0;
    else if(sample_tick_enable)sampled_inputs<=logic_inputs;
end

wire frontend_armed,frontend_triggered,frontend_done,frontend_overflow;
wire [31:0] frontend_retained;
wire [131:0] packed_data;
wire packed_valid,packed_ready;
ddr_capture_frontend #(.SAMPLE_WIDTH(SAMPLE_WIDTH)) frontend(
    .clk(sample_clk),.rst(sample_rst),.arm(frontend_arm),
    .stop(frontend_stop),.sample_in(sampled_inputs&sample_mask),
    .sample_valid(sample_tick_enable),.trigger_mask(sample_trigger_mask),
    .trigger_value(sample_trigger_value),.trigger_mode(sample_trigger_mode),
    .capture_depth(sample_depth),.pretrigger_count(sample_pre_count),
    .armed(frontend_armed),.triggered(frontend_triggered),
    .done(frontend_done),.overflow(frontend_overflow),
    .retained_samples(frontend_retained),.packed_data(packed_data),
    .packed_valid(packed_valid),.packed_ready(packed_ready));

// Memory-domain arm and random-read event synchronization.
(* ASYNC_REG = "TRUE" *) reg [2:0] mem_arm_sync=0,mem_read_sync=0;
reg [4:0] mem_flush=0;
reg dma_arm=0,dma_read_req=0;
reg [31:0] mem_depth=4,mem_read_index=0;
wire mem_arm_event=mem_arm_sync[2]^mem_arm_sync[1];
wire mem_read_event=mem_read_sync[2]^mem_read_sync[1];
wire fifo_m_rst=mem_rst || mem_flush!=0;
always @(posedge mem_clk) begin
    dma_arm<=0;
    dma_read_req<=0;
    if(mem_rst)begin
        mem_arm_sync<=0;mem_read_sync<=0;mem_flush<=0;
        mem_depth<=4;mem_read_index<=0;
    end else begin
        mem_arm_sync<={mem_arm_sync[1:0],arm_toggle};
        mem_read_sync<={mem_read_sync[1:0],read_toggle};
        if(mem_flush!=0)begin
            mem_flush<=mem_flush-1'b1;
            if(mem_flush==1)dma_arm<=1;
        end
        if(mem_arm_event)begin
            mem_depth<=cfg_depth;
            mem_flush<=16;
        end
        if(mem_read_event)begin
            mem_read_index<=read_index;
            dma_read_req<=1;
        end
    end
end

wire [131:0] fifo_data;
wire fifo_valid,fifo_ready;
axis_async_fifo #(
    .DEPTH(512),.DATA_WIDTH(132),.KEEP_ENABLE(0),.KEEP_WIDTH(1),
    .LAST_ENABLE(0),.ID_ENABLE(0),.DEST_ENABLE(0),.USER_ENABLE(0),
    .RAM_PIPELINE(1),.OUTPUT_FIFO_ENABLE(1),.FRAME_FIFO(0)
) capture_cdc_fifo (
    .s_clk(sample_clk),.s_rst(fifo_s_rst),.s_axis_tdata(packed_data),
    .s_axis_tkeep(1'b1),.s_axis_tvalid(packed_valid),
    .s_axis_tready(packed_ready),.s_axis_tlast(1'b0),.s_axis_tid(8'd0),
    .s_axis_tdest(8'd0),.s_axis_tuser(1'b0),
    .m_clk(mem_clk),.m_rst(fifo_m_rst),.m_axis_tdata(fifo_data),
    .m_axis_tkeep(),.m_axis_tvalid(fifo_valid),.m_axis_tready(fifo_ready),
    .m_axis_tlast(),.m_axis_tid(),.m_axis_tdest(),.m_axis_tuser(),
    .s_pause_req(1'b0),.s_pause_ack(),.m_pause_req(1'b0),.m_pause_ack(),
    .s_status_depth(),.s_status_depth_commit(),.s_status_overflow(),
    .s_status_bad_frame(),.s_status_good_frame(),.m_status_depth(),
    .m_status_depth_commit(),.m_status_overflow(),.m_status_bad_frame(),
    .m_status_good_frame());

wire dma_active,dma_done,dma_error,dma_read_valid;
wire [31:0] dma_captured;
wire [SAMPLE_WIDTH-1:0] dma_read_data;
wire [24:0] logical_start_word;
ddr_capture_dma #(.SAMPLE_WIDTH(SAMPLE_WIDTH)) dma(
    .clk(mem_clk),.rst(mem_rst),.init_done(mem_init_done),.arm(dma_arm),
    .capture_depth(mem_depth),.stream_data(fifo_data),
    .stream_valid(fifo_valid),.stream_ready(fifo_ready),
    .active(dma_active),.done(dma_done),.error(dma_error),
    .captured_samples(dma_captured),.logical_start_word(logical_start_word),
    .read_req(dma_read_req),.read_index(mem_read_index),
    .read_data(dma_read_data),.read_valid(dma_read_valid),
    .m_axi_awaddr(m_axi_awaddr),.m_axi_awburst(m_axi_awburst),
    .m_axi_awid(m_axi_awid),.m_axi_awlen(m_axi_awlen),
    .m_axi_awready(m_axi_awready),.m_axi_awsize(m_axi_awsize),
    .m_axi_awvalid(m_axi_awvalid),.m_axi_bid(m_axi_bid),
    .m_axi_bready(m_axi_bready),.m_axi_bresp(m_axi_bresp),
    .m_axi_bvalid(m_axi_bvalid),.m_axi_wdata(m_axi_wdata),
    .m_axi_wlast(m_axi_wlast),.m_axi_wready(m_axi_wready),
    .m_axi_wstrb(m_axi_wstrb),.m_axi_wvalid(m_axi_wvalid),
    .m_axi_araddr(m_axi_araddr),.m_axi_arburst(m_axi_arburst),
    .m_axi_arid(m_axi_arid),.m_axi_arlen(m_axi_arlen),
    .m_axi_arready(m_axi_arready),.m_axi_arsize(m_axi_arsize),
    .m_axi_arvalid(m_axi_arvalid),.m_axi_rdata(m_axi_rdata),
    .m_axi_rid(m_axi_rid),.m_axi_rlast(m_axi_rlast),
    .m_axi_rready(m_axi_rready),.m_axi_rresp(m_axi_rresp),
    .m_axi_rvalid(m_axi_rvalid));

reg read_ack_toggle=0;
always @(posedge mem_clk) begin
    if(mem_rst)read_ack_toggle<=0;
    else if(dma_read_valid)read_ack_toggle<=~read_ack_toggle;
end

// Status/data return to ctrl_clk.  Multi-bit values remain stable around the
// corresponding done/read toggle for at least two receiving clocks.
(* ASYNC_REG = "TRUE" *) reg [1:0] armed_sync=0,triggered_sync=0;
(* ASYNC_REG = "TRUE" *) reg [1:0] done_sync=0,error_sync=0;
(* ASYNC_REG = "TRUE" *) reg [2:0] read_ack_sync=0;
reg [31:0] count_meta=0,count_sync=0;
reg [SAMPLE_WIDTH-1:0] read_meta=0;
always @(posedge ctrl_clk) begin
    if(ctrl_rst)begin
        armed_sync<=0;triggered_sync<=0;done_sync<=0;error_sync<=0;
        read_ack_sync<=0;count_meta<=0;count_sync<=0;read_meta<=0;
        read_data<=0;read_valid<=0;
    end else begin
        armed_sync<={armed_sync[0],frontend_armed};
        triggered_sync<={triggered_sync[0],frontend_triggered};
        done_sync<={done_sync[0],dma_done};
        error_sync<={error_sync[0],dma_error|frontend_overflow};
        count_meta<=dma_captured;count_sync<=count_meta;
        read_meta<=dma_read_data;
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
assign error=error_sync[1];
assign sample_count=count_sync;

endmodule
`default_nettype wire
