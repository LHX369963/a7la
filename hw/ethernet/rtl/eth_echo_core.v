/*

Copyright (c) 2014-2018 Alex Forencich

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.

*/

// Language: Verilog 2001

`resetall
`timescale 1ns / 1ps
`default_nettype none

/*
 * FPGA core logic
 */
module eth_echo_core #
(
    parameter TARGET = "GENERIC"
)
(
    /*
     * Clock: 125MHz
     * Synchronous reset
     */
    input  wire       clk,
    input  wire       clk90,
    input  wire       rst,
    input  wire       sample_clk,
    input  wire       sample_rst,

    /*
     * GPIO
     */
    input  wire       btnu,
    input  wire       btnl,
    input  wire       btnd,
    input  wire       btnr,
    input  wire       btnc,
    input  wire [7:0] sw,
    input  wire [31:0] logic_inputs,
    output wire [7:0] led,
    output wire [3:0] pwm_out,
    input  wire [31:0] status_flags,
    output wire [31:0] debug_bus,

    /*
     * Ethernet: 1000BASE-T RGMII
     */
    input  wire       phy_rx_clk,
    input  wire [3:0] phy_rxd,
    input  wire       phy_rx_ctl,
    output wire       phy_tx_clk,
    output wire [3:0] phy_txd,
    output wire       phy_tx_ctl,
    output wire       phy_reset_n,
    input  wire       phy_int_n,
    input  wire       phy_pme_n,

    /*
     * UART: 115200 bps, 8N1
     */
    input  wire       uart_rxd,
    output wire       uart_txd
);

// AXI between MAC and Ethernet modules
wire [7:0] rx_axis_tdata;
wire rx_axis_tvalid;
wire rx_axis_tready;
wire rx_axis_tlast;
wire rx_axis_tuser;

wire [7:0] tx_axis_tdata;
wire tx_axis_tvalid;
wire tx_axis_tready;
wire tx_axis_tlast;
wire tx_axis_tuser;

// Ethernet frame between Ethernet modules and UDP stack
wire rx_eth_hdr_ready;
wire rx_eth_hdr_valid;
wire [47:0] rx_eth_dest_mac;
wire [47:0] rx_eth_src_mac;
wire [15:0] rx_eth_type;
wire [7:0] rx_eth_payload_axis_tdata;
wire rx_eth_payload_axis_tvalid;
wire rx_eth_payload_axis_tready;
wire rx_eth_payload_axis_tlast;
wire rx_eth_payload_axis_tuser;

wire tx_eth_hdr_ready;
wire tx_eth_hdr_valid;
wire [47:0] tx_eth_dest_mac;
wire [47:0] tx_eth_src_mac;
wire [15:0] tx_eth_type;
wire [7:0] tx_eth_payload_axis_tdata;
wire tx_eth_payload_axis_tvalid;
wire tx_eth_payload_axis_tready;
wire tx_eth_payload_axis_tlast;
wire tx_eth_payload_axis_tuser;

// IP frame connections
wire rx_ip_hdr_valid;
wire rx_ip_hdr_ready;
wire [47:0] rx_ip_eth_dest_mac;
wire [47:0] rx_ip_eth_src_mac;
wire [15:0] rx_ip_eth_type;
wire [3:0] rx_ip_version;
wire [3:0] rx_ip_ihl;
wire [5:0] rx_ip_dscp;
wire [1:0] rx_ip_ecn;
wire [15:0] rx_ip_length;
wire [15:0] rx_ip_identification;
wire [2:0] rx_ip_flags;
wire [12:0] rx_ip_fragment_offset;
wire [7:0] rx_ip_ttl;
wire [7:0] rx_ip_protocol;
wire [15:0] rx_ip_header_checksum;
wire [31:0] rx_ip_source_ip;
wire [31:0] rx_ip_dest_ip;
wire [7:0] rx_ip_payload_axis_tdata;
wire rx_ip_payload_axis_tvalid;
wire rx_ip_payload_axis_tready;
wire rx_ip_payload_axis_tlast;
wire rx_ip_payload_axis_tuser;

wire tx_ip_hdr_valid;
wire tx_ip_hdr_ready;
wire [5:0] tx_ip_dscp;
wire [1:0] tx_ip_ecn;
wire [15:0] tx_ip_length;
wire [7:0] tx_ip_ttl;
wire [7:0] tx_ip_protocol;
wire [31:0] tx_ip_source_ip;
wire [31:0] tx_ip_dest_ip;
wire [7:0] tx_ip_payload_axis_tdata;
wire tx_ip_payload_axis_tvalid;
wire tx_ip_payload_axis_tready;
wire tx_ip_payload_axis_tlast;
wire tx_ip_payload_axis_tuser;

// UDP frame connections
wire rx_udp_hdr_valid;
wire rx_udp_hdr_ready;
wire [47:0] rx_udp_eth_dest_mac;
wire [47:0] rx_udp_eth_src_mac;
wire [15:0] rx_udp_eth_type;
wire [3:0] rx_udp_ip_version;
wire [3:0] rx_udp_ip_ihl;
wire [5:0] rx_udp_ip_dscp;
wire [1:0] rx_udp_ip_ecn;
wire [15:0] rx_udp_ip_length;
wire [15:0] rx_udp_ip_identification;
wire [2:0] rx_udp_ip_flags;
wire [12:0] rx_udp_ip_fragment_offset;
wire [7:0] rx_udp_ip_ttl;
wire [7:0] rx_udp_ip_protocol;
wire [15:0] rx_udp_ip_header_checksum;
wire [31:0] rx_udp_ip_source_ip;
wire [31:0] rx_udp_ip_dest_ip;
wire [15:0] rx_udp_source_port;
wire [15:0] rx_udp_dest_port;
wire [15:0] rx_udp_length;
wire [15:0] rx_udp_checksum;
wire [7:0] rx_udp_payload_axis_tdata;
wire rx_udp_payload_axis_tvalid;
wire rx_udp_payload_axis_tready;
wire rx_udp_payload_axis_tlast;
wire rx_udp_payload_axis_tuser;

wire tx_udp_hdr_valid;
wire tx_udp_hdr_ready;
wire [5:0] tx_udp_ip_dscp;
wire [1:0] tx_udp_ip_ecn;
wire [7:0] tx_udp_ip_ttl;
wire [31:0] tx_udp_ip_source_ip;
wire [31:0] tx_udp_ip_dest_ip;
wire [15:0] tx_udp_source_port;
wire [15:0] tx_udp_dest_port;
wire [15:0] tx_udp_length;
wire [15:0] tx_udp_checksum;
wire [7:0] tx_udp_payload_axis_tdata;
wire tx_udp_payload_axis_tvalid;
wire tx_udp_payload_axis_tready;
wire tx_udp_payload_axis_tlast;
wire tx_udp_payload_axis_tuser;

wire [7:0] rx_fifo_udp_payload_axis_tdata;
wire rx_fifo_udp_payload_axis_tvalid;
wire rx_fifo_udp_payload_axis_tready;
wire rx_fifo_udp_payload_axis_tlast;
wire rx_fifo_udp_payload_axis_tuser;

wire [7:0] tx_fifo_udp_payload_axis_tdata;
wire tx_fifo_udp_payload_axis_tvalid;
wire tx_fifo_udp_payload_axis_tready;
wire tx_fifo_udp_payload_axis_tlast;
wire tx_fifo_udp_payload_axis_tuser;

// Configuration
wire [47:0] local_mac   = 48'h02_00_00_00_07_02;
wire [31:0] local_ip    = {8'd192, 8'd168, 8'd7,   8'd2};
wire [31:0] gateway_ip  = {8'd192, 8'd168, 8'd7,   8'd1};
wire [31:0] subnet_mask = {8'd255, 8'd255, 8'd255, 8'd0};

// IP ports not used
assign rx_ip_hdr_ready = 1;
assign rx_ip_payload_axis_tready = 1;

assign tx_ip_hdr_valid = 0;
assign tx_ip_dscp = 0;
assign tx_ip_ecn = 0;
assign tx_ip_length = 0;
assign tx_ip_ttl = 0;
assign tx_ip_protocol = 0;
assign tx_ip_source_ip = 0;
assign tx_ip_dest_ip = 0;
assign tx_ip_payload_axis_tdata = 0;
assign tx_ip_payload_axis_tvalid = 0;
assign tx_ip_payload_axis_tlast = 0;
assign tx_ip_payload_axis_tuser = 0;

// Versioned A7LA control plane.  A complete request is validated before any
// configuration change is applied; response generation is independent of the
// receive stream and therefore also works with host retry/backpressure.
wire ep_rx_hdr_ready, ep_rx_ready;
wire ep_tx_hdr_valid, ep_tx_valid, ep_tx_last;
wire [31:0] ep_tx_dest_ip;
wire [15:0] ep_tx_dest_port, ep_tx_source_port, ep_tx_udp_length;
wire [7:0] ep_tx_data;
wire [3:0] pwm_enable_cfg, pwm_strobe;
wire [127:0] pwm_period_cfg, pwm_high_cfg;
wire stop_pulse;
wire [31:0] cap_sample_rate,cap_depth,cap_channel_mask,cap_trigger_value,cap_trigger_mask;
wire [31:0] cap_read_index,cap_read_data_sample;
reg [31:0] cap_read_meta=0,cap_read_data=0;
wire [2:0] cap_trigger_mode;
wire [7:0] cap_pretrigger_percent;
wire cap_arm_pulse;
wire cap_armed_sample,cap_triggered_sample,cap_done_sample;
wire [31:0] cap_sample_count_sample;
(* ASYNC_REG = "TRUE" *) reg [1:0] cap_armed_sync=0,cap_triggered_sync=0,cap_done_sync=0;
reg [31:0] cap_count_meta=0,cap_sample_count=0;
wire cap_armed=cap_armed_sync[1],cap_triggered=cap_triggered_sync[1];
wire cap_done=cap_done_sync[1];
always @(posedge clk) begin
 if(rst)begin
  cap_armed_sync<=0;cap_triggered_sync<=0;cap_done_sync<=0;
  cap_count_meta<=0;cap_sample_count<=0;
  cap_read_meta<=0;cap_read_data<=0;
 end else begin
  cap_armed_sync<={cap_armed_sync[0],cap_armed_sample};
  cap_triggered_sync<={cap_triggered_sync[0],cap_triggered_sample};
  cap_done_sync<={cap_done_sync[0],cap_done_sample};
  cap_count_meta<=cap_sample_count_sample;cap_sample_count<=cap_count_meta;
  cap_read_meta<=cap_read_data_sample;cap_read_data<=cap_read_meta;
 end
end

a7la_control control (
 .clk(clk),.rst(rst),
 .rx_hdr_valid(rx_udp_hdr_valid),.rx_hdr_ready(ep_rx_hdr_ready),
 .rx_source_ip(rx_udp_ip_source_ip),.rx_source_port(rx_udp_source_port),
 .rx_dest_port(rx_udp_dest_port),.rx_udp_length(rx_udp_length),
 .rx_data(rx_udp_payload_axis_tdata),.rx_valid(rx_udp_payload_axis_tvalid),
 .rx_ready(ep_rx_ready),.rx_last(rx_udp_payload_axis_tlast),
 .rx_user(rx_udp_payload_axis_tuser),
 .tx_hdr_valid(ep_tx_hdr_valid),.tx_hdr_ready(tx_udp_hdr_ready),
 .tx_dest_ip(ep_tx_dest_ip),.tx_dest_port(ep_tx_dest_port),
 .tx_source_port(ep_tx_source_port),.tx_udp_length(ep_tx_udp_length),
 .tx_data(ep_tx_data),.tx_valid(ep_tx_valid),
 .tx_ready(tx_udp_payload_axis_tready),.tx_last(ep_tx_last),
 .pwm_enable(pwm_enable_cfg),.pwm_periods(pwm_period_cfg),
 .pwm_highs(pwm_high_cfg),.pwm_strobe(pwm_strobe),
 .status_flags(status_flags),
 .cap_sample_rate(cap_sample_rate),.cap_depth(cap_depth),
 .cap_channel_mask(cap_channel_mask),.cap_trigger_value(cap_trigger_value),
 .cap_trigger_mask(cap_trigger_mask),.cap_trigger_mode(cap_trigger_mode),
 .cap_pretrigger_percent(cap_pretrigger_percent),.cap_arm_pulse(cap_arm_pulse),
 .cap_read_index(cap_read_index),.cap_armed(cap_armed),
 .cap_triggered(cap_triggered),.cap_done(cap_done),
 .cap_sample_count(cap_sample_count),.cap_read_data(cap_read_data),
 .stop_pulse(stop_pulse));

pwm_bank pwm (
 .clk(clk),.rst(rst),.cfg_strobe(pwm_strobe),.cfg_enable(pwm_enable_cfg),
 .cfg_period(pwm_period_cfg),.cfg_high(pwm_high_cfg),.pwm_out(pwm_out));

// Stable configuration buses cross only while the capture engine is idle.
// Toggle synchronizers carry the arm/stop events into the 200 MHz sample
// domain without relying on pulse width.
reg arm_toggle=0,stop_toggle=0;
always @(posedge clk) begin
 if (rst) begin arm_toggle<=0;stop_toggle<=0;end
 else begin
  if(cap_arm_pulse)arm_toggle<=~arm_toggle;
  if(stop_pulse)stop_toggle<=~stop_toggle;
 end
end
(* ASYNC_REG = "TRUE" *) reg [2:0] arm_sync=0,stop_sync=0;
always @(posedge sample_clk) begin
 if(sample_rst)begin arm_sync<=0;stop_sync<=0;end
 else begin arm_sync<={arm_sync[1:0],arm_toggle};stop_sync<={stop_sync[1:0],stop_toggle};end
end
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
always @(posedge sample_clk) begin
 if(sample_rst)begin
  pre_dividend<=0;calculated_pre_samples<=0;sample_pre_count<=0;
  pre_add_remaining<=0;pre_state<=0;capture_arm_internal<=0;
  sample_depth<=13'd4096;sample_channel_mask<=32'hffffffff;
  sample_trigger_value<=0;sample_trigger_mask<=0;sample_trigger_mode<=0;
  sample_rate<=32'd100000000;
 end else begin
  capture_arm_internal<=0;
  if(sample_arm)begin
   sample_depth<=cap_depth[12:0];sample_channel_mask<=cap_channel_mask;
   sample_trigger_value<=cap_trigger_value;sample_trigger_mask<=cap_trigger_mask;
   sample_trigger_mode<=cap_trigger_mode;sample_rate<=cap_sample_rate;
   pre_dividend<=0;pre_add_remaining<=cap_pretrigger_percent;
   calculated_pre_samples<=0;pre_state<=1;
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
                      sample_depth[11:0]-1'b1 :
                      calculated_pre_samples[11:0];
    pre_state<=3;
   end
  end else if(pre_state==3)begin
   pre_state<=0;capture_arm_internal<=1;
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
wire sample_tick_enable;wire [7:0] active_sample_divider;
sample_tick tickgen(.clk(sample_clk),.rst(sample_rst),.cfg_strobe(capture_arm_internal),
 .cfg_divider(sample_divider(sample_rate)),.tick(sample_tick_enable),
 .active_divider(active_sample_divider));
(* IOB = "TRUE" *) reg [31:0] sampled_inputs=0;
always @(posedge sample_clk) begin
 if(sample_rst)sampled_inputs<=0;
 else if(sample_tick_enable)sampled_inputs<=logic_inputs;
end
wire [12:0] bram_count;
wire [11:0] bram_read_index=cap_read_index[11:0];
bram_capture #(.ADDR_WIDTH(12)) capture (
 .clk(sample_clk),.rst(sample_rst),.arm(capture_arm_internal),.stop(sample_stop),
 .sample_in(sampled_inputs&sample_channel_mask),.sample_valid(sample_tick_enable),
 .trigger_mask(sample_trigger_mask),.trigger_value(sample_trigger_value),
 .trigger_mode(sample_trigger_mode),.capture_depth(sample_depth),
 .pretrigger_count(sample_pre_count),.armed(cap_armed_sample),
 .triggered(cap_triggered_sample),.done(cap_done_sample),.sample_count(bram_count),
 .rd_index(bram_read_index),.rd_data(cap_read_data_sample));
assign cap_sample_count_sample={19'd0,bram_count};

assign rx_udp_hdr_ready = ep_rx_hdr_ready;
assign rx_udp_payload_axis_tready = ep_rx_ready;
assign tx_udp_hdr_valid = ep_tx_hdr_valid;
assign tx_udp_ip_dscp = 0;
assign tx_udp_ip_ecn = 0;
assign tx_udp_ip_ttl = 64;
assign tx_udp_ip_source_ip = local_ip;
assign tx_udp_ip_dest_ip = ep_tx_dest_ip;
assign tx_udp_source_port = ep_tx_source_port;
assign tx_udp_dest_port = ep_tx_dest_port;
assign tx_udp_length = ep_tx_udp_length;
assign tx_udp_checksum = 0;

assign tx_udp_payload_axis_tdata = ep_tx_data;
assign tx_udp_payload_axis_tvalid = ep_tx_valid;
assign tx_udp_payload_axis_tlast = ep_tx_last;
assign tx_udp_payload_axis_tuser = 0;

//assign led = sw;
assign led = {status_flags[3:0],pwm_enable_cfg};
assign debug_bus = {
    tx_axis_tdata,
    tx_eth_hdr_valid,
    rx_udp_hdr_valid,
    rst,
    tx_axis_tvalid,
    rx_axis_tuser,
    rx_axis_tlast,
    rx_axis_tvalid,
    rx_eth_hdr_valid,
    rx_eth_type
};
assign phy_reset_n = !rst;

assign uart_txd = 0;

eth_mac_1g_rgmii_fifo #(
    .TARGET(TARGET),
    .IODDR_STYLE("IODDR"),
    .CLOCK_INPUT_STYLE("BUFR"),
    .USE_CLK90("TRUE"),
    .ENABLE_PADDING(1),
    .MIN_FRAME_LENGTH(64),
    .TX_FIFO_DEPTH(4096),
    .TX_FRAME_FIFO(1),
    .RX_FIFO_DEPTH(4096),
    .RX_FRAME_FIFO(1)
)
eth_mac_inst (
    .gtx_clk(clk),
    .gtx_clk90(clk90),
    .gtx_rst(rst),
    .logic_clk(clk),
    .logic_rst(rst),

    .tx_axis_tdata(tx_axis_tdata),
    .tx_axis_tvalid(tx_axis_tvalid),
    .tx_axis_tready(tx_axis_tready),
    .tx_axis_tlast(tx_axis_tlast),
    .tx_axis_tuser(tx_axis_tuser),

    .rx_axis_tdata(rx_axis_tdata),
    .rx_axis_tvalid(rx_axis_tvalid),
    .rx_axis_tready(rx_axis_tready),
    .rx_axis_tlast(rx_axis_tlast),
    .rx_axis_tuser(rx_axis_tuser),

    .rgmii_rx_clk(phy_rx_clk),
    .rgmii_rxd(phy_rxd),
    .rgmii_rx_ctl(phy_rx_ctl),
    .rgmii_tx_clk(phy_tx_clk),
    .rgmii_txd(phy_txd),
    .rgmii_tx_ctl(phy_tx_ctl),

    .tx_fifo_overflow(),
    .tx_fifo_bad_frame(),
    .tx_fifo_good_frame(),
    .rx_error_bad_frame(),
    .rx_error_bad_fcs(),
    .rx_fifo_overflow(),
    .rx_fifo_bad_frame(),
    .rx_fifo_good_frame(),
    .speed(),

    .cfg_ifg(8'd12),
    .cfg_tx_enable(1'b1),
    .cfg_rx_enable(1'b1)
);

eth_axis_rx
eth_axis_rx_inst (
    .clk(clk),
    .rst(rst),
    // AXI input
    .s_axis_tdata(rx_axis_tdata),
    .s_axis_tvalid(rx_axis_tvalid),
    .s_axis_tready(rx_axis_tready),
    .s_axis_tlast(rx_axis_tlast),
    .s_axis_tuser(rx_axis_tuser),
    // Ethernet frame output
    .m_eth_hdr_valid(rx_eth_hdr_valid),
    .m_eth_hdr_ready(rx_eth_hdr_ready),
    .m_eth_dest_mac(rx_eth_dest_mac),
    .m_eth_src_mac(rx_eth_src_mac),
    .m_eth_type(rx_eth_type),
    .m_eth_payload_axis_tdata(rx_eth_payload_axis_tdata),
    .m_eth_payload_axis_tvalid(rx_eth_payload_axis_tvalid),
    .m_eth_payload_axis_tready(rx_eth_payload_axis_tready),
    .m_eth_payload_axis_tlast(rx_eth_payload_axis_tlast),
    .m_eth_payload_axis_tuser(rx_eth_payload_axis_tuser),
    // Status signals
    .busy(),
    .error_header_early_termination()
);

eth_axis_tx
eth_axis_tx_inst (
    .clk(clk),
    .rst(rst),
    // Ethernet frame input
    .s_eth_hdr_valid(tx_eth_hdr_valid),
    .s_eth_hdr_ready(tx_eth_hdr_ready),
    .s_eth_dest_mac(tx_eth_dest_mac),
    .s_eth_src_mac(tx_eth_src_mac),
    .s_eth_type(tx_eth_type),
    .s_eth_payload_axis_tdata(tx_eth_payload_axis_tdata),
    .s_eth_payload_axis_tvalid(tx_eth_payload_axis_tvalid),
    .s_eth_payload_axis_tready(tx_eth_payload_axis_tready),
    .s_eth_payload_axis_tlast(tx_eth_payload_axis_tlast),
    .s_eth_payload_axis_tuser(tx_eth_payload_axis_tuser),
    // AXI output
    .m_axis_tdata(tx_axis_tdata),
    .m_axis_tvalid(tx_axis_tvalid),
    .m_axis_tready(tx_axis_tready),
    .m_axis_tlast(tx_axis_tlast),
    .m_axis_tuser(tx_axis_tuser),
    // Status signals
    .busy()
);

udp_complete
udp_complete_inst (
    .clk(clk),
    .rst(rst),
    // Ethernet frame input
    .s_eth_hdr_valid(rx_eth_hdr_valid),
    .s_eth_hdr_ready(rx_eth_hdr_ready),
    .s_eth_dest_mac(rx_eth_dest_mac),
    .s_eth_src_mac(rx_eth_src_mac),
    .s_eth_type(rx_eth_type),
    .s_eth_payload_axis_tdata(rx_eth_payload_axis_tdata),
    .s_eth_payload_axis_tvalid(rx_eth_payload_axis_tvalid),
    .s_eth_payload_axis_tready(rx_eth_payload_axis_tready),
    .s_eth_payload_axis_tlast(rx_eth_payload_axis_tlast),
    .s_eth_payload_axis_tuser(rx_eth_payload_axis_tuser),
    // Ethernet frame output
    .m_eth_hdr_valid(tx_eth_hdr_valid),
    .m_eth_hdr_ready(tx_eth_hdr_ready),
    .m_eth_dest_mac(tx_eth_dest_mac),
    .m_eth_src_mac(tx_eth_src_mac),
    .m_eth_type(tx_eth_type),
    .m_eth_payload_axis_tdata(tx_eth_payload_axis_tdata),
    .m_eth_payload_axis_tvalid(tx_eth_payload_axis_tvalid),
    .m_eth_payload_axis_tready(tx_eth_payload_axis_tready),
    .m_eth_payload_axis_tlast(tx_eth_payload_axis_tlast),
    .m_eth_payload_axis_tuser(tx_eth_payload_axis_tuser),
    // IP frame input
    .s_ip_hdr_valid(tx_ip_hdr_valid),
    .s_ip_hdr_ready(tx_ip_hdr_ready),
    .s_ip_dscp(tx_ip_dscp),
    .s_ip_ecn(tx_ip_ecn),
    .s_ip_length(tx_ip_length),
    .s_ip_ttl(tx_ip_ttl),
    .s_ip_protocol(tx_ip_protocol),
    .s_ip_source_ip(tx_ip_source_ip),
    .s_ip_dest_ip(tx_ip_dest_ip),
    .s_ip_payload_axis_tdata(tx_ip_payload_axis_tdata),
    .s_ip_payload_axis_tvalid(tx_ip_payload_axis_tvalid),
    .s_ip_payload_axis_tready(tx_ip_payload_axis_tready),
    .s_ip_payload_axis_tlast(tx_ip_payload_axis_tlast),
    .s_ip_payload_axis_tuser(tx_ip_payload_axis_tuser),
    // IP frame output
    .m_ip_hdr_valid(rx_ip_hdr_valid),
    .m_ip_hdr_ready(rx_ip_hdr_ready),
    .m_ip_eth_dest_mac(rx_ip_eth_dest_mac),
    .m_ip_eth_src_mac(rx_ip_eth_src_mac),
    .m_ip_eth_type(rx_ip_eth_type),
    .m_ip_version(rx_ip_version),
    .m_ip_ihl(rx_ip_ihl),
    .m_ip_dscp(rx_ip_dscp),
    .m_ip_ecn(rx_ip_ecn),
    .m_ip_length(rx_ip_length),
    .m_ip_identification(rx_ip_identification),
    .m_ip_flags(rx_ip_flags),
    .m_ip_fragment_offset(rx_ip_fragment_offset),
    .m_ip_ttl(rx_ip_ttl),
    .m_ip_protocol(rx_ip_protocol),
    .m_ip_header_checksum(rx_ip_header_checksum),
    .m_ip_source_ip(rx_ip_source_ip),
    .m_ip_dest_ip(rx_ip_dest_ip),
    .m_ip_payload_axis_tdata(rx_ip_payload_axis_tdata),
    .m_ip_payload_axis_tvalid(rx_ip_payload_axis_tvalid),
    .m_ip_payload_axis_tready(rx_ip_payload_axis_tready),
    .m_ip_payload_axis_tlast(rx_ip_payload_axis_tlast),
    .m_ip_payload_axis_tuser(rx_ip_payload_axis_tuser),
    // UDP frame input
    .s_udp_hdr_valid(tx_udp_hdr_valid),
    .s_udp_hdr_ready(tx_udp_hdr_ready),
    .s_udp_ip_dscp(tx_udp_ip_dscp),
    .s_udp_ip_ecn(tx_udp_ip_ecn),
    .s_udp_ip_ttl(tx_udp_ip_ttl),
    .s_udp_ip_source_ip(tx_udp_ip_source_ip),
    .s_udp_ip_dest_ip(tx_udp_ip_dest_ip),
    .s_udp_source_port(tx_udp_source_port),
    .s_udp_dest_port(tx_udp_dest_port),
    .s_udp_length(tx_udp_length),
    .s_udp_checksum(tx_udp_checksum),
    .s_udp_payload_axis_tdata(tx_udp_payload_axis_tdata),
    .s_udp_payload_axis_tvalid(tx_udp_payload_axis_tvalid),
    .s_udp_payload_axis_tready(tx_udp_payload_axis_tready),
    .s_udp_payload_axis_tlast(tx_udp_payload_axis_tlast),
    .s_udp_payload_axis_tuser(tx_udp_payload_axis_tuser),
    // UDP frame output
    .m_udp_hdr_valid(rx_udp_hdr_valid),
    .m_udp_hdr_ready(rx_udp_hdr_ready),
    .m_udp_eth_dest_mac(rx_udp_eth_dest_mac),
    .m_udp_eth_src_mac(rx_udp_eth_src_mac),
    .m_udp_eth_type(rx_udp_eth_type),
    .m_udp_ip_version(rx_udp_ip_version),
    .m_udp_ip_ihl(rx_udp_ip_ihl),
    .m_udp_ip_dscp(rx_udp_ip_dscp),
    .m_udp_ip_ecn(rx_udp_ip_ecn),
    .m_udp_ip_length(rx_udp_ip_length),
    .m_udp_ip_identification(rx_udp_ip_identification),
    .m_udp_ip_flags(rx_udp_ip_flags),
    .m_udp_ip_fragment_offset(rx_udp_ip_fragment_offset),
    .m_udp_ip_ttl(rx_udp_ip_ttl),
    .m_udp_ip_protocol(rx_udp_ip_protocol),
    .m_udp_ip_header_checksum(rx_udp_ip_header_checksum),
    .m_udp_ip_source_ip(rx_udp_ip_source_ip),
    .m_udp_ip_dest_ip(rx_udp_ip_dest_ip),
    .m_udp_source_port(rx_udp_source_port),
    .m_udp_dest_port(rx_udp_dest_port),
    .m_udp_length(rx_udp_length),
    .m_udp_checksum(rx_udp_checksum),
    .m_udp_payload_axis_tdata(rx_udp_payload_axis_tdata),
    .m_udp_payload_axis_tvalid(rx_udp_payload_axis_tvalid),
    .m_udp_payload_axis_tready(rx_udp_payload_axis_tready),
    .m_udp_payload_axis_tlast(rx_udp_payload_axis_tlast),
    .m_udp_payload_axis_tuser(rx_udp_payload_axis_tuser),
    // Status signals
    .ip_rx_busy(),
    .ip_tx_busy(),
    .udp_rx_busy(),
    .udp_tx_busy(),
    .ip_rx_error_header_early_termination(),
    .ip_rx_error_payload_early_termination(),
    .ip_rx_error_invalid_header(),
    .ip_rx_error_invalid_checksum(),
    .ip_tx_error_payload_early_termination(),
    .ip_tx_error_arp_failed(),
    .udp_rx_error_header_early_termination(),
    .udp_rx_error_payload_early_termination(),
    .udp_tx_error_payload_early_termination(),
    // Configuration
    .local_mac(local_mac),
    .local_ip(local_ip),
    .gateway_ip(gateway_ip),
    .subnet_mask(subnet_mask),
    .clear_arp_cache(0)
);

endmodule

`resetall
