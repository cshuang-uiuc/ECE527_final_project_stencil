`timescale 1ns / 1ps

module tb_stencil_dynamic();

    parameter DATA_WIDTH = 8;
    parameter PAR_VEC    = 4;
    parameter IMG_W      = 16;
    parameter IMG_H      = 16;
    parameter MAX_PES    = 8;
    
    localparam VEC_WIDTH = DATA_WIDTH * PAR_VEC;
    localparam CLK_PERIOD = 10;
    localparam TOTAL_VECTORS = (IMG_W * IMG_H) / PAR_VEC;

    reg clk, rst, i_valid;
    reg [VEC_WIDTH-1:0] i_data;
    reg [MAX_PES-1:0]   active_mask; 

    wire o_valid;
    wire [VEC_WIDTH-1:0] o_result;

    reg [DATA_WIDTH-1:0] image_mem [0:IMG_H-1][0:IMG_W-1];
    reg [DATA_WIDTH-1:0] temp_mem  [0:IMG_H-1][0:IMG_W-1];
    reg [VEC_WIDTH-1:0] golden_results [0:TOTAL_VECTORS-1];

    stencil_top_dynamic #(
        .DATA_WIDTH(DATA_WIDTH), .PAR_VEC(PAR_VEC), 
        .IMG_W(IMG_W), .IMG_H(IMG_H), .MAX_PES(MAX_PES)
    ) DUT (
        .clk(clk), .rst(rst), .active_mask(active_mask),
        .i_valid(i_valid), .i_data(i_data),
        .o_valid(o_valid), .o_result(o_result)
    );

    initial begin clk=0; forever #(CLK_PERIOD/2) clk=~clk; end

    task calculate_golden_model;
        input integer iterations;
        integer r, c, i, iter, vec_idx;
        reg [DATA_WIDTH-1:0] N,S,E,W,C;
        reg [DATA_WIDTH+1:0] sum;
        reg [VEC_WIDTH-1:0] res_vec;
        begin
            $display("-> Calculating Golden Model for %0d iterations...", iterations);
            
            for(r=0; r<IMG_H; r=r+1)
                for(c=0; c<IMG_W; c=c+1)
                    temp_mem[r][c] = image_mem[r][c];

            for(iter=0; iter<iterations; iter=iter+1) begin
                for(r=0; r<IMG_H; r=r+1) begin
                    for(c=0; c<IMG_W; c=c+1) begin
                        C = temp_mem[r][c];
                        N = (r==0) ? C : temp_mem[r-1][c];
                        S = (r==IMG_H-1) ? C : temp_mem[r+1][c];
                        W = (c==0) ? C : temp_mem[r][c-1];
                        E = (c==IMG_W-1) ? C : temp_mem[r][c+1];
                        sum = N+S+E+W;
                        image_mem[r][c] = sum >> 2;
                    end
                end
                for(r=0; r<IMG_H; r=r+1)
                    for(c=0; c<IMG_W; c=c+1)
                        temp_mem[r][c] = image_mem[r][c];
            end

            vec_idx = 0;
            for(r=0; r<IMG_H; r=r+1) begin
                for(c=0; c<IMG_W; c=c+PAR_VEC) begin
                    for(i=0; i<PAR_VEC; i=i+1)
                         res_vec[(i+1)*DATA_WIDTH-1 -: DATA_WIDTH] = image_mem[r][c+i];
                    golden_results[vec_idx] = res_vec;
                    vec_idx = vec_idx + 1;
                end
            end
        end
    endtask

    integer r0, c0;
    task init_image;
        begin
            for(r0=0; r0<IMG_H; r0=r0+1)
                for(c0=0; c0<IMG_W; c0=c0+1)
                    image_mem[r0][c0] = (r0*IMG_W + c0) % 256;
        end
    endtask

    integer frame;
    integer current_active_pes;
    integer bit_idx;
    integer v, j, row, col;
    integer out_cnt, err_cnt;

    initial begin
        rst = 1; i_valid = 0; i_data = 0; active_mask = 0;
        
        for (frame = 1; frame <= 4; frame = frame + 1) begin
            
            if (frame == 1) current_active_pes = 1;
            else if (frame == 2) current_active_pes = 3;
            else if (frame == 3) current_active_pes = MAX_PES;
            else current_active_pes = 0;

            active_mask = 0;
            for (bit_idx = 0; bit_idx < current_active_pes; bit_idx = bit_idx + 1)
                active_mask[bit_idx] = 1;

            $display("\n==================================================");
            $display(" FRAME %0d START: Active PEs = %0d (Mask = %b)", frame, current_active_pes, active_mask);
            $display("==================================================");

            rst = 1; i_valid = 0; i_data = 0;
            #50; rst = 0; #20;

            init_image();
            calculate_golden_model(current_active_pes);

            fork
                begin
                    for(v=0; v<TOTAL_VECTORS; v=v+1) begin
                        @(posedge clk);
                        i_valid = 1;
                        row = (v * PAR_VEC) / IMG_W;
                        col = (v * PAR_VEC) % IMG_W;
                        for(j=0; j<PAR_VEC; j=j+1)
                            i_data[(j+1)*DATA_WIDTH-1 -: DATA_WIDTH] = (row*IMG_W + col + j) % 256;
                    end
                    @(posedge clk);
                    i_valid = 0; i_data = 0;
                end

                begin
                    out_cnt = 0; err_cnt = 0;
                    
                    $display("Vec | Expected (Hex) | Got (Hex)      | Status");
                    $display("----|----------------|----------------|-------");

                    while(out_cnt < TOTAL_VECTORS) begin
                        @(posedge clk);
                        if(o_valid) begin
                            if(o_result !== golden_results[out_cnt]) begin
                                err_cnt = err_cnt + 1;
                                $display("%3d | %h       | %h       | FAIL <---", 
                                         out_cnt, golden_results[out_cnt], o_result);
                            end else begin
                                $display("%3d | %h       | %h       | OK", 
                                         out_cnt, golden_results[out_cnt], o_result);
                            end
                            out_cnt = out_cnt + 1;
                        end
                    end
                    
                    if(err_cnt == 0) $display("\nFrame %0d PASS! Hardware matched %0d iterations.", frame, current_active_pes);
                    else $display("\nFrame %0d FAIL with %0d errors.", frame, err_cnt);
                end
            join

            #200;
        end
        
        $display("\nAll Dynamic Tests Completed.");
        $finish;
    end

endmodule