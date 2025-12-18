`timescale 1ns / 1ps

module stencil_top_low_latency #(
    parameter DATA_WIDTH = 8,
    parameter PAR_VEC    = 4,
    parameter IMG_W      = 16,
    parameter IMG_H      = 16,
    parameter MAX_PES    = 8
)(
    input  wire clk,
    input  wire rst,
 
    input  wire [MAX_PES-1:0] active_mask, 
    
    input  wire i_valid,
    input  wire [DATA_WIDTH*PAR_VEC-1:0] i_data,
    
    output reg  o_valid,
    output reg  [DATA_WIDTH*PAR_VEC-1:0] o_result
);

 
    wire [DATA_WIDTH*PAR_VEC-1:0] chain_data  [0:MAX_PES];
    wire                          chain_valid [0:MAX_PES];

  
    assign chain_data[0]  = i_data;
    assign chain_valid[0] = i_valid;

     
    genvar t;
    generate
        for (t = 0; t < MAX_PES; t = t + 1) begin : PE_CHAIN
            stencil_pe #(
                .DATA_WIDTH(DATA_WIDTH),
                .PAR_VEC(PAR_VEC),
                .IMG_W(IMG_W),
                .IMG_H(IMG_H)
            ) pe_inst (
                .clk(clk),
                .rst(rst),
                .i_valid(chain_valid[t]), 
                .i_data (chain_data[t]),
                .o_valid(chain_valid[t+1]),
                .o_result(chain_data[t+1])
            );
        end
    endgenerate

    
    integer i;
    reg [31:0] sel_index;

    always @(*) begin
       
        sel_index = 0; 
        
        
        for (i = 0; i < MAX_PES; i = i + 1) begin
            if (active_mask[i] == 1'b1) begin
                sel_index = i + 1;
            end
        end
    end

 
    always @(*) begin
        o_result = chain_data[sel_index];
        o_valid  = chain_valid[sel_index];
    end

endmodule