`timescale 1ns/1ps
module mdio_scanner_tb;reg clk=0,rst=1;always#4 clk=~clk;wire mdc,mdio;wire[15:0]r0,r1,r17,r26;wire[4:0]last;reg phy_drive=0;reg phy_bit=1;assign mdio=phy_drive?phy_bit:1'bz;
mdio_scanner #(.CLK_DIV(2)) d(.clk(clk),.rst(rst),.mdc(mdc),.mdio(mdio),.reg0(r0),.reg1(r1),.reg17(r17),.reg26(r26),.last_reg(last));integer pos=0;reg[15:0]value;
// Derive response position from DUT bit index for deterministic Clause-22 PHY model.
always@(negedge mdc)begin
 if(d.bit_index>=47)begin phy_drive=1;value=(d.reg_addr==0)?16'h1140:(d.reg_addr==1)?16'h796d:16'ha55a;if(d.bit_index>=47&&d.bit_index<=63)phy_bit=value[63-d.bit_index];else phy_bit=0;end else begin phy_drive=0;phy_bit=1;end
end
initial begin repeat(3)@(posedge clk);rst<=0;wait(last==1);repeat(5)@(posedge clk);if(r0!=16'h1140||r1!=16'h796d)$fatal(1,"mdio read %h %h",r0,r1);$display("A7LA_MDIO_TB_OK");$finish;end initial begin#100000;$fatal(1,"timeout");end endmodule
