// Active-low DE1-SoC seven-segment decoder.
module hex7seg_v7(input wire [3:0] digit, output reg [6:0] segments);
 always @(*) begin
   case(digit)
     4'h0: segments=7'b1000000;
     4'h1: segments=7'b1111001;
     4'h2: segments=7'b0100100;
     4'h3: segments=7'b0110000;
     4'h4: segments=7'b0011001;
     4'h5: segments=7'b0010010;
     default: segments=7'b1111111;
   endcase
 end
endmodule
