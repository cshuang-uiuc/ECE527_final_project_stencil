`timescale 1ns / 1ps

module tb_latency_compare();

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

    // Version 1 (Original Bypass) Outputs
    wire o_valid_v1;
    wire [VEC_WIDTH-1:0] o_result_v1;

    // Version 2 (Low Latency Mux) Outputs
    wire o_valid_v2;
    wire [VEC_WIDTH-1:0] o_result_v2;
    
    // DUT 1: Original Design (Daisy Chain with Register Bypass)
    stencil_top_dynamic #(
        .DATA_WIDTH(DATA_WIDTH), .PAR_VEC(PAR_VEC), 
        .IMG_W(IMG_W), .IMG_H(IMG_H), .MAX_PES(MAX_PES)
    ) DUT_V1 (
        .clk(clk), .rst(rst), .active_mask(active_mask),
        .i_valid(i_valid), .i_data(i_data),
        .o_valid(o_valid_v1), .o_result(o_result_v1)
    );

    // DUT 2: New Design (Output Mux / Early Termination)
    stencil_top_low_latency #(
        .DATA_WIDTH(DATA_WIDTH), .PAR_VEC(PAR_VEC), 
        .IMG_W(IMG_W), .IMG_H(IMG_H), .MAX_PES(MAX_PES)
    ) DUT_V2 (
        .clk(clk), .rst(rst), .active_mask(active_mask),
        .i_valid(i_valid), .i_data(i_data),
        .o_valid(o_valid_v2), .o_result(o_result_v2)
    );

    initial begin clk=0; forever #(CLK_PERIOD/2) clk=~clk; end

    integer total_cycles;
    integer start_time;
    integer latency_v1, latency_v2;
    reg     captured_v1, captured_v2, input_started;

    always @(posedge clk) begin
        if (rst) begin
            total_cycles <= 0;
            captured_v1 <= 0;
            captured_v2 <= 0;
            input_started <= 0;
        end else begin
            total_cycles <= total_cycles + 1;


            if (i_valid && !input_started) begin
                start_time = total_cycles;
                input_started = 1;
            end

           
            if (o_valid_v1 && !captured_v1) begin
                latency_v1 = total_cycles - start_time;
                captured_v1 = 1;
            end

       
            if (o_valid_v2 && !captured_v2) begin
                latency_v2 = total_cycles - start_time;
                captured_v2 = 1;
            end
        end
    end

    
    integer frame;
    integer current_active_pes;
    integer bit_idx;
    integer v, j, row, col;

    initial begin
        rst = 1; i_valid = 0; i_data = 0; active_mask = 0;
        
        $display("\n============================================================");
        $display(" LATENCY COMPARISON TEST (Lower is Better)");
        $display("============================================================");
        $display(" Active PEs | Latency V1 (Bypass) | Latency V2 (Mux) | Improvement");
        $display("------------|---------------------|------------------|------------");

     
        for (frame = 1; frame <= 4; frame = frame + 1) begin
            
           
            if (frame == 1) current_active_pes = 1;
            else if (frame == 2) current_active_pes = 2;
            else if (frame == 3) current_active_pes = 4;
            else current_active_pes = MAX_PES; // 8

           
            active_mask = 0;
            for (bit_idx = 0; bit_idx < current_active_pes; bit_idx = bit_idx + 1)
                active_mask[bit_idx] = 1;

            
            rst = 1; i_valid = 0; i_data = 0;
            #50; rst = 0; #20;

            
            fork
                begin
                    for(v=0; v<TOTAL_VECTORS; v=v+1) begin
                        @(posedge clk);
                        i_valid = 1;
                        // dummy
                        i_data = v; 
                    end
                    @(posedge clk);
                    i_valid = 0;
                end
                
                begin
                    wait(captured_v1 && captured_v2);
                    #50; 
                    
                    $display("     %1d      |     %4d cycles    |    %4d cycles    |    %s%0d cycles", 
                             current_active_pes, 
                             latency_v1, 
                             latency_v2, 
                             (latency_v1 > latency_v2) ? "-" : "+",
                             (latency_v1 - latency_v2));
                end
            join

            #100;
        end
        
        $display("------------------------------------------------------------");
        $display("Test Completed.");
        $finish;
    end

endmodule