`timescale 1ns / 1ps

module stencil_pe #(
    parameter DATA_WIDTH = 8,
    parameter PAR_VEC    = 4,
    parameter IMG_W      = 8, 
    parameter IMG_H      = 8  
)(
    input  wire clk,
    input  wire rst,
    input  wire i_valid,
    input  wire [DATA_WIDTH*PAR_VEC-1:0] i_data,
    
    output reg  o_valid,
    output reg  [DATA_WIDTH*PAR_VEC-1:0] o_result
);
 
    localparam VEC_WIDTH = DATA_WIDTH * PAR_VEC;
    localparam LB_DEPTH  = IMG_W / PAR_VEC;
    localparam TOTAL_VECTORS = (IMG_W * IMG_H) / PAR_VEC;

    
    reg draining;
    reg [31:0] valid_out_cnt; 
    
    
    always @(posedge clk) begin
        if (rst) begin
            valid_out_cnt <= 0;
        end else if (o_valid) begin
            valid_out_cnt <= valid_out_cnt + 1;
        end
    end

     
    always @(posedge clk) begin
        if (rst) begin
            draining <= 0;
        end else begin
         
            if (!i_valid && (valid_out_cnt < TOTAL_VECTORS) && (valid_shift_reg != 0))
                draining <= 1;
            
            else if (valid_out_cnt >= TOTAL_VECTORS)
                draining <= 0;
        end
    end

     
    wire pipe_ce;
    assign pipe_ce = i_valid || draining || (valid_shift_reg != 0 && valid_out_cnt < TOTAL_VECTORS);

    
    wire [VEC_WIDTH-1:0] lb0_out;
    wire [VEC_WIDTH-1:0] lb1_out; 
    
    line_buffer #(.DATA_WIDTH(DATA_WIDTH), .PAR_VEC(PAR_VEC), .DEPTH(LB_DEPTH)) lb0 (
        .clk(clk), .ce(pipe_ce), .rst(rst), .din(i_data),  .dout(lb0_out)
    );
    
    line_buffer #(.DATA_WIDTH(DATA_WIDTH), .PAR_VEC(PAR_VEC), .DEPTH(LB_DEPTH)) lb1 (
        .clk(clk), .ce(pipe_ce), .rst(rst), .din(lb0_out), .dout(lb1_out)
    );

     
    reg [VEC_WIDTH-1:0] top_next, top_curr, top_prev;
    reg [VEC_WIDTH-1:0] mid_next, mid_curr, mid_prev;
    reg [VEC_WIDTH-1:0] bot_next, bot_curr, bot_prev;

    localparam PIPELINE_DELAY = LB_DEPTH + 1; 
    
    reg [PIPELINE_DELAY:0] valid_shift_reg;

    always @(posedge clk) begin
        if (rst) begin
            valid_shift_reg <= 0;
            top_next <= 0; top_curr <= 0; top_prev <= 0;
            mid_next <= 0; mid_curr <= 0; mid_prev <= 0;
            bot_next <= 0; bot_curr <= 0; bot_prev <= 0;
        end 
        else begin
            if (pipe_ce) begin
                top_next <= lb1_out;
                mid_next <= lb0_out;
                bot_next <= i_data; 
                
                top_curr <= top_next;
                mid_curr <= mid_next;
                bot_curr <= bot_next;
                
                top_prev <= top_curr;
                mid_prev <= mid_curr;
                bot_prev <= bot_curr;
                
        
                valid_shift_reg <= {valid_shift_reg[PIPELINE_DELAY-1:0], (i_valid || draining)};
            end
        end
    end
    
    wire data_valid;
    assign data_valid = valid_shift_reg[PIPELINE_DELAY];

  
    reg [31:0] vector_cnt;
    
    wire [31:0] current_row;
    wire [31:0] current_col_vec;

    assign current_col_vec = vector_cnt % LB_DEPTH;
    assign current_row     = vector_cnt / LB_DEPTH;

    always @(posedge clk) begin
        if (rst) begin
            vector_cnt <= 0;
        end 
        else if (data_valid) begin
            if (vector_cnt == TOTAL_VECTORS - 1)
                vector_cnt <= 0;
            else
                vector_cnt <= vector_cnt + 1;
        end
    end

     
    integer i;
    
    wire [DATA_WIDTH-1:0] mid_c_pixels [0:PAR_VEC-1];
    wire [DATA_WIDTH-1:0] top_c_pixels [0:PAR_VEC-1];
    wire [DATA_WIDTH-1:0] bot_c_pixels [0:PAR_VEC-1];
    wire [DATA_WIDTH-1:0] mid_p_pixels [0:PAR_VEC-1];
    wire [DATA_WIDTH-1:0] mid_n_pixels [0:PAR_VEC-1];

    genvar g;
    generate
        for (g=0; g<PAR_VEC; g=g+1) begin : UNPACK
            assign mid_c_pixels[g] = mid_curr[(g+1)*DATA_WIDTH-1 -: DATA_WIDTH];
            assign top_c_pixels[g] = top_curr[(g+1)*DATA_WIDTH-1 -: DATA_WIDTH];   
            assign bot_c_pixels[g] = bot_curr[(g+1)*DATA_WIDTH-1 -: DATA_WIDTH];
            assign mid_p_pixels[g] = mid_prev[(g+1)*DATA_WIDTH-1 -: DATA_WIDTH];
            assign mid_n_pixels[g] = mid_next[(g+1)*DATA_WIDTH-1 -: DATA_WIDTH];
        end
    endgenerate

    reg [DATA_WIDTH-1:0] N, S, E, W, C;
    reg [DATA_WIDTH+1:0] sum; 

    always @(posedge clk) begin
        if (rst) begin
            o_valid <= 0;
            o_result <= 0;
        end
        else if (data_valid) begin
            for (i=0; i<PAR_VEC; i=i+1) begin
                N = 0; S = 0; E = 0; W = 0; C = 0; sum = 0;
                
                C = mid_c_pixels[i];
                
      
                if (current_row == 0)          
                    N = C; 
                else                       
                    N = top_c_pixels[i];

                if (current_row == IMG_H - 1)  
                    S = C; 
                else                       
                    S = bot_c_pixels[i];

            
                if (i == 0) begin
                    if (current_col_vec == 0) 
                        W = C; 
                    else              
                        W = mid_p_pixels[PAR_VEC-1]; 
                end 
                else begin
                    W = mid_c_pixels[i-1];
                end

                if (i == PAR_VEC-1) begin
                    if (current_col_vec == LB_DEPTH - 1) 
                        E = C; 
                    else                         
                        E = mid_n_pixels[0]; 
                end 
                else begin
                    E = mid_c_pixels[i+1];
                end
                
                sum = N + S + E + W;
                o_result[(i+1)*DATA_WIDTH-1 -: DATA_WIDTH] <= sum >> 2;
            end
            o_valid <= 1;
        end 
        else begin
            o_valid <= 0;
        end
    end

endmodule