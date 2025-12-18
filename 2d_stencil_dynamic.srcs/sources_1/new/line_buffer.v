`timescale 1ns / 1ps

module line_buffer #(
    parameter DATA_WIDTH = 8,
    parameter PAR_VEC    = 4,
    parameter DEPTH      = 16
)(
    input  wire clk,
    input  wire ce,
    input  wire rst,
    input  wire [DATA_WIDTH*PAR_VEC-1:0] din,
    output wire [DATA_WIDTH*PAR_VEC-1:0] dout
);

  
    reg [DATA_WIDTH*PAR_VEC-1:0] shift_reg [0:DEPTH-1];
    integer i;

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < DEPTH; i = i + 1) begin
                shift_reg[i] <= 0;
            end
        end 
        else if (ce) begin
           
            shift_reg[0] <= din;
            for (i = 1; i < DEPTH; i = i + 1) begin
                shift_reg[i] <= shift_reg[i-1];
            end
        end
    end

     
    assign dout = shift_reg[DEPTH-1];

endmodule