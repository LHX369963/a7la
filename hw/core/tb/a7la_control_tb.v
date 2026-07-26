`timescale 1ns/1ps
module a7la_control_tb;
reg clk=0,rst=1; always #4 clk=~clk;
reg rhv=0,rv=0,rl=0,ru=0;reg[31:0]rip=32'hc0a80701;reg[15:0]rsp=50000,rdp=47000,rlen=0;reg[7:0]rd=0;
wire rhr,rr,thv,tv,tl;reg thr=1,tr=1;wire[31:0]tip;wire[15:0]tdp,tsp,tlen;wire[7:0]td;
	wire[7:0]pen,pstrobe;wire[255:0]periods,highs;wire stop;
	wire[31:0]crate,cdepth,crindex;wire[63:0]cmask,ctvalue,ctmask;
	wire[2:0]ctmode;wire[7:0]cpre;wire carm;
wire crreq;
	wire[63:0]crdata=dut.cap_encoding==2 ?
	                   (64'h8000000000000000|crindex) :
	                   dut.cap_encoding ?
	                   (crindex<3 ? 64'h11111111 : 64'h22222222) :
	                   64'h89abcdef+crindex;
reg crvalid=0;reg[2:0]crdelay=0;
wire sready,sstart,sstop,sactive;
reg sv=0;reg[31:0]sd=0;
	reg[7:0] response[0:2047];integer count=0,i;reg[639:0] request;reg[31:0] crc,got_crc;
		a7la_control #(.CHANNELS(64),.PWM_CHANNELS(8)) dut(
	 .clk(clk),.rst(rst),.rx_hdr_valid(rhv),.rx_hdr_ready(rhr),
 .rx_source_ip(rip),.rx_source_port(rsp),.rx_dest_port(rdp),.rx_udp_length(rlen),
 .rx_data(rd),.rx_valid(rv),.rx_ready(rr),.rx_last(rl),.rx_user(ru),
 .tx_hdr_valid(thv),.tx_hdr_ready(thr),.tx_dest_ip(tip),.tx_dest_port(tdp),
 .tx_source_port(tsp),.tx_udp_length(tlen),.tx_data(td),.tx_valid(tv),
 .tx_ready(tr),.tx_last(tl),.pwm_enable(pen),.pwm_periods(periods),
 .pwm_highs(highs),.pwm_strobe(pstrobe),.status_flags(32'h00000003),
 .cap_sample_rate(crate),.cap_depth(cdepth),.cap_channel_mask(cmask),
 .cap_trigger_value(ctvalue),.cap_trigger_mask(ctmask),.cap_trigger_mode(ctmode),
 .cap_pretrigger_percent(cpre),.cap_arm_pulse(carm),.cap_read_index(crindex),
 .cap_read_req(crreq),
 .cap_armed(1'b0),.cap_triggered(1'b0),.cap_done(1'b1),
 .cap_sample_count(32'd4),.cap_read_data(crdata),
 .cap_read_valid(crvalid),.stream_data(sd),.stream_valid(sv),
 .stream_ready(sready),.stream_source_running(sactive),
 .stream_start_pulse(sstart),
 .stream_stop_pulse(sstop),.stream_active(sactive),.stop_pulse(stop));

always @(posedge clk)begin
 crvalid<=0;
 if(rst)crdelay<=0;
 else if(crreq)crdelay<=3;
 else if(crdelay!=0)begin
  crdelay<=crdelay-1'b1;
  if(crdelay==1)crvalid<=1;
 end
end

function[31:0] crcbyte;input[31:0]old;input[7:0]d;reg[31:0]c;integer j;begin
 c=old^d;for(j=0;j<8;j=j+1)c=c[0]?((c>>1)^32'hedb88320):(c>>1);crcbyte=c;
end endfunction

task send_request;input integer n;integer j;begin
 rlen=n+8;while(!rhr)@(posedge clk);@(negedge clk);rhv=1;@(posedge clk);
 @(negedge clk);rhv=0;
 for(j=0;j<n;j=j+1)begin
   while(!rr)@(posedge clk);
   @(negedge clk);rd=request[(n-1-j)*8 +: 8];rv=1;rl=(j==n-1);@(posedge clk);
 end
 @(negedge clk);rv=0;rl=0;rd=0;
	 count=0;i=0;while(!thv && i<400)begin i=i+1;@(posedge clk);end
 if(!thv)begin
	   $display("response timeout state=%0d rx=%0d crc_index=%0d total=%0d payload=%0d expected=%0d crc=%08x stored=%08x",
	            dut.state,dut.rx_index,dut.crc_index,dut.response_total,
	            dut.response_payload_len,dut.expected_bytes,~dut.request_crc,
            {dut.rx_mem[24],dut.rx_mem[25],dut.rx_mem[26],dut.rx_mem[27]});
   $fatal;
 end
 begin: collect
   while(1)begin @(posedge clk);if(tv&&tr)begin
     response[count]=td;count=count+1;if(tl)disable collect;
   end end
 end
end endtask

task validate_response;input integer n;input[15:0]cmd;integer j;begin
 if(count!=n)begin $display("bad response size %0d expected %0d",count,n);$fatal;end
 if({response[0],response[1],response[2],response[3]}!=32'h41374c41 ||
    response[4]!=1 || response[5]!=2 || {response[16],response[17]}!=cmd) $fatal;
 crc=32'hffffffff;
 for(j=0;j<n;j=j+1)crc=crcbyte(crc,(j>=24&&j<=27)?0:response[j]);
 got_crc={response[24],response[25],response[26],response[27]};
 if(got_crc != ~crc)begin $display("response CRC %08x expected %08x",got_crc,~crc);$fatal;end
end endtask

initial begin
 repeat(5)@(posedge clk);rst=0;
 request=256'h41374c410101000011223344000000050002000000000000445621dc00000000;
 send_request(32);validate_response(64,16'd2);
 if({response[32],response[33],response[34],response[35]}!=32'h41374c41 ||
		    response[38]!=0 || response[39]!=2 ||
		    response[40]!=64 || response[41]!=8 ||
		    {response[44],response[45],response[46],response[47]}!=125000000) $fatal;

	 request=352'h41374c41010100010000000100000006001000000000000c25f66ac10000000007010000000003e8000000fa;
	 send_request(44);validate_response(32,16'd16);
	 if(pen!=8'b10000000 || periods[255:224]!=1000 ||
	    highs[255:224]!=250)$fatal;

	 request=264'h41374c4101010001000000010000000700110000000000012f677c4d0000000007;
	 send_request(33);validate_response(44,16'd17);
	 if(response[32]!=7 || response[33]!=1 ||
    {response[36],response[37],response[38],response[39]}!=1000 ||
    {response[40],response[41],response[42],response[43]}!=250) $fatal;

 request=448'h41374c410101000000000001000000080020000000000018fe04260d00000000000f42400000000400000003000000000000000000320000;
 send_request(56);validate_response(32,16'd32);
 if(crate!=1_000_000 || cdepth!=4 || cmask!=3 || cpre!=50)$fatal;
 request=256'h41374c4101010000000000010000000900210000000000003819671700000000;
 send_request(32);validate_response(36,16'd33);
 if({response[32],response[33],response[34],response[35]}!=1)$fatal;
 // Identical retry must not arm again or allocate another capture ID.
 send_request(32);validate_response(36,16'd33);
 if({response[32],response[33],response[34],response[35]}!=1)$fatal;
 request=352'h41374c4101010000000000010000000a002200000000000cec0ab74200000000000000010000000000000002;
 send_request(44);validate_response(68,16'd34);
 if({response[32],response[33],response[34],response[35]}!=1 ||
    {response[40],response[41],response[42],response[43]}!=2 ||
    response[59]!=2 ||
    {response[60],response[61],response[62],response[63]}!=32'hf1cdab89 ||
    {response[64],response[65],response[66],response[67]}!=32'hf2cdab89)$fatal;

 // Vector RLE is generated during deterministic finite readback.  Three
 // identical samples followed by one different sample become two runs.
 request=448'h41374c4101010000000000010000000b00200000000000180456a0ee00000000000f42400000000400000003000000000000000000320100;
 send_request(56);validate_response(32,16'd32);
 request=256'h41374c4101010000000000010000000c0021000000000000ccb78b9b00000000;
 send_request(32);validate_response(36,16'd33);
 if({response[32],response[33],response[34],response[35]}!=2)$fatal;
 request=352'h41374c4101010000000000010000000d002200000000000cc9efe31600000000000000020000000000000000;
 send_request(44);validate_response(76,16'd34);
 if(response[52]!=1 || response[59]!=4 ||
    {response[60],response[61],response[62],response[63]}!=32'h11111111 ||
    {response[64],response[65],response[66],response[67]}!=32'h03000000 ||
    {response[68],response[69],response[70],response[71]}!=32'h22222222 ||
    {response[72],response[73],response[74],response[75]}!=32'h01000000)$fatal;

 // Start a 20 MS/s raw Stream, fill one complete 336-sample data datagram and
 // verify the unsolicited kind=DATA packet and its CRC.
 request=448'h41374c4101010000000000010000000e002000000000001841a2deb30000000001312d0000000040ffffffff000000000000000000000000;
 send_request(56);validate_response(32,16'd32);
 request=256'h41374c4101010000000000010000000f0028000000000000e95fc77000000000;
 send_request(32);validate_response(36,16'd40);
 if({response[32],response[33],response[34],response[35]}!=3||!sactive)$fatal;
 for(i=0;i<336;i=i+1)begin
   while(!sready)@(negedge clk);
   @(negedge clk);sd=32'ha000+i;sv=1;
   @(posedge clk);
   @(negedge clk);sv=0;
 end
 count=0;i=0;while(!thv&&i<2000)begin i=i+1;@(posedge clk);end
 if(!thv)begin
   $display("stream timeout state=%0d builder=%0d fill=%0d offset=%0d active=%0d valid=%0d ready=%b write=%0d send=%0d",
            dut.state,dut.stream_builder_state,dut.stream_fill,
            dut.stream_next_offset,dut.stream_active,dut.stream_valid,
            dut.stream_full_ready,dut.stream_write_buffer,
            dut.stream_send_buffer);
   $fatal(1,"stream packet timeout");
 end
 begin: collect_stream
   while(1)begin @(posedge clk);if(tv&&tr)begin
     response[count]=td;count=count+1;if(tl)disable collect_stream;
   end end
 end
 if(count!=1404 || response[5]!=4 ||
    {response[16],response[17]}!=16'd40 ||
    {response[32],response[33],response[34],response[35]}!=3 ||
    {response[44],response[45],response[46],response[47]}!=20_000_000 ||
    {response[58],response[59]}!=336 ||
    {response[60],response[61],response[62],response[63]}!=32'h00a00000 ||
    {response[1400],response[1401],response[1402],response[1403]}!=32'h4fa10000)
   $fatal(1,"invalid stream data packet");
 crc=32'hffffffff;
 for(i=0;i<count;i=i+1)crc=crcbyte(crc,(i>=24&&i<=27)?0:response[i]);
 got_crc={response[24],response[25],response[26],response[27]};
 if(got_crc != ~crc)$fatal(1,"stream CRC");
	 request=256'h41374c4101010000000000010000001000290000000000008177b63000000000;
	 send_request(32);validate_response(32,16'd41);
	 if(sactive)$fatal;
	 // An exact 336-sample stop has no partial data.  It still emits a
	 // zero-sample MORE=0 terminator at offset 336 with the next sequence.
	 count=0;i=0;while(!thv&&i<2000)begin i=i+1;@(posedge clk);end
	 if(!thv)$fatal(1,"stream terminator timeout");
	 begin: collect_terminator
	   while(1)begin @(posedge clk);if(tv&&tr)begin
	     response[count]=td;count=count+1;if(tl)disable collect_terminator;
	   end end
	 end
	 if(count!=60 || response[5]!=4 || response[7]!=0 ||
	    {response[12],response[13],response[14],response[15]}!=1 ||
	    {response[16],response[17]}!=16'd40 ||
	    {response[32],response[33],response[34],response[35]}!=3 ||
	    {response[40],response[41],response[42],response[43]}!=336 ||
	    {response[56],response[57],response[58],response[59]}!=0)
	   $fatal(1,"invalid stream terminator");
	 crc=32'hffffffff;
	 for(i=0;i<count;i=i+1)crc=crcbyte(crc,(i>=24&&i<=27)?0:response[i]);
	 got_crc={response[24],response[25],response[26],response[27]};
		 if(got_crc != ~crc)$fatal(1,"stream terminator CRC");

		 // Configure all 64 channels at 200 MS/s and verify RAW64 metadata and
		 // little-endian samples, including CH64 in the high bit.
		 request=544'h41374c41010100000000000100000011002400000000002431bb5518000000000bebc20000000004ffffffffffffffff8000000000000000ffffffffffffffff01320200;
		 send_request(68);validate_response(32,16'd36);
		 if(crate!=200_000_000||cdepth!=4||
		    cmask!=64'hffffffffffffffff||ctmask!=64'hffffffffffffffff||
		    dut.cap_encoding!=2)$fatal(1,"invalid 64-channel config");
		 request=256'h41374c4101010000000000010000001200210000000000009ac2ea7000000000;
		 send_request(32);validate_response(36,16'd33);
		 if({response[32],response[33],response[34],response[35]}!=4)$fatal;
		 request=352'h41374c41010100000000000100000013002200000000000c038002a200000000000000040000000000000000;
		 send_request(44);validate_response(96,16'd34);
		 if(response[48]!=8'hff||response[55]!=8'hff||
		    response[56]!=2||
		    {response[60],response[61],response[62],response[63]}!=4||
		    {response[64],response[65],response[66],response[67],
		     response[68],response[69],response[70],response[71]}!=
		    64'h0000000000000080||
		    {response[88],response[89],response[90],response[91],
		     response[92],response[93],response[94],response[95]}!=
		    64'h0300000000000080)
		   $fatal(1,"invalid RAW64 response");
		 $display("A7LA_CONTROL_TB_OK");$finish;
end
endmodule
