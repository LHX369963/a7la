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
    parameter TARGET = "GENERIC",
    parameter EXTERNAL_CAPTURE = 0,
    parameter DIAGNOSTIC_BEACON = 0,
    parameter integer CHANNELS = 32,
    parameter integer PWM_CHANNELS = 4,
    parameter [31:0] CAPABILITIES =
        EXTERNAL_CAPTURE ? 32'h0000001f : 32'h0000001b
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
    input  wire [63:0] logic_inputs,
    output wire [7:0] led,
    output wire [PWM_CHANNELS-1:0] pwm_out,
    input  wire [31:0] status_flags,
    output wire [31:0] debug_bus,

    // Optional capture backend.  The DDR system image sets
    // EXTERNAL_CAPTURE=1; the compact Ethernet image uses the internal BRAM
    // backend and may leave these inputs tied low.
    output wire [31:0] backend_sample_rate,
    output wire [31:0] backend_depth,
    output wire [63:0] backend_channel_mask,
    output wire [63:0] backend_trigger_value,
    output wire [63:0] backend_trigger_mask,
    output wire [2:0]  backend_trigger_mode,
    output wire [7:0]  backend_pretrigger_percent,
    output wire        backend_arm_pulse,
    output wire        backend_stop_pulse,
    output wire        backend_read_req,
    output wire [31:0] backend_read_index,
    input  wire        backend_armed,
    input  wire        backend_triggered,
    input  wire        backend_done,
    input  wire [31:0] backend_sample_count,
    input  wire [63:0] backend_read_data,
    input  wire        backend_read_valid,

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
wire [7:0] stack_tx_axis_tdata;
wire stack_tx_axis_tvalid;
wire stack_tx_axis_tready;
wire stack_tx_axis_tlast;
wire stack_tx_axis_tuser;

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
wire [PWM_CHANNELS-1:0] pwm_enable_cfg,pwm_strobe;
wire [PWM_CHANNELS*32-1:0] pwm_period_cfg,pwm_high_cfg;
wire stop_pulse;
wire [31:0] cap_sample_rate,cap_depth;
wire [63:0] cap_channel_mask,cap_trigger_value,cap_trigger_mask;
wire [31:0] cap_read_index;
wire cap_read_req;
wire [2:0] cap_trigger_mode;
wire [7:0] cap_pretrigger_percent;
wire cap_arm_pulse;
wire cap_armed,cap_triggered,cap_done,cap_read_valid;
wire [31:0] cap_sample_count;
wire [63:0] cap_read_data;
wire [31:0] stream_sample_data;
wire stream_sample_valid,stream_sample_ready;
wire stream_start_pulse,stream_stop_pulse,stream_active,stream_overflow;
wire stream_source_running;
wire [3:0] control_debug_state;
wire [2:0] stream_builder_debug_state;
wire [1:0] stream_full_ready_debug;
wire stream_block_ready_debug;

a7la_control #(
	 .CAPABILITIES(CAPABILITIES),
	 .MAX_CAPTURE_DEPTH(EXTERNAL_CAPTURE && CHANNELS==64 ?
	                    32'd67108864 :
	                    EXTERNAL_CAPTURE ? 32'd134217728 : 32'd4096),
	 .CAPTURE_ALIGNMENT(EXTERNAL_CAPTURE && CHANNELS==64 ? 32'd2 :
	                    EXTERNAL_CAPTURE ? 32'd4 : 32'd1),
	 .CHANNELS(CHANNELS),
	 .PWM_CHANNELS(PWM_CHANNELS)
) control (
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
 .cap_read_index(cap_read_index),.cap_read_req(cap_read_req),
 .cap_armed(cap_armed),
 .cap_triggered(cap_triggered),.cap_done(cap_done),
 .cap_sample_count(cap_sample_count),.cap_read_data(cap_read_data),
 .cap_read_valid(cap_read_valid),
 .stream_data(stream_sample_data),.stream_valid(stream_sample_valid),
 .stream_ready(stream_sample_ready),.stream_start_pulse(stream_start_pulse),
 .stream_stop_pulse(stream_stop_pulse),.stream_active(stream_active),
 .stream_source_running(stream_source_running),
 .stop_pulse(stop_pulse),.debug_state(control_debug_state),
 .debug_stream_builder_state(stream_builder_debug_state),
 .debug_stream_full_ready(stream_full_ready_debug),
 .debug_stream_block_ready(stream_block_ready_debug));

