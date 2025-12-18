`timescale 1ns / 1ps

module stencil_top_dynamic #(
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
    output wire o_valid,
    output wire [DATA_WIDTH*PAR_VEC-1:0] o_result
);

 
    wire [DATA_WIDTH*PAR_VEC-1:0] chain_data  [0:MAX_PES];
    wire                          chain_valid [0:MAX_PES];

    assign chain_data[0]  = i_data;
    assign chain_valid[0] = i_valid;

    genvar t;
    generate
        for (t = 0; t < MAX_PES; t = t + 1) begin : PE_CHAIN
            
            wire [DATA_WIDTH*PAR_VEC-1:0] pe_result;
            wire                          pe_valid;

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
                .o_valid(pe_valid),
                .o_result(pe_result)
            );
 
            reg [DATA_WIDTH*PAR_VEC-1:0] bypass_data;
            reg                          bypass_valid;

            always @(posedge clk) begin
                if (rst) begin
                    bypass_valid <= 0;
                    bypass_data  <= 0;
                end else begin
                    bypass_data  <= chain_data[t];
                    bypass_valid <= chain_valid[t];
                end
            end

 
            assign chain_data[t+1]  = (active_mask[t]) ? pe_result : bypass_data;
            assign chain_valid[t+1] = (active_mask[t]) ? pe_valid  : bypass_valid;

        end
    endgenerate

    assign o_result = chain_data[MAX_PES];
    assign o_valid  = chain_valid[MAX_PES];

endmodule