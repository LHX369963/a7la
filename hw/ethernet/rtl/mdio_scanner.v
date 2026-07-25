`timescale 1ns/1ps
`default_nettype none
module mdio_scanner #(
 parameter CLK_DIV=62, parameter PHY_ADDR=1
)(input wire clk,input wire rst,output reg mdc,inout wire mdio,
 output reg [15:0] reg0,reg1,reg17,reg26,output reg [4:0] last_reg);
reg [$clog2(CLK_DIV)-1:0] divcnt;
reg [5:0] bit_index;
reg drive, drive_data;
reg [4:0] reg_addr;
reg [15:0] shift;
assign mdio = drive ? drive_data : 1'bz;
function txbit;
 input [5:0] idx; input [4:0] ra;
 begin
  if(idx<32) txbit=1;
  else case(idx)
   32:txbit=0;33:txbit=1;34:txbit=1;35:txbit=0;
   36:txbit=PHY_ADDR[4];37:txbit=PHY_ADDR[3];38:txbit=PHY_ADDR[2];39:txbit=PHY_ADDR[1];40:txbit=PHY_ADDR[0];
   41:txbit=ra[4];42:txbit=ra[3];43:txbit=ra[2];44:txbit=ra[1];45:txbit=ra[0];
   default:txbit=1;
  endcase
 end
endfunction
always @(posedge clk) begin
 if(rst) begin divcnt<=0;mdc<=0;bit_index<=0;drive<=1;drive_data<=1;reg_addr<=0;shift<=0;reg0<=0;reg1<=0;reg17<=0;reg26<=0;last_reg<=0; end
 else if(divcnt==CLK_DIV-1) begin
  divcnt<=0;
  if(!mdc) begin // rising edge: PHY data is stable
   mdc<=1;
   if(bit_index>=48) shift[63-bit_index] <= mdio;
   if(bit_index==63) begin
    last_reg<=reg_addr;
    case(reg_addr) 0:reg0<={shift[15:1],mdio};1:reg1<={shift[15:1],mdio};17:reg17<={shift[15:1],mdio};26:reg26<={shift[15:1],mdio}; endcase
   end
  end else begin // falling edge: advance and prepare next bit
   mdc<=0;
   if(bit_index==63) begin bit_index<=0; reg_addr<=reg_addr+1; drive<=1; drive_data<=1; end
   else begin
    bit_index<=bit_index+1;
    if(bit_index+1>=46) drive<=0;
    else begin drive<=1; drive_data<=txbit(bit_index+1,reg_addr); end
   end
  end
 end else divcnt<=divcnt+1;
end
endmodule
`default_nettype wire