pwm_bank #(.CHANNELS(PWM_CHANNELS)) pwm (
 .clk(clk),.rst(rst),.cfg_strobe(pwm_strobe),.cfg_enable(pwm_enable_cfg),
 .cfg_period(pwm_period_cfg),.cfg_high(pwm_high_cfg),.pwm_out(pwm_out));

stream_sampler incremental_sampler(
 .ctrl_clk(clk),.ctrl_rst(rst),.sample_clk(sample_clk),
	 .sample_rst(sample_rst),.logic_inputs(logic_inputs[31:0]),
	 .cfg_sample_rate(cap_sample_rate),.cfg_channel_mask(cap_channel_mask[31:0]),
 .start_pulse(stream_start_pulse),.stop_pulse(stream_stop_pulse),
 .data(stream_sample_data),.valid(stream_sample_valid),
 .ready(stream_sample_ready),.overflow(stream_overflow),
 .running(stream_source_running));

assign backend_sample_rate=cap_sample_rate;
assign backend_depth=cap_depth;
assign backend_channel_mask=cap_channel_mask;
assign backend_trigger_value=cap_trigger_value;
assign backend_trigger_mask=cap_trigger_mask;
assign backend_trigger_mode=cap_trigger_mode;
assign backend_pretrigger_percent=cap_pretrigger_percent;
assign backend_arm_pulse=cap_arm_pulse;
assign backend_stop_pulse=stop_pulse;
assign backend_read_req=cap_read_req;
assign backend_read_index=cap_read_index;

generate if(EXTERNAL_CAPTURE) begin: external_capture
    assign cap_armed=backend_armed;
    assign cap_triggered=backend_triggered;
    assign cap_done=backend_done;
    assign cap_sample_count=backend_sample_count;
    assign cap_read_data=backend_read_data;
    assign cap_read_valid=backend_read_valid;
