`timescale 1ns/1ps
`default_nettype none

// Buffered 128-bit AXI4 writer/reader for the LiteDRAM user port.
//
// The input is the packed stream from ddr_capture_frontend after its CDC FIFO.
// Full 256-beat/4 KiB bursts amortize the MIG write-response latency.  This is
// required for 64 channels at 200 MS/s (1.6 GB/s).
module ddr_capture_dma #(
    parameter integer FIFO_WORDS = 256,
    parameter integer SAMPLE_WIDTH = 32
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         init_done,
    input  wire         arm,
    input  wire [31:0]  capture_depth,

    input  wire [131:0] stream_data,
    input  wire         stream_valid,
    output wire         stream_ready,

    output reg          active,
    output reg          done,
    output reg          error,
    output reg  [31:0]  captured_samples,
    output reg  [24:0]  logical_start_word,

    input  wire         read_req,
    input  wire [31:0]  read_index,
    output reg  [SAMPLE_WIDTH-1:0] read_data,
    output reg          read_valid,

    output reg  [28:0]  m_axi_awaddr,
    output wire [1:0]   m_axi_awburst,
    output wire [2:0]   m_axi_awid,
    output reg  [7:0]   m_axi_awlen,
    input  wire         m_axi_awready,
    output wire [2:0]   m_axi_awsize,
    output reg          m_axi_awvalid,

    input  wire [2:0]   m_axi_bid,
    output wire         m_axi_bready,
    input  wire [1:0]   m_axi_bresp,
    input  wire         m_axi_bvalid,

    output reg  [127:0] m_axi_wdata,
    output reg          m_axi_wlast,
    input  wire         m_axi_wready,
    output reg  [15:0]  m_axi_wstrb,
    output reg          m_axi_wvalid,

    output reg  [28:0]  m_axi_araddr,
    output wire [1:0]   m_axi_arburst,
    output wire [2:0]   m_axi_arid,
    output wire [7:0]   m_axi_arlen,
    input  wire         m_axi_arready,
    output wire [2:0]   m_axi_arsize,
    output reg          m_axi_arvalid,

    input  wire [127:0] m_axi_rdata,
    input  wire [2:0]   m_axi_rid,
    input  wire         m_axi_rlast,
    output wire         m_axi_rready,
    input  wire [1:0]   m_axi_rresp,
    input  wire         m_axi_rvalid
);

localparam integer PTR_W=$clog2(FIFO_WORDS);
localparam integer SAMPLES_PER_WORD=128/SAMPLE_WIDTH;
localparam integer SAMPLE_SHIFT=SAMPLE_WIDTH==64 ? 1 : 2;
localparam [31:0] MAX_SAMPLES=SAMPLE_WIDTH==64 ?
    32'd67108864 : 32'd134217728;
localparam [2:0] IDLE=0,AW=1,W=2,B=3,AR=4,R=5;
reg [2:0] state=IDLE;
reg [131:0] fifo[0:FIFO_WORDS-1];
reg [PTR_W-1:0] fifo_wr=0,fifo_rd=0;
reg [PTR_W:0] fifo_fill=0;
reg input_last_seen=0,last_consumed=0;
reg [24:0] write_word=0;
reg [25:0] word_capacity=1;
reg [31:0] written_samples=0;
reg [8:0] burst_words=0,burst_remaining=0;
reg read_pending=0;
reg [31:0] pending_read_index=0;
reg cache_valid=0;
reg [24:0] cache_word=0;
reg [127:0] cache_data=0;

wire push = stream_valid && stream_ready;
wire pop = state==W && m_axi_wvalid && m_axi_wready;
wire [2:0] head_count=fifo[fifo_rd][130:128];
wire head_last=fifo[fifo_rd][131];
wire [15:0] head_strb =
    head_count==0 ? 16'h0000 :
    SAMPLE_WIDTH==64 ? (head_count==1 ? 16'h00ff : 16'hffff) :
    head_count==1 ? 16'h000f :
    head_count==2 ? 16'h00ff :
    head_count==3 ? 16'h0fff : 16'hffff;
wire [25:0] words_to_wrap=word_capacity-{1'b0,write_word};
wire [8:0] words_to_4k=9'd256-{1'b0,write_word[7:0]};
wire [8:0] available_burst =
    fifo_fill>=FIFO_WORDS ? 9'd256 :
    input_last_seen ? fifo_fill[8:0] : 9'd0;
wire [8:0] wrap_limited =
    words_to_wrap<available_burst ? words_to_wrap[8:0] : available_burst;
wire [8:0] selected_burst =
    words_to_4k<wrap_limited ? words_to_4k : wrap_limited;
