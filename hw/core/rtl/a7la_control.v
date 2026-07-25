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
    parameter [31:0] CAPTURE_ALIGNMENT = 1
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

    output wire [3:0]  pwm_enable,
    output wire [127:0] pwm_periods,
    output wire [127:0] pwm_highs,
    output reg  [3:0]  pwm_strobe,
    input  wire [31:0] status_flags,
    output reg  [31:0] cap_sample_rate,
    output reg  [31:0] cap_depth,
    output reg  [31:0] cap_channel_mask,
    output reg  [31:0] cap_trigger_value,
    output reg  [31:0] cap_trigger_mask,
    output reg  [2:0]  cap_trigger_mode,
    output reg  [7:0]  cap_pretrigger_percent,
    output reg          cap_arm_pulse,
    output reg  [31:0] cap_read_index,
    output reg          cap_read_req,
    input  wire         cap_armed,
    input  wire         cap_triggered,
    input  wire         cap_done,
    input  wire [31:0]  cap_sample_count,
    input  wire [31:0]  cap_read_data,
    input  wire         cap_read_valid,
    output reg         stop_pulse
);

localparam [3:0] S_IDLE=0, S_RX=1, S_CHECK=2, S_APPLY=3,
                 S_CRC=4, S_HDR=5, S_TX=6, S_DROP=7, S_DRAIN=8,
                 S_WAIT_READ=9;
reg [3:0] state = S_IDLE;

reg [7:0] rx_mem [0:63];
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
reg [7:0] tx_data_reg=0;
reg tx_last_reg=0;

