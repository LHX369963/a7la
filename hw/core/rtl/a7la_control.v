`timescale 1ns/1ps
`default_nettype none

// Datagram-oriented A7LA v1 control endpoint.
//
// The surrounding UDP stack supplies one payload byte per cycle.  This block
// validates the complete 32-byte A7LA header (including Ethernet CRC-32),
// applies side effects only after validation, and emits a versioned response.
// Requests are limited to 1400 payload bytes by the protocol; the control
// requests implemented here need at most 44 bytes total.  Finite capture
// responses aggregate up to 64 samples per datagram.
module a7la_control #(
    parameter integer CLOCK_HZ = 125000000,
    parameter integer BRAM_WORDS = 4096,
    parameter [63:0] DDR_BYTES = 64'd536870912,
    parameter [31:0] CAPABILITIES = 32'h00000003,
    parameter [31:0] MAX_CAPTURE_DEPTH = BRAM_WORDS,
    parameter [31:0] CAPTURE_ALIGNMENT = 1,
    parameter integer CHANNELS = 32,
    parameter integer PWM_CHANNELS = 4,
    parameter [15:0] FIRMWARE_VERSION = 16'h0002
) (
    input  wire        clk,
    input  wire        rst,

    input  wire        rx_hdr_valid,
    output wire        rx_hdr_ready,
    input  wire [31:0] rx_source_ip,
    input  wire [15:0] rx_source_port,
    input  wire [15:0] rx_dest_port,
    input  wire [15:0] rx_udp_length,
    input  wire [7:0]  rx_data,
    input  wire        rx_valid,
    output wire        rx_ready,
    input  wire        rx_last,
    input  wire        rx_user,

    output wire        tx_hdr_valid,
    input  wire        tx_hdr_ready,
    output wire [31:0] tx_dest_ip,
    output wire [15:0] tx_dest_port,
    output wire [15:0] tx_source_port,
    output wire [15:0] tx_udp_length,
    output wire [7:0]  tx_data,
    output wire        tx_valid,
    input  wire        tx_ready,
    output wire        tx_last,

    output wire [PWM_CHANNELS-1:0] pwm_enable,
    output wire [PWM_CHANNELS*32-1:0] pwm_periods,
    output wire [PWM_CHANNELS*32-1:0] pwm_highs,
    output reg  [PWM_CHANNELS-1:0] pwm_strobe,
    input  wire [31:0] status_flags,
    output reg  [31:0] cap_sample_rate,
    output reg  [31:0] cap_depth,
    output reg  [63:0] cap_channel_mask,
    output reg  [63:0] cap_trigger_value,
    output reg  [63:0] cap_trigger_mask,
    output reg  [2:0]  cap_trigger_mode,
    output reg  [7:0]  cap_pretrigger_percent,
    output reg          cap_arm_pulse,
    output reg  [31:0] cap_read_index,
    output reg          cap_read_req,
    input  wire         cap_armed,
    input  wire         cap_triggered,
    input  wire         cap_done,
    input  wire [31:0]  cap_sample_count,
    input  wire [63:0]  cap_read_data,
    input  wire         cap_read_valid,
    input  wire [31:0]  stream_data,
    input  wire         stream_valid,
    output wire         stream_ready,
    input  wire         stream_source_running,
    output reg          stream_start_pulse,
    output reg          stream_stop_pulse,
    output reg          stream_active,
    output reg          stop_pulse,
    output wire [3:0]   debug_state,
    output wire [2:0]   debug_stream_builder_state,
    output wire [1:0]   debug_stream_full_ready,
    output wire         debug_stream_block_ready
);

localparam [3:0] S_IDLE=0, S_RX=1, S_CHECK=2, S_APPLY=3,
                 S_CRC=4, S_HDR=5, S_TX=6, S_DROP=7, S_DRAIN=8,
                 S_WAIT_READ=9, S_RLE=10, S_PATCH_CRC=11,
                 S_CRC_WRITE=12;
reg [3:0] state = S_IDLE;
assign debug_state = state;

reg [7:0] rx_mem [0:79];
reg [6:0] rx_index = 0;
reg [15:0] expected_bytes = 0;
reg [31:0] request_crc = 32'hffffffff;
reg [31:0] source_ip = 0;
reg [15:0] source_port = 0;

reg [31:0] session = 0, sequence = 0;
reg [15:0] command = 0, response_status = 0;
reg [15:0] response_payload_len = 0;
reg [31:0] response_crc = 0, crc_work = 32'hffffffff;
reg [10:0] crc_index = 0, tx_index = 0;
reg [7:0] crc_byte = 0;
reg [7:0] tx_data_reg=0;
reg tx_last_reg=0;
reg [1:0] crc_patch_index=0;
// The packet is materialized while its CRC is calculated.  Besides avoiding
// recomputing the large payload mux, this keeps the one-byte-per-cycle UDP
// transmit path timing-clean at 125 MHz.
(* ram_style = "block" *) reg [7:0] tx_packet_mem [0:2047];

localparam integer PWM_INDEX_WIDTH=$clog2(PWM_CHANNELS);
reg [PWM_CHANNELS-1:0] pwm_enable_reg = 0;
reg [31:0] pwm_period [0:PWM_CHANNELS-1];
reg [31:0] pwm_high [0:PWM_CHANNELS-1];
reg [PWM_INDEX_WIDTH-1:0] selected_pwm = 0;
reg [31:0] capture_id = 0;
reg [63:0] read_offset = 0;
reg [63:0] read_samples [0:63];
reg [6:0] read_sample_pos=0,read_block_count=0;
reg [1:0] cap_encoding=0;
reg [63:0] rle_values [0:63];
reg [31:0] rle_counts [0:63];
reg [63:0] rle_run_value=0;
reg [31:0] rle_run_length=0;
reg [6:0] rle_scan_pos=0,rle_run_count=0,rle_encoded_runs=0;
reg [31:0] stream_samples [0:335];
reg [8:0] stream_fill=0;
reg [8:0] stream_block_count=0;
reg [63:0] stream_next_offset=0,stream_block_offset=0;
reg [31:0] stream_packet_sequence=0;
reg [31:0] stream_build_sequence=0;
reg [31:0] stream_session=0,stream_dest_ip=0;
reg [15:0] stream_dest_port=0;
reg stream_block_ready=0,tx_is_stream=0,stream_more=0;
reg stream_draining=0;
reg [1:0] stream_full_ready=0;
reg stream_write_buffer=0,stream_send_buffer=0;
reg tx_stream_buffer=0,tx_from_stream_mem=0;
(* ram_style = "block" *) reg [7:0] stream_packet_mem0 [0:2047];
(* ram_style = "block" *) reg [7:0] stream_packet_mem1 [0:2047];