wire [24:0] next_write_word =
    {1'b0,write_word}+1'b1>=word_capacity ? 25'd0 : write_word+1'b1;

assign stream_ready = active && fifo_fill<FIFO_WORDS;
assign m_axi_awburst=2'b01;
assign m_axi_awid=3'd0;
assign m_axi_awsize=3'd4;
assign m_axi_bready=1'b1;
assign m_axi_arburst=2'b01;
assign m_axi_arid=3'd0;
assign m_axi_arlen=0;
assign m_axi_arsize=3'd4;
assign m_axi_rready=1'b1;

function [24:0] read_word_address;
    input [24:0] start;
    input [24:0] offset;
    input [25:0] capacity;
    reg [25:0] sum;
    begin
        sum=start+offset;
        read_word_address=sum>=capacity ? sum-capacity : sum[24:0];
    end
endfunction
wire [24:0] requested_read_word=read_word_address(
    logical_start_word,read_index>>SAMPLE_SHIFT,word_capacity);

function [SAMPLE_WIDTH-1:0] select_sample;
    input [127:0] value;
    input [31:0] index;
    begin
        if(SAMPLE_WIDTH==64)
            select_sample=index[0] ? value[127:64] : value[63:0];
        else case(index[1:0])
          0:select_sample=value[31:0];
          1:select_sample=value[63:32];
          2:select_sample=value[95:64];
          default:select_sample=value[127:96];
        endcase
    end
endfunction

always @* begin
    m_axi_wdata=fifo[fifo_rd][127:0];
    m_axi_wstrb=head_strb;
    m_axi_wvalid=(state==W && fifo_fill!=0);
    m_axi_wlast=(burst_remaining==1);
end

always @(posedge clk) begin
    read_valid<=0;

    if (push) begin
        fifo[fifo_wr]<=stream_data;
        fifo_wr<=fifo_wr+1'b1;
        if(stream_data[131])input_last_seen<=1;
    end
    if (pop) begin
        fifo_rd<=fifo_rd+1'b1;
        write_word<=next_write_word;
        if(written_samples<capture_depth)begin
            if(capture_depth-written_samples<=head_count)
                written_samples<=capture_depth;
            else
                written_samples<=written_samples+head_count;
        end
        if(head_last)begin last_consumed<=1;input_last_seen<=0;end
    end
    case({push,pop})
      2'b10:fifo_fill<=fifo_fill+1'b1;
      2'b01:fifo_fill<=fifo_fill-1'b1;
      default:fifo_fill<=fifo_fill;
    endcase

    if(read_req && !active && done)begin
        if(cache_valid && cache_word==requested_read_word)begin
            read_data<=select_sample(cache_data,read_index);
            read_valid<=1;
        end else begin
            read_pending<=1;
            pending_read_index<=read_index;
        end
    end

    if(rst)begin
        state<=IDLE;active<=0;done<=0;error<=0;captured_samples<=0;
        logical_start_word<=0;fifo_wr<=0;fifo_rd<=0;fifo_fill<=0;
        input_last_seen<=0;last_consumed<=0;write_word<=0;
        written_samples<=0;
        word_capacity<=1;burst_words<=0;burst_remaining<=0;
        read_pending<=0;read_valid<=0;m_axi_awvalid<=0;
        cache_valid<=0;cache_word<=0;cache_data<=0;
        m_axi_arvalid<=0;m_axi_awaddr<=0;m_axi_awlen<=0;m_axi_araddr<=0;
    end else if(arm)begin
        state<=IDLE;done<=0;error<=0;captured_samples<=0;
        logical_start_word<=0;fifo_wr<=0;fifo_rd<=0;fifo_fill<=0;
        input_last_seen<=0;last_consumed<=0;write_word<=0;
        written_samples<=0;
        read_pending<=0;m_axi_awvalid<=0;m_axi_arvalid<=0;
        cache_valid<=0;
        if(!init_done || capture_depth<SAMPLES_PER_WORD ||
           (capture_depth&(SAMPLES_PER_WORD-1))!=0 ||
           capture_depth>MAX_SAMPLES)begin active<=0;done<=1;error<=1;end
        else begin
            active<=1;
            word_capacity<=capture_depth>>SAMPLE_SHIFT;
        end
    end else case(state)
      IDLE:begin
        m_axi_awvalid<=0;m_axi_arvalid<=0;
        if(active && selected_burst!=0)begin
            burst_words<=selected_burst;burst_remaining<=selected_burst;
            m_axi_awaddr<={write_word,4'b0};
            m_axi_awlen<=selected_burst-1'b1;
            m_axi_awvalid<=1;state<=AW;
        end else if(!active && done && read_pending)begin
            m_axi_araddr<={read_word_address(logical_start_word,
                pending_read_index>>SAMPLE_SHIFT,word_capacity),4'b0};
            m_axi_arvalid<=1;state<=AR;read_pending<=0;
        end
      end
      AW:if(m_axi_awvalid&&m_axi_awready)begin
          m_axi_awvalid<=0;state<=W;
      end
      W:if(pop)begin
          if(burst_remaining==1)state<=B;
          else burst_remaining<=burst_remaining-1'b1;
      end
      B:if(m_axi_bvalid)begin
          if(m_axi_bresp!=0)begin error<=1;active<=0;done<=1;end
          else if(last_consumed || (pop&&head_last))begin
              active<=0;done<=1;captured_samples<=written_samples;
              logical_start_word<=written_samples>=capture_depth ?
                                  write_word : 25'd0;
              last_consumed<=0;
          end
          state<=IDLE;
      end
      AR:if(m_axi_arvalid&&m_axi_arready)begin
          m_axi_arvalid<=0;state<=R;
      end
      R:if(m_axi_rvalid)begin
          if(m_axi_rresp!=0||!m_axi_rlast)error<=1;
          cache_valid<=m_axi_rresp==0 && m_axi_rlast;
          cache_word<=read_word_address(logical_start_word,
                pending_read_index>>SAMPLE_SHIFT,word_capacity);
          cache_data<=m_axi_rdata;
          read_data<=select_sample(m_axi_rdata,pending_read_index);
          read_valid<=1;state<=IDLE;
      end
      default:state<=IDLE;
    endcase
end
endmodule
`default_nettype wire