reg [3:0] pwm_enable_reg = 0;
reg [31:0] pwm_period [0:3];
reg [31:0] pwm_high [0:3];
reg [1:0] selected_pwm = 0;
reg [31:0] capture_id = 0;
reg [63:0] read_offset = 0;
reg [31:0] read_samples [0:63];
reg [6:0] read_sample_pos=0,read_block_count=0;
reg last_valid=0,duplicate_request=0;
reg [31:0] last_source_ip=0,last_session=0,last_sequence=0;
reg [15:0] last_source_port=0,last_command=0;
reg capture_pending=0,capture_seen_active=0;
wire [31:0] reported_status = status_flags |
                              ((cap_armed||capture_pending) ? 32'h8 : 0) |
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

// INFO payload, 32 bytes:
// model, protocol, firmware, channels, PWM channels, reserved, clock,
// BRAM words, DDR bytes, capability flags.
function [7:0] info_byte;
    input [5:0] n;
    begin
        case (n)
         0:info_byte=8'h41; 1:info_byte=8'h37; 2:info_byte=8'h4c; 3:info_byte=8'h41;
         4:info_byte=0; 5:info_byte=1; 6:info_byte=0; 7:info_byte=1;
         8:info_byte=32; 9:info_byte=4; 10:info_byte=0; 11:info_byte=0;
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
    reg [31:0] sample_value;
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
                   7:response_byte={4'b0,pwm_enable_reg};
                   8:response_byte=capture_id[31:24];9:response_byte=capture_id[23:16];
                  10:response_byte=capture_id[15:8];11:response_byte=capture_id[7:0];
                  12:response_byte=cap_sample_count[31:24];13:response_byte=cap_sample_count[23:16];
                  14:response_byte=cap_sample_count[15:8];15:response_byte=cap_sample_count[7:0];
                   default:response_byte=0;
                 endcase
             end else if (command==16'd17) begin
                 case (n-32)
                   0:response_byte={6'b0,selected_pwm};
                   1:response_byte={7'b0,pwm_enable_reg[selected_pwm]};
                   2,3:response_byte=0;
                   4:response_byte=period_value[31:24]; 5:response_byte=period_value[23:16];
                   6:response_byte=period_value[15:8];  7:response_byte=period_value[7:0];
                   8:response_byte=high_value[31:24];   9:response_byte=high_value[23:16];
                  10:response_byte=high_value[15:8];   11:response_byte=high_value[7:0];
                   default:response_byte=0;
                 endcase
             end else if (command==16'd33) begin
                 case (n-32)
                   0:response_byte=capture_id[31:24];1:response_byte=capture_id[23:16];
                   2:response_byte=capture_id[15:8];3:response_byte=capture_id[7:0];
                   default:response_byte=0;
                 endcase
             end else if (command==16'd34 || command==16'd35) begin
                 sample_value=n>=60 ? read_samples[(n-60)>>2] : 32'd0;
                 case (n-32)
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
                  20,21,22,23:response_byte=0; // raw32 plus alignment
                  24,25,26:response_byte=0;
                  27:response_byte={1'b0,read_block_count};
                  default:case((n-60)&3)
                    0:response_byte=sample_value[7:0];
                    1:response_byte=sample_value[15:8];
                    2:response_byte=sample_value[23:16];
                    default:response_byte=sample_value[31:24];
                  endcase
                 endcase
             end else response_byte=0;
         end
        endcase
    end
endfunction

wire [31:0] rx_crc_next = crc32_byte(request_crc,
    (rx_index>=24 && rx_index<=27) ? 8'h00 : rx_data);
wire [31:0] response_crc_next = crc32_byte(crc_work,
    (crc_index>=24 && crc_index<=27) ? 8'h00 : response_byte(crc_index));
wire [10:0] response_total = 11'd32 + response_payload_len[10:0];

assign rx_hdr_ready = state==S_IDLE;
assign rx_ready = state==S_RX || state==S_DRAIN;
assign tx_hdr_valid = state==S_HDR;
assign tx_dest_ip = source_ip;
assign tx_dest_port = source_port;
assign tx_source_port = 16'd47000;
assign tx_udp_length = 16'd8 + 16'd32 + response_payload_len;
assign tx_data = tx_data_reg;
assign tx_valid = state==S_TX;
assign tx_last = tx_last_reg;
assign pwm_enable = pwm_enable_reg;
assign pwm_periods = {pwm_period[3],pwm_period[2],pwm_period[1],pwm_period[0]};
assign pwm_highs = {pwm_high[3],pwm_high[2],pwm_high[1],pwm_high[0]};

always @(posedge clk) begin
    stop_pulse <= 1'b0;
    pwm_strobe <= 4'b0000;
    cap_arm_pulse <= 1'b0;
    cap_read_req <= 1'b0;
    if(capture_pending)begin
        if(cap_armed||!cap_done)capture_seen_active<=1'b1;
        if(capture_seen_active&&cap_done)capture_pending<=1'b0;
    end
    if (rst) begin
        state <= S_IDLE;
        pwm_enable_reg <= 0;
        cap_sample_rate <= 32'd100000000;
        cap_depth <= BRAM_WORDS;
        cap_channel_mask <= 32'hffffffff;
        cap_trigger_value <= 0;
        cap_trigger_mask <= 0;
        cap_trigger_mode <= 0;
        cap_pretrigger_percent <= 50;
        capture_id <= 0;
        capture_pending <= 0;
        capture_seen_active <= 0;
        read_sample_pos <= 0;
        read_block_count <= 0;
        last_valid <= 0;
        duplicate_request <= 0;
        request_crc <= 32'hffffffff;
        for (k=0;k<4;k=k+1) begin pwm_period[k]<=32'd125; pwm_high[k]<=32'd62; end
    end else case (state)
      S_IDLE: if (rx_hdr_valid && rx_hdr_ready) begin
          source_ip <= rx_source_ip;
          source_port <= rx_source_port;
          expected_bytes <= rx_udp_length-8;
          rx_index <= 0;
          request_crc <= 32'hffffffff;
          state <= (rx_dest_port==16'd47000 && rx_udp_length>=16'd40 &&
                    rx_udp_length<=16'd72) ? S_RX :
                   (rx_udp_length==16'd8 ? S_DROP : S_DRAIN);
      end
      S_RX: if (rx_valid && rx_ready) begin
          if (rx_index<64) rx_mem[rx_index] <= rx_data;
          request_crc <= rx_crc_next;
          if (rx_last) state <= rx_user ? S_DROP : S_CHECK;
          else if (rx_index==63) state <= S_DROP;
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
            16'd4: if(!duplicate_request)stop_pulse <= 1'b1;
            16'd16: begin
                if (mem_be32(20)!=12 || rx_mem[34]!=0 || rx_mem[35]!=0 ||
                    rx_mem[32]>3 || rx_mem[33]>1 || mem_be32(36)==0 ||
                    mem_be32(40)>mem_be32(36))
                    response_status <= 16'd2;
                else if(!duplicate_request)begin
                    selected_pwm <= rx_mem[32][1:0];
                    pwm_strobe[rx_mem[32][1:0]] <= 1'b1;
                    pwm_enable_reg[rx_mem[32][1:0]] <= rx_mem[33];
                    pwm_period[rx_mem[32][1:0]] <= mem_be32(36);
                    pwm_high[rx_mem[32][1:0]] <= mem_be32(40);
                end
            end
            16'd17: begin
                if (mem_be32(20)!=1 || rx_mem[32]>3) response_status<=16'd2;
                else begin selected_pwm<=rx_mem[32][1:0]; response_payload_len<=12; end
            end
            16'd32: begin
                if (mem_be32(20)!=24 || !supported_rate(mem_be32(32)) ||
                    mem_be32(36)==0 || mem_be32(36)>MAX_CAPTURE_DEPTH ||
                    (mem_be32(36)&(CAPTURE_ALIGNMENT-1))!=0 ||
                    rx_mem[52]>6 || rx_mem[53]>100 ||
                    rx_mem[54]!=0 || rx_mem[55]!=0)
                    response_status<=16'd2;
                else if(!duplicate_request)begin
                    cap_sample_rate<=mem_be32(32);
                    cap_depth<=mem_be32(36);
                    cap_channel_mask<=mem_be32(40);
                    cap_trigger_value<=mem_be32(44);
                    cap_trigger_mask<=mem_be32(48);
                    cap_trigger_mode<=rx_mem[52][2:0];
                    cap_pretrigger_percent<=rx_mem[53];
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
            default: response_status <= 16'd1;
          endcase
          crc_index <= 0;
          crc_work <= 32'hffffffff;
          response_crc <= 0;
      end
      S_WAIT_READ: if(cap_read_valid)begin
          read_samples[read_sample_pos]<=cap_read_data;
          if(read_sample_pos+1>=read_block_count)begin
              response_payload_len<=16'd28+
                                    ({9'd0,read_block_count}<<2);
              crc_index<=0;
              crc_work<=32'hffffffff;
              response_crc<=0;
              state<=S_CRC;
          end else begin
              read_sample_pos<=read_sample_pos+1'b1;
              cap_read_index<=cap_read_index+1'b1;
              cap_read_req<=1'b1;
          end
      end
      S_CRC: begin
          crc_work <= response_crc_next;
          if (crc_index==response_total-1) begin
              response_crc <= ~response_crc_next;
              state <= S_HDR;
          end else crc_index <= crc_index+1'b1;
      end
      S_HDR: if (tx_hdr_ready) begin
          tx_index<=0;tx_data_reg<=response_byte(0);
          tx_last_reg<=(response_total==1);state<=S_TX;
      end
      S_TX: if (tx_valid && tx_ready) begin
          if (tx_last) state<=S_IDLE;
          else begin
              tx_index<=tx_index+1'b1;
              tx_data_reg<=response_byte(tx_index+1'b1);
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
