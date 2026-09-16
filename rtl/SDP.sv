`timescale 1ns/1ps

module SDP #(
    parameter int MACCELL_NUM = 4,
    parameter int DATA_WIDTH  = 32,
    parameter int TAG_WIDTH   = 32
) (
    input  logic                                    clk,
    input  logic                                    rst_n,
    input  logic                                    relu_enable,

    input  logic                                    input_valid,
    output logic                                    input_ready,
    input  logic [MACCELL_NUM-1:0]                  input_valid_mask,
    input  logic [(MACCELL_NUM*DATA_WIDTH)-1:0]     input_data,
    input  logic [TAG_WIDTH-1:0]                    input_tag,
    input  logic                                    input_last,

    output logic                                    output_valid,
    input  logic                                    output_ready,
    output logic [MACCELL_NUM-1:0]                  output_valid_mask,
    output logic [(MACCELL_NUM*DATA_WIDTH)-1:0]     output_data,
    output logic [TAG_WIDTH-1:0]                    output_tag,
    output logic                                    output_last
);

    assign input_ready = !output_valid || output_ready;

    // Initial SDP path: one buffered stage with optional signed ReLU.
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            output_valid <= 1'b0;
            output_valid_mask <= 0;
            output_data <= 0;
            output_tag <= 0;
            output_last <= 1'b0;
        end else if (input_ready) begin
            output_valid <= input_valid;
            if (input_valid) begin
                output_valid_mask <= input_valid_mask;
                output_tag <= input_tag;
                output_last <= input_last;
                for (int cell_index = 0;
                     cell_index < MACCELL_NUM;
                     cell_index++) begin
                    if (relu_enable &&
                        input_data[(cell_index*DATA_WIDTH)+DATA_WIDTH-1]) begin
                        output_data[(cell_index*DATA_WIDTH)+:DATA_WIDTH] <= 0;
                    end else begin
                        output_data[(cell_index*DATA_WIDTH)+:DATA_WIDTH] <=
                            input_data[(cell_index*DATA_WIDTH)+:DATA_WIDTH];
                    end
                end
            end
        end
    end

endmodule