end else begin: local_capture
    wire [31:0] local_read_data;
    bram_capture_backend backend(
        .ctrl_clk(clk),.ctrl_rst(rst),.sample_clk(sample_clk),
        .sample_rst(sample_rst),.logic_inputs(logic_inputs[31:0]),
        .cfg_sample_rate(cap_sample_rate),.cfg_depth(cap_depth),
        .cfg_channel_mask(cap_channel_mask[31:0]),
        .cfg_trigger_value(cap_trigger_value[31:0]),
        .cfg_trigger_mask(cap_trigger_mask[31:0]),
        .cfg_trigger_mode(cap_trigger_mode),
        .cfg_pretrigger_percent(cap_pretrigger_percent),
        .arm_pulse(cap_arm_pulse),.stop_pulse(stop_pulse),
        .read_req(cap_read_req),.read_index(cap_read_index),
        .read_data(local_read_data),.read_valid(cap_read_valid),
        .armed(cap_armed),.triggered(cap_triggered),.done(cap_done),
        .sample_count(cap_sample_count));
    assign cap_read_data={32'd0,local_read_data};
end endgenerate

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
generate if(PWM_CHANNELS==8) begin:pwm_leds
    assign led=pwm_enable_cfg;
end else begin:status_leds
    assign led={status_flags[3:0],pwm_enable_cfg};
end endgenerate
wire ip_tx_busy_debug,udp_tx_busy_debug;
wire ip_tx_arp_error_debug,udp_tx_payload_error_debug;
wire endpoint_tx_stalled =
    (ep_tx_hdr_valid && !tx_udp_hdr_ready) ||
    (ep_tx_valid && !tx_udp_payload_axis_tready);
reg [20:0] endpoint_stall_count=0;
always @(posedge clk) begin
    if(rst || !endpoint_tx_stalled)
        endpoint_stall_count<=0;
    else if(!(&endpoint_stall_count))
        endpoint_stall_count<=endpoint_stall_count+1'b1;
end
assign debug_bus = {
    control_debug_state,
    stream_builder_debug_state,
    stream_active,
    stream_full_ready_debug,
    stream_block_ready_debug,
    ep_tx_hdr_valid,
    tx_udp_hdr_ready,
    ep_tx_valid,
    tx_udp_payload_axis_tready,
    ep_tx_last,
    tx_eth_hdr_valid,
    tx_eth_hdr_ready,
    tx_eth_payload_axis_tvalid,
    tx_eth_payload_axis_tready,
    stack_tx_axis_tvalid,
    stack_tx_axis_tready,
    tx_axis_tvalid,
    tx_axis_tready,
    ip_tx_busy_debug,
    udp_tx_busy_debug,
    ip_tx_arp_error_debug,
    udp_tx_payload_error_debug,
    stream_overflow,
    stream_source_running,
    rx_udp_hdr_valid,
    endpoint_stall_count[20]
};
assign phy_reset_n = !rst;

assign uart_txd = 0;

reg [25:0] beacon_timer=0;
reg [5:0] beacon_index=0;
reg beacon_active=0;
reg [2:0] diagnostic_seen=0;
always @(posedge clk) begin
    if(rst) begin
        beacon_timer<=0;
        beacon_index<=0;
        beacon_active<=0;
        diagnostic_seen<=0;
    end else begin
        diagnostic_seen<=diagnostic_seen |
            {rx_udp_hdr_valid,rx_eth_hdr_valid,rx_axis_tvalid};
        if(DIAGNOSTIC_BEACON) begin
            beacon_timer<=beacon_timer+1'b1;
            if(!beacon_active && &beacon_timer) begin
                beacon_active<=1;
                beacon_index<=0;
            end else if(beacon_active && tx_axis_tready) begin
                if(beacon_index==6'd31)
                    beacon_active<=0;
                else
                    beacon_index<=beacon_index+1'b1;
            end
        end
    end
end

function [7:0] beacon_byte;
    input [5:0] index;
    begin
        case(index)
          0:beacon_byte=8'hd8; 1:beacon_byte=8'h43;
          2:beacon_byte=8'hae; 3:beacon_byte=8'h2e;
          4:beacon_byte=8'hfb; 5:beacon_byte=8'h91;
          6:beacon_byte=8'h02; 7:beacon_byte=8'h00;
          8:beacon_byte=8'h00; 9:beacon_byte=8'h00;
         10:beacon_byte=8'h07;11:beacon_byte=8'h02;
         12:beacon_byte=8'h88;13:beacon_byte=8'hb5;
         14:beacon_byte="A";15:beacon_byte="7";
         16:beacon_byte="D";17:beacon_byte="G";
         18:beacon_byte=status_flags[31:24];
         19:beacon_byte=status_flags[23:16];
         20:beacon_byte=status_flags[15:8];
         21:beacon_byte=status_flags[7:0];
         22:beacon_byte={5'd0,diagnostic_seen};
         23:beacon_byte={5'd0,rx_udp_hdr_valid,rx_eth_hdr_valid,rx_axis_tvalid};
         24:beacon_byte=rx_eth_type[15:8];
         25:beacon_byte=rx_eth_type[7:0];
         26:beacon_byte=8'd0;
         27:beacon_byte=8'd0;
         28:beacon_byte=beacon_timer[25:18];
         29:beacon_byte=beacon_timer[17:10];
         30:beacon_byte=beacon_timer[9:2];
         default:beacon_byte={6'd0,beacon_timer[1:0]};
        endcase
    end
endfunction

assign tx_axis_tdata=beacon_active ? beacon_byte(beacon_index) :
    stack_tx_axis_tdata;
assign tx_axis_tvalid=beacon_active ? 1'b1 : stack_tx_axis_tvalid;
assign tx_axis_tlast=beacon_active ? beacon_index==6'd31 :
    stack_tx_axis_tlast;
assign tx_axis_tuser=beacon_active ? 1'b0 : stack_tx_axis_tuser;
assign stack_tx_axis_tready=beacon_active ? 1'b0 : tx_axis_tready;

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
    .m_axis_tdata(stack_tx_axis_tdata),
    .m_axis_tvalid(stack_tx_axis_tvalid),
    .m_axis_tready(stack_tx_axis_tready),
    .m_axis_tlast(stack_tx_axis_tlast),
    .m_axis_tuser(stack_tx_axis_tuser),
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
    .ip_tx_busy(ip_tx_busy_debug),
    .udp_rx_busy(),
    .udp_tx_busy(udp_tx_busy_debug),
    .ip_rx_error_header_early_termination(),
    .ip_rx_error_payload_early_termination(),
    .ip_rx_error_invalid_header(),
    .ip_rx_error_invalid_checksum(),
    .ip_tx_error_payload_early_termination(),
    .ip_tx_error_arp_failed(ip_tx_arp_error_debug),
    .udp_rx_error_header_early_termination(),
    .udp_rx_error_payload_early_termination(),
    .udp_tx_error_payload_early_termination(udp_tx_payload_error_debug),
    // Configuration
    .local_mac(local_mac),
    .local_ip(local_ip),
    .gateway_ip(gateway_ip),
    .subnet_mask(subnet_mask),
    .clear_arp_cache(0)
);

endmodule

`resetall
