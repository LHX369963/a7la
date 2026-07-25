`timescale 1ns/1ps
module top(
 input wire clk_50mhz, output wire ETH_nRST,
 inout wire [15:0] ddr3_dq, inout wire [1:0] ddr3_dqs_n, ddr3_dqs_p,
 output wire [14:0] ddr3_addr, output wire [2:0] ddr3_ba,
 output wire ddr3_ras_n, ddr3_cas_n, ddr3_we_n, ddr3_reset_n,
 output wire ddr3_ck_p, ddr3_ck_n, ddr3_cke,
 output wire [1:0] ddr3_dm, output wire ddr3_odt
);
wire init_done,init_error,pll_locked,user_clk,user_rst,cs_unused;
reg [25:0] raw_div=0; always @(posedge clk_50mhz) raw_div<=raw_div+1'b1;
reg test_pass=0, test_fail=0;
assign ETH_nRST = test_pass ? 1'b1 : ((init_error|test_fail) ? raw_div[25] : 1'b0);

reg [28:0] axi_awaddr=0, axi_araddr=0;
reg axi_awvalid=0, axi_wvalid=0, axi_arvalid=0;
wire axi_awready,axi_wready,axi_bvalid,axi_arready,axi_rvalid,axi_rlast;
wire [1:0] axi_bresp,axi_rresp; wire [127:0] axi_rdata;
reg [127:0] axi_wdata=0;
localparam [3:0] S_WAIT=0,S_W=1,S_B=2,S_RQ=3,S_RD=4,S_DONE=5,S_FAIL=6;
reg [3:0] state=S_WAIT; reg [15:0] index=0; reg phase=0;
function [127:0] pattern;
 input [15:0] i; input p;
 reg [31:0] a;
 begin
  a={16'h0000,i};
  pattern = p ? {~(a+32'h13579bdf),~(a^32'ha5a55a5a),~a,~(a*32'd2654435761)}
              : {(a+32'h13579bdf),(a^32'ha5a55a5a),a,(a*32'd2654435761)};
 end
endfunction
always @(posedge user_clk) begin
 if(user_rst) begin state<=S_WAIT; index<=0; phase<=0; axi_awvalid<=0; axi_wvalid<=0; axi_arvalid<=0; test_pass<=0; test_fail<=0; end
 else case(state)
  S_WAIT: if(init_error) begin test_fail<=1; state<=S_FAIL; end else if(init_done) begin
    index<=0; phase<=0; axi_awaddr<=0; axi_wdata<=pattern(0,0); axi_awvalid<=1; axi_wvalid<=1; state<=S_W; end
  S_W: begin
    if(axi_awvalid && axi_awready) axi_awvalid<=0;
    if(axi_wvalid && axi_wready) axi_wvalid<=0;
    if((!axi_awvalid || axi_awready) && (!axi_wvalid || axi_wready)) begin axi_awvalid<=0; axi_wvalid<=0; state<=S_B; end
  end
  S_B: if(axi_bvalid) begin
    if(axi_bresp!=0) begin test_fail<=1; state<=S_FAIL; end
    else if(index==16'hffff) begin index<=0; axi_araddr<=0; axi_arvalid<=1; state<=S_RQ; end
    else begin index<=index+1'b1; axi_awaddr<={(index+1'b1),4'b0}; axi_wdata<=pattern(index+1'b1,phase); axi_awvalid<=1; axi_wvalid<=1; state<=S_W; end
  end
  S_RQ: if(axi_arvalid && axi_arready) begin axi_arvalid<=0; state<=S_RD; end
  S_RD: if(axi_rvalid) begin
    if(axi_rresp!=0 || !axi_rlast || axi_rdata!=pattern(index,phase)) begin test_fail<=1; state<=S_FAIL; end
    else if(index==16'hffff) begin
      if(phase) begin test_pass<=1; state<=S_DONE; end
      else begin phase<=1; index<=0; axi_awaddr<=0; axi_wdata<=pattern(0,1); axi_awvalid<=1; axi_wvalid<=1; state<=S_W; end
    end else begin index<=index+1'b1; axi_araddr<={(index+1'b1),4'b0}; axi_arvalid<=1; state<=S_RQ; end
  end
  S_DONE: test_pass<=1;
  default: begin test_fail<=1; state<=S_FAIL; end
 endcase
end
wire [7:0] uart_tx_data; wire uart_tx_valid,uart_rx_ready;
litedram_a7la_cpu_min dram(
 .clk(clk_50mhz),.rst(1'b0),.pll_locked(pll_locked),.init_done(init_done),.init_error(init_error),.user_clk(user_clk),.user_rst(user_rst),
 .ddram_a(ddr3_addr),.ddram_ba(ddr3_ba),.ddram_ras_n(ddr3_ras_n),.ddram_cas_n(ddr3_cas_n),.ddram_we_n(ddr3_we_n),
 .ddram_reset_n(ddr3_reset_n),.ddram_clk_p(ddr3_ck_p),.ddram_clk_n(ddr3_ck_n),.ddram_cke(ddr3_cke),.ddram_cs_n(cs_unused),
 .ddram_dm(ddr3_dm),.ddram_dq(ddr3_dq),.ddram_dqs_p(ddr3_dqs_p),.ddram_dqs_n(ddr3_dqs_n),.ddram_odt(ddr3_odt),
 .uart_rx_data(8'd0),.uart_rx_valid(1'b0),.uart_rx_ready(uart_rx_ready),.uart_tx_data(uart_tx_data),.uart_tx_valid(uart_tx_valid),.uart_tx_ready(1'b1),
 .user_port_axi_0_araddr(axi_araddr),.user_port_axi_0_arburst(2'd1),.user_port_axi_0_arid(3'd0),.user_port_axi_0_arlen(8'd0),
 .user_port_axi_0_arready(axi_arready),.user_port_axi_0_arsize(3'd4),.user_port_axi_0_arvalid(axi_arvalid),
 .user_port_axi_0_awaddr(axi_awaddr),.user_port_axi_0_awburst(2'd1),.user_port_axi_0_awid(3'd0),.user_port_axi_0_awlen(8'd0),
 .user_port_axi_0_awready(axi_awready),.user_port_axi_0_awsize(3'd4),.user_port_axi_0_awvalid(axi_awvalid),
 .user_port_axi_0_bid(),.user_port_axi_0_bready(1'b1),.user_port_axi_0_bresp(axi_bresp),.user_port_axi_0_bvalid(axi_bvalid),
 .user_port_axi_0_rdata(axi_rdata),.user_port_axi_0_rid(),.user_port_axi_0_rlast(axi_rlast),.user_port_axi_0_rready(1'b1),.user_port_axi_0_rresp(axi_rresp),.user_port_axi_0_rvalid(axi_rvalid),
 .user_port_axi_0_wdata(axi_wdata),.user_port_axi_0_wlast(1'b1),.user_port_axi_0_wready(axi_wready),.user_port_axi_0_wstrb(16'hffff),.user_port_axi_0_wvalid(axi_wvalid)
);
endmodule