localparam [2:0] SB_IDLE=0, SB_HEADER=1, SB_WAIT=2,
                 SB_DATA=3, SB_PATCH=4;
reg [2:0] stream_builder_state=SB_IDLE;
assign debug_stream_builder_state = stream_builder_state;
assign debug_stream_full_ready = stream_full_ready;
assign debug_stream_block_ready = stream_block_ready;
reg [5:0] stream_header_index=0;
reg [1:0] stream_byte_index=0,stream_crc_patch_index=0;
reg [31:0] stream_builder_crc=32'hffffffff;
reg [31:0] stream_builder_sample=0,stream_final_crc=0;
reg last_valid=0,duplicate_request=0;
reg [31:0] last_source_ip=0,last_session=0,last_sequence=0;
reg [15:0] last_source_port=0,last_command=0;
reg capture_pending=0,capture_seen_active=0;
wire [31:0] reported_status = status_flags |
                              ((cap_armed||capture_pending||stream_active||
                                stream_draining) ?
                               32'h8 : 0) |
                              ((cap_done&&!capture_pending) ? 32'h10 : 0);
integer k;

function [31:0] crc32_byte;
    input [31:0] old_crc;
    input [7:0] data;
    reg [31:0] c;
    integer i;
    begin
        c = old_crc ^ data;
        for (i=0; i<8; i=i+1)
            c = c[0] ? ((c >> 1) ^ 32'hedb88320) : (c >> 1);
        crc32_byte = c;
    end
endfunction
function supported_rate;
    input [31:0] rate;
    begin
        case(rate)
          32'd1000000,32'd2000000,32'd4000000,32'd5000000,
          32'd10000000,32'd20000000,32'd25000000,32'd40000000,
          32'd50000000,32'd100000000,32'd200000000:supported_rate=1'b1;
          default:supported_rate=1'b0;
        endcase
    end
endfunction

function [15:0] mem_be16;
    input integer base;
    begin mem_be16 = {rx_mem[base],rx_mem[base+1]}; end
endfunction
function [31:0] mem_be32;
    input integer base;
    begin mem_be32 = {rx_mem[base],rx_mem[base+1],rx_mem[base+2],rx_mem[base+3]}; end
endfunction
function [63:0] mem_be64;
    input integer base;
    begin mem_be64 = {
        rx_mem[base],rx_mem[base+1],rx_mem[base+2],rx_mem[base+3],
        rx_mem[base+4],rx_mem[base+5],rx_mem[base+6],rx_mem[base+7]
    }; end
endfunction

// INFO payload, 32 bytes:
// model, protocol, firmware, channels, PWM channels, reserved, clock,
// BRAM words, DDR bytes, capability flags.
function [7:0] info_byte;
    input [5:0] n;
    begin
        case (n)
         0:info_byte=8'h41; 1:info_byte=8'h37; 2:info_byte=8'h4c; 3:info_byte=8'h41;
         4:info_byte=0; 5:info_byte=1;
         6:info_byte=FIRMWARE_VERSION[15:8];
         7:info_byte=FIRMWARE_VERSION[7:0];
         8:info_byte=CHANNELS; 9:info_byte=PWM_CHANNELS;
         10:info_byte=0; 11:info_byte=0;
         12:info_byte=CLOCK_HZ[31:24]; 13:info_byte=CLOCK_HZ[23:16];
         14:info_byte=CLOCK_HZ[15:8]; 15:info_byte=CLOCK_HZ[7:0];
         16:info_byte=BRAM_WORDS[31:24]; 17:info_byte=BRAM_WORDS[23:16];
         18:info_byte=BRAM_WORDS[15:8]; 19:info_byte=BRAM_WORDS[7:0];
         20:info_byte=DDR_BYTES[63:56]; 21:info_byte=DDR_BYTES[55:48];
         22:info_byte=DDR_BYTES[47:40]; 23:info_byte=DDR_BYTES[39:32];
         24:info_byte=DDR_BYTES[31:24]; 25:info_byte=DDR_BYTES[23:16];
         26:info_byte=DDR_BYTES[15:8]; 27:info_byte=DDR_BYTES[7:0];
         28:info_byte=CAPABILITIES[31:24];29:info_byte=CAPABILITIES[23:16];
         30:info_byte=CAPABILITIES[15:8];31:info_byte=CAPABILITIES[7:0];
         default:info_byte=0;
        endcase
    end
endfunction

function [7:0] response_byte;
    input [10:0] n;
    reg [31:0] period_value, high_value;
    reg [63:0] sample_value;
    reg [63:0] run_value;
    reg [31:0] run_length;
    begin
        period_value = pwm_period[selected_pwm];
        high_value = pwm_high[selected_pwm];
        case (n)
          0:response_byte=8'h41; 1:response_byte=8'h37;
          2:response_byte=8'h4c; 3:response_byte=8'h41;
          4:response_byte=8'h01; 5:response_byte=8'h02;
          6:response_byte=8'h00; 7:response_byte=(response_status!=0)?8'h02:8'h00;
          8:response_byte=session[31:24]; 9:response_byte=session[23:16];
         10:response_byte=session[15:8];  11:response_byte=session[7:0];
         12:response_byte=sequence[31:24];13:response_byte=sequence[23:16];
         14:response_byte=sequence[15:8]; 15:response_byte=sequence[7:0];
         16:response_byte=command[15:8];  17:response_byte=command[7:0];
         18:response_byte=response_status[15:8];19:response_byte=response_status[7:0];
         20:response_byte=0; 21:response_byte=0;
         22:response_byte=response_payload_len[15:8];
         23:response_byte=response_payload_len[7:0];
         24:response_byte=response_crc[31:24];25:response_byte=response_crc[23:16];
         26:response_byte=response_crc[15:8]; 27:response_byte=response_crc[7:0];
         28,29,30,31:response_byte=0;
         default: begin
             if (command==16'd1 || command==16'd2)
                 response_byte=info_byte(n-32);
             else if (command==16'd3) begin
                 case (n-32)
                   0:response_byte=reported_status[31:24];
                   1:response_byte=reported_status[23:16];
                   2:response_byte=reported_status[15:8];
                   3:response_byte=reported_status[7:0];
                   7:response_byte={{(8-PWM_CHANNELS){1'b0}},pwm_enable_reg};
                   8:response_byte=capture_id[31:24];9:response_byte=capture_id[23:16];
                  10:response_byte=capture_id[15:8];11:response_byte=capture_id[7:0];
                  12:response_byte=cap_sample_count[31:24];13:response_byte=cap_sample_count[23:16];
                  14:response_byte=cap_sample_count[15:8];15:response_byte=cap_sample_count[7:0];
                   default:response_byte=0;
                 endcase
             end else if (command==16'd17) begin
                 case (n-32)
                   0:response_byte=selected_pwm;
                   1:response_byte={7'b0,pwm_enable_reg[selected_pwm]};
                   2,3:response_byte=0;
                   4:response_byte=period_value[31:24]; 5:response_byte=period_value[23:16];
                   6:response_byte=period_value[15:8];  7:response_byte=period_value[7:0];
                   8:response_byte=high_value[31:24];   9:response_byte=high_value[23:16];
                  10:response_byte=high_value[15:8];   11:response_byte=high_value[7:0];
                   default:response_byte=0;
                 endcase
             end else if (command==16'd33 || command==16'd40) begin
                 case (n-32)
                   0:response_byte=capture_id[31:24];1:response_byte=capture_id[23:16];
                   2:response_byte=capture_id[15:8];3:response_byte=capture_id[7:0];
                   default:response_byte=0;
                 endcase
             end else if (command==16'd34 || command==16'd35) begin
                 sample_value=cap_encoding==2 ?
                     (n>=64 ? read_samples[(n-64)>>3] : 64'd0) :
                     (n>=60 ? read_samples[(n-60)>>2] : 64'd0);
                 run_value=n>=60 ? rle_values[(n-60)>>3] : 64'd0;
                 run_length=n>=60 ? rle_counts[(n-60)>>3] : 32'd0;
                 if(cap_encoding==2)case (n-32)
                   0:response_byte=capture_id[31:24];1:response_byte=capture_id[23:16];
                   2:response_byte=capture_id[15:8];3:response_byte=capture_id[7:0];
                   4:response_byte=read_offset[63:56];5:response_byte=read_offset[55:48];
                   6:response_byte=read_offset[47:40];7:response_byte=read_offset[39:32];
                   8:response_byte=read_offset[31:24];9:response_byte=read_offset[23:16];
                  10:response_byte=read_offset[15:8];11:response_byte=read_offset[7:0];
                  12:response_byte=cap_sample_rate[31:24];13:response_byte=cap_sample_rate[23:16];
                  14:response_byte=cap_sample_rate[15:8];15:response_byte=cap_sample_rate[7:0];
                  16:response_byte=cap_channel_mask[63:56];
                  17:response_byte=cap_channel_mask[55:48];
                  18:response_byte=cap_channel_mask[47:40];
                  19:response_byte=cap_channel_mask[39:32];
                  20:response_byte=cap_channel_mask[31:24];
                  21:response_byte=cap_channel_mask[23:16];
                  22:response_byte=cap_channel_mask[15:8];
                  23:response_byte=cap_channel_mask[7:0];
                  24:response_byte=8'd2;
                  25,26,27:response_byte=0;
                  28,29,30:response_byte=0;
                  31:response_byte={1'b0,read_block_count};
                  default:case((n-64)&7)
                    0:response_byte=sample_value[7:0];
                    1:response_byte=sample_value[15:8];
                    2:response_byte=sample_value[23:16];
                    3:response_byte=sample_value[31:24];
                    4:response_byte=sample_value[39:32];
                    5:response_byte=sample_value[47:40];
                    6:response_byte=sample_value[55:48];
                    default:response_byte=sample_value[63:56];
                  endcase
                 endcase else case (n-32)
                   0:response_byte=capture_id[31:24];1:response_byte=capture_id[23:16];
                   2:response_byte=capture_id[15:8];3:response_byte=capture_id[7:0];
                   4:response_byte=read_offset[63:56];5:response_byte=read_offset[55:48];
                   6:response_byte=read_offset[47:40];7:response_byte=read_offset[39:32];
                   8:response_byte=read_offset[31:24];9:response_byte=read_offset[23:16];
                  10:response_byte=read_offset[15:8];11:response_byte=read_offset[7:0];
                  12:response_byte=cap_sample_rate[31:24];13:response_byte=cap_sample_rate[23:16];
                  14:response_byte=cap_sample_rate[15:8];15:response_byte=cap_sample_rate[7:0];
                  16:response_byte=cap_channel_mask[31:24];17:response_byte=cap_channel_mask[23:16];
                  18:response_byte=cap_channel_mask[15:8];19:response_byte=cap_channel_mask[7:0];
                  20:response_byte={6'd0,cap_encoding};
                  21,22,23:response_byte=0;
                  24,25,26:response_byte=0;
                  27:response_byte={1'b0,read_block_count};
                  default:if(!cap_encoding)begin
                    case((n-60)&3)
                      0:response_byte=sample_value[7:0];
                      1:response_byte=sample_value[15:8];
                      2:response_byte=sample_value[23:16];
                      default:response_byte=sample_value[31:24];
	         endcase
                  end else begin
                    case((n-60)&7)
                      0:response_byte=run_value[7:0];
                      1:response_byte=run_value[15:8];
                      2:response_byte=run_value[23:16];
                      3:response_byte=run_value[31:24];
                      4:response_byte=run_length[7:0];
                      5:response_byte=run_length[15:8];
                      6:response_byte=run_length[23:16];
                      default:response_byte=run_length[31:24];
                    endcase
                  end
                 endcase
             end else response_byte=0;
         end
        endcase
    end
endfunction

function [7:0] stream_byte;
    input [10:0] n;
    reg [31:0] sample_value;
    begin
        sample_value=n>=60 ? stream_samples[(n-60)>>2] : 32'd0;
        case(n)
          0:stream_byte=8'h41;1:stream_byte=8'h37;
          2:stream_byte=8'h4c;3:stream_byte=8'h41;
          4:stream_byte=8'h01;5:stream_byte=8'h04;
          6:stream_byte=8'h00;7:stream_byte=stream_more ? 8'h04 : 8'h00;
          8:stream_byte=stream_session[31:24];
          9:stream_byte=stream_session[23:16];
         10:stream_byte=stream_session[15:8];
         11:stream_byte=stream_session[7:0];
         12:stream_byte=stream_packet_sequence[31:24];
         13:stream_byte=stream_packet_sequence[23:16];
         14:stream_byte=stream_packet_sequence[15:8];
         15:stream_byte=stream_packet_sequence[7:0];
         16:stream_byte=0;17:stream_byte=8'd40;
         18,19:stream_byte=0;
         20:stream_byte=0;21:stream_byte=0;
         22:stream_byte=response_payload_len[15:8];
         23:stream_byte=response_payload_len[7:0];
         24:stream_byte=response_crc[31:24];
         25:stream_byte=response_crc[23:16];
         26:stream_byte=response_crc[15:8];
         27:stream_byte=response_crc[7:0];
         28,29,30,31:stream_byte=0;
         32:stream_byte=capture_id[31:24];33:stream_byte=capture_id[23:16];
         34:stream_byte=capture_id[15:8];35:stream_byte=capture_id[7:0];
         36:stream_byte=stream_block_offset[63:56];
         37:stream_byte=stream_block_offset[55:48];
         38:stream_byte=stream_block_offset[47:40];
         39:stream_byte=stream_block_offset[39:32];
         40:stream_byte=stream_block_offset[31:24];
         41:stream_byte=stream_block_offset[23:16];
         42:stream_byte=stream_block_offset[15:8];
         43:stream_byte=stream_block_offset[7:0];
         44:stream_byte=cap_sample_rate[31:24];
         45:stream_byte=cap_sample_rate[23:16];
         46:stream_byte=cap_sample_rate[15:8];
         47:stream_byte=cap_sample_rate[7:0];
         48:stream_byte=cap_channel_mask[31:24];
         49:stream_byte=cap_channel_mask[23:16];
         50:stream_byte=cap_channel_mask[15:8];
         51:stream_byte=cap_channel_mask[7:0];
         52,53,54,55:stream_byte=0;
         56,57:stream_byte=0;
         58:stream_byte={7'd0,stream_block_count[8]};
         59:stream_byte=stream_block_count[7:0];
         default:case((n-60)&3)
           0:stream_byte=sample_value[7:0];
           1:stream_byte=sample_value[15:8];
           2:stream_byte=sample_value[23:16];
           default:stream_byte=sample_value[31:24];
         endcase
        endcase
    end
endfunction

// A full Stream block has fixed 336-sample metadata.  It is constructed and
// checksummed while samples arrive, in a buffer independent of the control
// response path.  This lets the other ping-pong buffer transmit concurrently.
function [7:0] stream_header_byte;
    input [5:0] n;
    begin
        case(n)
          0:stream_header_byte=8'h41;1:stream_header_byte=8'h37;
          2:stream_header_byte=8'h4c;3:stream_header_byte=8'h41;
          4:stream_header_byte=8'h01;5:stream_header_byte=8'h04;
          6:stream_header_byte=0;7:stream_header_byte=8'h04;
          8:stream_header_byte=stream_session[31:24];
          9:stream_header_byte=stream_session[23:16];
         10:stream_header_byte=stream_session[15:8];
         11:stream_header_byte=stream_session[7:0];
         12:stream_header_byte=stream_build_sequence[31:24];
         13:stream_header_byte=stream_build_sequence[23:16];
         14:stream_header_byte=stream_build_sequence[15:8];
         15:stream_header_byte=stream_build_sequence[7:0];
         16:stream_header_byte=0;17:stream_header_byte=8'd40;
         18,19,20,21:stream_header_byte=0;
         22:stream_header_byte=8'h05;23:stream_header_byte=8'h5c;
         24,25,26,27,28,29,30,31:stream_header_byte=0;
         32:stream_header_byte=capture_id[31:24];
         33:stream_header_byte=capture_id[23:16];
         34:stream_header_byte=capture_id[15:8];
         35:stream_header_byte=capture_id[7:0];
         36:stream_header_byte=stream_block_offset[63:56];
         37:stream_header_byte=stream_block_offset[55:48];
         38:stream_header_byte=stream_block_offset[47:40];
         39:stream_header_byte=stream_block_offset[39:32];
         40:stream_header_byte=stream_block_offset[31:24];
         41:stream_header_byte=stream_block_offset[23:16];
         42:stream_header_byte=stream_block_offset[15:8];
         43:stream_header_byte=stream_block_offset[7:0];
         44:stream_header_byte=cap_sample_rate[31:24];
         45:stream_header_byte=cap_sample_rate[23:16];
         46:stream_header_byte=cap_sample_rate[15:8];
         47:stream_header_byte=cap_sample_rate[7:0];
         48:stream_header_byte=cap_channel_mask[31:24];
         49:stream_header_byte=cap_channel_mask[23:16];
         50:stream_header_byte=cap_channel_mask[15:8];
         51:stream_header_byte=cap_channel_mask[7:0];
         52,53,54,55,56,57:stream_header_byte=0;
         58:stream_header_byte=1;59:stream_header_byte=8'h50;
         default:stream_header_byte=0;
        endcase
    end
endfunction

function [7:0] packet_byte;
    input [10:0] n;
    begin packet_byte=tx_is_stream ? stream_byte(n) : response_byte(n); end
endfunction

wire [31:0] rx_crc_next = crc32_byte(request_crc,
    (rx_index>=24 && rx_index<=27) ? 8'h00 : rx_data);
wire [31:0] response_crc_next = crc32_byte(crc_work,crc_byte);
wire [10:0] response_total = 11'd32 + response_payload_len[10:0];
wire tx_packet_we = state==S_CRC_WRITE || state==S_PATCH_CRC;
wire [10:0] tx_packet_write_addr = state==S_CRC_WRITE ? crc_index :
                                   11'd24+crc_patch_index;
wire [7:0] tx_packet_write_data =
    state==S_CRC_WRITE ? crc_byte :
    crc_patch_index==0 ? response_crc[31:24] :
    crc_patch_index==1 ? response_crc[23:16] :
    crc_patch_index==2 ? response_crc[15:8] : response_crc[7:0];
wire tx_packet_re = (state==S_HDR && tx_hdr_ready) ||
                    (state==S_TX && tx_ready && !tx_last_reg);
wire [10:0] tx_packet_read_addr = state==S_HDR ? 11'd0 :
                                  tx_index+1'b1;
wire stream_builder_we = stream_builder_state==SB_HEADER ||
                         stream_builder_state==SB_DATA ||
                         stream_builder_state==SB_PATCH;
wire [10:0] stream_builder_write_addr =
    stream_builder_state==SB_HEADER ? {5'd0,stream_header_index} :
    stream_builder_state==SB_DATA ?
      11'd60+{stream_fill,2'b00}+stream_byte_index :
      11'd24+stream_crc_patch_index;
wire [7:0] stream_sample_byte =
    stream_byte_index==0 ? stream_builder_sample[7:0] :
    stream_byte_index==1 ? stream_builder_sample[15:8] :
    stream_byte_index==2 ? stream_builder_sample[23:16] :
                           stream_builder_sample[31:24];
wire [7:0] stream_builder_write_data =
    stream_builder_state==SB_HEADER ? stream_header_byte(stream_header_index) :
    stream_builder_state==SB_DATA ? stream_sample_byte :
    stream_crc_patch_index==0 ? stream_final_crc[31:24] :
    stream_crc_patch_index==1 ? stream_final_crc[23:16] :
    stream_crc_patch_index==2 ? stream_final_crc[15:8] :
                                stream_final_crc[7:0];
wire [31:0] stream_builder_crc_next =
    crc32_byte(stream_builder_crc,stream_builder_write_data);

assign rx_hdr_ready = state==S_IDLE;
assign rx_ready = state==S_RX || state==S_DRAIN;
assign tx_hdr_valid = state==S_HDR;
assign tx_dest_ip = tx_is_stream ? stream_dest_ip : source_ip;
assign tx_dest_port = tx_is_stream ? stream_dest_port : source_port;
assign tx_source_port = 16'd47000;
assign tx_udp_length = 16'd8 + 16'd32 + response_payload_len;
assign tx_data = tx_data_reg;
assign tx_valid = state==S_TX;
assign tx_last = tx_last_reg;
assign pwm_enable = pwm_enable_reg;
genvar pwm_index;
generate for(pwm_index=0;pwm_index<PWM_CHANNELS;pwm_index=pwm_index+1) begin:pwm_cfg
    assign pwm_periods[pwm_index*32 +: 32]=pwm_period[pwm_index];
    assign pwm_highs[pwm_index*32 +: 32]=pwm_high[pwm_index];
end endgenerate
assign stream_ready=(stream_active||stream_draining) &&
                    stream_builder_state==SB_WAIT;

// Keep the packet store to one synchronous write port so Vivado maps it to
// block RAM instead of thousands of address-decoded flip-flops.
always @(posedge clk)
    if (tx_packet_we)
        tx_packet_mem[tx_packet_write_addr] <= tx_packet_write_data;

always @(posedge clk) begin
    if (stream_builder_we && !stream_write_buffer)
        stream_packet_mem0[stream_builder_write_addr] <=
            stream_builder_write_data;
    if (stream_builder_we && stream_write_buffer)
        stream_packet_mem1[stream_builder_write_addr] <=
            stream_builder_write_data;
end

always @(posedge clk)
    if (tx_packet_re) begin
        if (!tx_from_stream_mem)
            tx_data_reg <= tx_packet_mem[tx_packet_read_addr];
        else if (!tx_stream_buffer)
            tx_data_reg <= stream_packet_mem0[tx_packet_read_addr];
        else
            tx_data_reg <= stream_packet_mem1[tx_packet_read_addr];
    end

always @(posedge clk) begin
    stop_pulse <= 1'b0;
    pwm_strobe <= {PWM_CHANNELS{1'b0}};
    cap_arm_pulse <= 1'b0;
    cap_read_req <= 1'b0;
    stream_start_pulse<=1'b0;
    stream_stop_pulse<=1'b0;
    case(stream_builder_state)
      SB_IDLE: if((stream_active||stream_draining) &&
                  !stream_full_ready[stream_write_buffer])begin
          stream_block_offset<=stream_next_offset;
          stream_block_count<=336;
          stream_header_index<=0;
          stream_builder_crc<=32'hffffffff;
          stream_builder_state<=SB_HEADER;
      end
      SB_HEADER:begin
          stream_builder_crc<=stream_builder_crc_next;
          if(stream_header_index==59)
              stream_builder_state<=SB_WAIT;
          else stream_header_index<=stream_header_index+1'b1;
      end
      SB_WAIT:begin
          if(stream_valid&&stream_ready)begin
              stream_samples[stream_fill]<=stream_data;
              stream_builder_sample<=stream_data;
              stream_next_offset<=stream_next_offset+1'b1;
              stream_byte_index<=0;
              stream_builder_state<=SB_DATA;
          end else if(stream_draining&&!stream_source_running&&!stream_valid)begin
              stream_builder_state<=SB_IDLE;
              stream_draining<=0;
              // A zero-sample block terminates streams that stop exactly on a
              // 336-sample boundary.  Otherwise the final partial block is the
              // terminator.  In both cases MORE=0 lets the host prove it saw
              // the tail rather than merely timing out after the last data.
              stream_block_count<={1'b0,stream_fill};
              stream_packet_sequence<=stream_build_sequence;
              stream_build_sequence<=stream_build_sequence+1'b1;
              stream_more<=0;
              stream_fill<=0;
              stream_block_ready<=1;
          end
      end
      SB_DATA:begin
          stream_builder_crc<=stream_builder_crc_next;
          if(stream_byte_index==3)begin
              if(stream_fill==335)begin
                  stream_final_crc<=~stream_builder_crc_next;
                  stream_crc_patch_index<=0;
                  stream_builder_state<=SB_PATCH;
              end else begin
                  stream_fill<=stream_fill+1'b1;
                  stream_builder_state<=SB_WAIT;
              end
          end else stream_byte_index<=stream_byte_index+1'b1;
      end
      SB_PATCH:begin
          if(stream_crc_patch_index==3)begin
              stream_full_ready[stream_write_buffer]<=1;
              stream_write_buffer<=~stream_write_buffer;
              stream_build_sequence<=stream_build_sequence+1'b1;
              stream_fill<=0;
              stream_builder_state<=SB_IDLE;
          end else
              stream_crc_patch_index<=stream_crc_patch_index+1'b1;
      end
      default:stream_builder_state<=SB_IDLE;
    endcase
    if(capture_pending)begin
        if(cap_armed||!cap_done)capture_seen_active<=1'b1;
        if(capture_seen_active&&cap_done)capture_pending<=1'b0;
    end
    if (rst) begin
        state <= S_IDLE;
        pwm_enable_reg <= 0;
        cap_sample_rate <= CHANNELS==64 ? 32'd200000000 : 32'd100000000;
        cap_depth <= BRAM_WORDS;
        cap_channel_mask <= CHANNELS==64 ?
                            64'hffffffffffffffff : 64'h00000000ffffffff;
        cap_trigger_value <= 0;
        cap_trigger_mask <= 0;
        cap_trigger_mode <= 0;
        cap_pretrigger_percent <= 50;
        capture_id <= 0;
        capture_pending <= 0;
        capture_seen_active <= 0;
        read_sample_pos <= 0;
        read_block_count <= 0;
        cap_encoding <= 0;
        rle_scan_pos<=0;rle_run_count<=0;rle_encoded_runs<=0;
        rle_run_value<=0;rle_run_length<=0;
        stream_fill<=0;stream_block_count<=0;stream_next_offset<=0;
        stream_block_offset<=0;stream_packet_sequence<=0;
        stream_build_sequence<=0;
        stream_block_ready<=0;stream_active<=0;tx_is_stream<=0;
        stream_full_ready<=0;stream_write_buffer<=0;stream_send_buffer<=0;
        tx_stream_buffer<=0;tx_from_stream_mem<=0;
        stream_builder_state<=SB_IDLE;stream_header_index<=0;
        stream_byte_index<=0;stream_crc_patch_index<=0;
        stream_builder_crc<=32'hffffffff;
        stream_builder_sample<=0;stream_final_crc<=0;
        stream_draining<=0;
        stream_more<=0;stream_start_pulse<=0;stream_stop_pulse<=0;
        stream_session<=0;stream_dest_ip<=0;stream_dest_port<=0;
        last_valid <= 0;
        duplicate_request <= 0;
        request_crc <= 32'hffffffff;
        crc_byte <= 0;
        for (k=0;k<PWM_CHANNELS;k=k+1) begin
            pwm_period[k]<=32'd125;
            pwm_high[k]<=32'd62;
        end
    end else case (state)
      S_IDLE: if (rx_hdr_valid && rx_hdr_ready) begin
          source_ip <= rx_source_ip;
          source_port <= rx_source_port;
          expected_bytes <= rx_udp_length-8;
          rx_index <= 0;
          request_crc <= 32'hffffffff;
          state <= (rx_dest_port==16'd47000 && rx_udp_length>=16'd40 &&
                    rx_udp_length<=16'd80) ? S_RX :
                    (rx_udp_length==16'd8 ? S_DROP : S_DRAIN);
      end else if(stream_full_ready[stream_send_buffer])begin
          tx_is_stream<=1;
          tx_from_stream_mem<=1;
          tx_stream_buffer<=stream_send_buffer;
          response_status<=0;
          response_payload_len<=16'd1372;
          state<=S_HDR;
      end else if(stream_block_ready)begin
          tx_is_stream<=1;
          tx_from_stream_mem<=0;
          stream_more<=stream_active||stream_draining;
          response_status<=0;
          response_payload_len<=16'd28+
                                ({7'd0,stream_block_count}<<2);
          crc_index<=0;crc_work<=32'hffffffff;response_crc<=0;
          state<=S_CRC;
      end
      S_RX: if (rx_valid && rx_ready) begin
          if (rx_index<80) rx_mem[rx_index] <= rx_data;
          request_crc <= rx_crc_next;
          if (rx_last) state <= rx_user ? S_DROP : S_CHECK;
          else if (rx_index==79) state <= S_DROP;
          else rx_index <= rx_index+1'b1;
      end
      S_CHECK: begin
          if (rx_index+1 != expected_bytes ||
              rx_mem[0]!=8'h41 || rx_mem[1]!=8'h37 ||
              rx_mem[2]!=8'h4c || rx_mem[3]!=8'h41 ||
              rx_mem[4]!=8'h01 || rx_mem[5]!=8'h01 ||
              (mem_be16(6)&16'hfffe)!=0 || mem_be16(18)!=0 ||
              mem_be32(28)!=0 ||
              mem_be32(20)+32 != expected_bytes ||
              mem_be32(24) != ~request_crc)
              state <= S_DROP;
          else begin
              session <= mem_be32(8);
              sequence <= mem_be32(12);
              command <= mem_be16(16);
              duplicate_request <= last_valid &&
                  source_ip==last_source_ip && source_port==last_source_port &&
                  mem_be32(8)==last_session && mem_be32(12)==last_sequence &&
                  mem_be16(16)==last_command;
              if (!(last_valid && source_ip==last_source_ip &&
                    source_port==last_source_port &&
                    mem_be32(8)==last_session && mem_be32(12)==last_sequence &&
                    mem_be16(16)==last_command)) begin
                  last_valid<=1'b1;last_source_ip<=source_ip;
                  last_source_port<=source_port;last_session<=mem_be32(8);
                  last_sequence<=mem_be32(12);last_command<=mem_be16(16);
              end
              response_status <= 0;
              response_payload_len <= 0;
              state <= S_APPLY;
          end
      end
      S_APPLY: begin
          // Most commands can start response CRC generation immediately.
          // CAPTURE_READ overrides this transition and waits for the capture
          // backend, avoiding the stale BRAM/DDR word race.
          state <= S_CRC;
          case (command)
            16'd1,16'd2: response_payload_len <= 32;
            16'd3: response_payload_len <= 32;
            16'd4: if(!duplicate_request)begin
                stop_pulse<=1'b1;
                if(stream_active)begin
                    stream_active<=0;stream_draining<=1;
                    stream_stop_pulse<=1;
                end
            end
            16'd16: begin
                if (mem_be32(20)!=12 || rx_mem[34]!=0 || rx_mem[35]!=0 ||
                    rx_mem[32]>=PWM_CHANNELS || rx_mem[33]>1 ||
                    mem_be32(36)==0 ||
                    mem_be32(40)>mem_be32(36))
                    response_status <= 16'd2;
                else if(!duplicate_request)begin
                    selected_pwm <= rx_mem[32][PWM_INDEX_WIDTH-1:0];
                    pwm_strobe[rx_mem[32][PWM_INDEX_WIDTH-1:0]] <= 1'b1;
                    pwm_enable_reg[rx_mem[32][PWM_INDEX_WIDTH-1:0]] <= rx_mem[33];
                    pwm_period[rx_mem[32][PWM_INDEX_WIDTH-1:0]] <= mem_be32(36);
                    pwm_high[rx_mem[32][PWM_INDEX_WIDTH-1:0]] <= mem_be32(40);
                end
            end
            16'd17: begin
                if (mem_be32(20)!=1 || rx_mem[32]>=PWM_CHANNELS)
                    response_status<=16'd2;
                else begin
                    selected_pwm<=rx_mem[32][PWM_INDEX_WIDTH-1:0];
                    response_payload_len<=12;
                end
            end
	            16'd32: begin
                if (mem_be32(20)!=24 || !supported_rate(mem_be32(32)) ||
                    mem_be32(36)==0 || mem_be32(36)>MAX_CAPTURE_DEPTH ||
                    (mem_be32(36)&(CAPTURE_ALIGNMENT-1))!=0 ||
                    rx_mem[52]>6 || rx_mem[53]>100 ||
                    rx_mem[54]>1 || rx_mem[55]!=0)
                    response_status<=16'd2;
                else if(!duplicate_request)begin
                    cap_sample_rate<=mem_be32(32);
                    cap_depth<=mem_be32(36);
	                    cap_channel_mask<={32'd0,mem_be32(40)};
	                    cap_trigger_value<={32'd0,mem_be32(44)};
	                    cap_trigger_mask<={32'd0,mem_be32(48)};
                    cap_trigger_mode<=rx_mem[52][2:0];
                    cap_pretrigger_percent<=rx_mem[53];
	                    cap_encoding<=rx_mem[54][0];
	                end
	            end
	            16'd36: begin
	                if (CHANNELS!=64 || mem_be32(20)!=36 ||
	                    !supported_rate(mem_be32(32)) ||
	                    mem_be32(36)==0 || mem_be32(36)>MAX_CAPTURE_DEPTH ||
	                    (mem_be32(36)&(CAPTURE_ALIGNMENT-1))!=0 ||
	                    rx_mem[64]>6 || rx_mem[65]>100 ||
	                    rx_mem[66]!=2 || rx_mem[67]!=0)
	                    response_status<=16'd2;
	                else if(!duplicate_request)begin
	                    cap_sample_rate<=mem_be32(32);
	                    cap_depth<=mem_be32(36);
	                    cap_channel_mask<=mem_be64(40);
	                    cap_trigger_value<=mem_be64(48);
	                    cap_trigger_mask<=mem_be64(56);
	                    cap_trigger_mode<=rx_mem[64][2:0];
	                    cap_pretrigger_percent<=rx_mem[65];
	                    cap_encoding<=2;
	                end
	            end
            16'd33: begin
                if (mem_be32(20)!=0) response_status<=16'd2;
                else begin
                    if(!duplicate_request)begin
                    capture_id<=capture_id+1'b1;
                    cap_arm_pulse<=1'b1;
                    capture_pending<=1'b1;
                    capture_seen_active<=1'b0;
                    end
                    response_payload_len<=4;
                end
            end
            16'd34,16'd35: begin
                if (mem_be32(20)!=12 || mem_be32(32)!=capture_id ||
                    mem_be32(36)!=0 || mem_be32(40)>=cap_sample_count ||
                    !cap_done)
                    response_status<=16'd2;
                else begin
                    read_offset<={mem_be32(36),mem_be32(40)};
                    cap_read_index<=mem_be32(40);
                    cap_read_req<=1'b1;
                    read_sample_pos<=0;
                    read_block_count<=
                        cap_sample_count-mem_be32(40)>64 ? 7'd64 :
                        cap_sample_count-mem_be32(40);
                    state<=S_WAIT_READ;
                end
            end
            16'd40: begin
                if(mem_be32(20)!=0 || cap_sample_rate>32'd20000000 ||
	                   cap_encoding!=0 || cap_channel_mask[63:32]!=0 ||
                   ((stream_active||stream_draining)&&!duplicate_request))
                    response_status<=16'd2;
                else begin
                    if(!duplicate_request)begin
                        capture_id<=capture_id+1'b1;
                        stream_active<=1;
                        stream_start_pulse<=1;
                        stream_fill<=0;stream_block_count<=0;
                        stream_block_ready<=0;stream_next_offset<=0;
                        stream_block_offset<=0;stream_packet_sequence<=0;
                        stream_build_sequence<=0;
                        stream_full_ready<=0;
                        stream_write_buffer<=0;stream_send_buffer<=0;
                        stream_builder_state<=SB_IDLE;
                        stream_draining<=0;
                        stream_session<=session;
                        stream_dest_ip<=source_ip;
                        stream_dest_port<=source_port;
                    end
                    response_payload_len<=4;
                end
            end
            16'd41: begin
                if(mem_be32(20)!=0)response_status<=16'd2;
                else if(!duplicate_request)begin
                    stream_active<=0;stream_draining<=1;
                    stream_stop_pulse<=1;
                end
            end
            default: response_status <= 16'd1;
          endcase
          crc_index <= 0;
          crc_work <= 32'hffffffff;
          response_crc <= 0;
      end
      S_WAIT_READ: if(cap_read_valid)begin
          read_samples[read_sample_pos]<=cap_read_data;
          if(read_sample_pos+1>=read_block_count)begin
	              if(cap_encoding==1)begin
                  rle_scan_pos<=0;rle_run_count<=0;
                  rle_run_length<=0;state<=S_RLE;
	              end else begin
	                  response_payload_len<=cap_encoding==2 ?
	                      16'd32+({9'd0,read_block_count}<<3) :
	                      16'd28+({9'd0,read_block_count}<<2);
                  crc_index<=0;
                  crc_work<=32'hffffffff;
                  response_crc<=0;
                  state<=S_CRC;
              end
          end else begin
              read_sample_pos<=read_sample_pos+1'b1;
              cap_read_index<=cap_read_index+1'b1;
              cap_read_req<=1'b1;
          end
      end
      S_RLE:begin
          if(rle_run_length==0)begin
              rle_run_value<=read_samples[0];
              rle_run_length<=1;
              rle_scan_pos<=1;
          end else if(rle_scan_pos<read_block_count)begin
              if(read_samples[rle_scan_pos]==rle_run_value &&
                 rle_run_length!=32'hffffffff)
                  rle_run_length<=rle_run_length+1'b1;
              else begin
                  rle_values[rle_run_count]<=rle_run_value;
                  rle_counts[rle_run_count]<=rle_run_length;
                  rle_run_count<=rle_run_count+1'b1;
                  rle_run_value<=read_samples[rle_scan_pos];
                  rle_run_length<=1;
              end
              rle_scan_pos<=rle_scan_pos+1'b1;
          end else begin
              rle_values[rle_run_count]<=rle_run_value;
              rle_counts[rle_run_count]<=rle_run_length;
              rle_encoded_runs<=rle_run_count+1'b1;
              response_payload_len<=16'd28+
                                    ({9'd0,rle_run_count+1'b1}<<3);
              crc_index<=0;crc_work<=32'hffffffff;response_crc<=0;
              state<=S_CRC;
          end
      end
      S_CRC: begin
          crc_byte <= (crc_index>=24 && crc_index<=27) ?
                      8'h00 : packet_byte(crc_index);
          state <= S_CRC_WRITE;
      end
      S_CRC_WRITE: begin
          crc_work <= response_crc_next;
          if (crc_index==response_total-1) begin
              response_crc <= ~response_crc_next;
              crc_patch_index <= 0;
              state <= S_PATCH_CRC;
          end else begin
              crc_index <= crc_index+1'b1;
              state <= S_CRC;
          end
      end
      S_PATCH_CRC: begin
          if (crc_patch_index==3) state <= S_HDR;
          else crc_patch_index <= crc_patch_index+1'b1;
      end
      S_HDR: if (tx_hdr_ready) begin
          tx_index<=0;
          tx_last_reg<=(response_total==1);state<=S_TX;
      end
      S_TX: if (tx_valid && tx_ready) begin
          if (tx_last) begin
              state<=S_IDLE;
              if(tx_is_stream)begin
                  tx_is_stream<=0;
                  if(tx_from_stream_mem)begin
                      stream_full_ready[tx_stream_buffer]<=0;
                      stream_send_buffer<=~stream_send_buffer;
                  end else stream_block_ready<=0;
                  tx_from_stream_mem<=0;
              end
          end
          else begin
              tx_index<=tx_index+1'b1;
              tx_last_reg<=(tx_index+1'b1==response_total-1);
          end
      end
      S_DROP: state <= S_IDLE;
      S_DRAIN: if (rx_valid && rx_ready && rx_last) state <= S_IDLE;
      default: state <= S_IDLE;
    endcase
end
endmodule
`default_nettype wire
