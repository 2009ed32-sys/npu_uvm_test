`timescale 1ns/1ps

module NPU_CMAC #(
    parameter int ELEMENT_WIDTH = 8,
    parameter int MAC_NUM       = 32,
    parameter int MACCELL_NUM   = 4,
    parameter int PSUM_WIDTH    = 32,
    parameter int TAG_WIDTH     = 32
) (
    input  logic clk,
    input  logic rst_n,

    input  logic                                              operand_valid,
    output logic                                              operand_ready,
    input  logic [MACCELL_NUM-1:0]                            operand_valid_mask,
    input  logic [(MAC_NUM*ELEMENT_WIDTH)-1:0]                operand_data,
    input  logic [(MACCELL_NUM*MAC_NUM*ELEMENT_WIDTH)-1:0]    operand_weight,
    input  logic                                              operand_acc_clear,
    input  logic                                              operand_acc_last,
    input  logic [TAG_WIDTH-1:0]                              operand_tag,

    output logic                                              psum_valid,
    input  logic                                              psum_ready,
    output logic [MACCELL_NUM-1:0]                            psum_valid_mask,
    output logic [(MACCELL_NUM*PSUM_WIDTH)-1:0]               psum_data,
    output logic [TAG_WIDTH-1:0]                              psum_tag,
    output logic                                              busy
);

    localparam int MACCELL_DATA_WIDTH = MAC_NUM * ELEMENT_WIDTH;

    logic [MACCELL_NUM-1:0] cell_operand_ready;
    logic [MACCELL_NUM-1:0] cell_psum_valid;
    logic [MACCELL_NUM-1:0] cell_busy;
    logic [(MACCELL_NUM*TAG_WIDTH)-1:0] cell_psum_tag;

    assign operand_ready = (|operand_valid_mask) &&
                           &(cell_operand_ready | ~operand_valid_mask);
    assign psum_valid = |cell_psum_valid;
    assign psum_valid_mask = cell_psum_valid;
    assign psum_tag = cell_psum_tag[0+:TAG_WIDTH];
    assign busy = |cell_busy;

    generate
        for (genvar cell_index = 0; cell_index < MACCELL_NUM; cell_index++) begin : g_maccell
            MACCell #(
                .ELEMENT_WIDTH (ELEMENT_WIDTH),
                .MAC_NUM       (MAC_NUM),
                .PSUM_WIDTH    (PSUM_WIDTH),
                .TAG_WIDTH     (TAG_WIDTH)
            ) u_maccell (
                .clk               (clk),
                .rst_n             (rst_n),
                .operand_valid     (operand_valid && operand_ready &&
                                    operand_valid_mask[cell_index]),
                .operand_ready     (cell_operand_ready[cell_index]),
                .operand_data      (operand_data),
                .operand_weight    (operand_weight[
                    (cell_index*MACCELL_DATA_WIDTH)+:MACCELL_DATA_WIDTH]),
                .operand_acc_clear (operand_acc_clear),
                .operand_acc_last  (operand_acc_last),
                .operand_tag       (operand_tag),
                .psum_valid        (cell_psum_valid[cell_index]),
                .psum_ready        (psum_ready),
                .psum_data         (psum_data[(cell_index*PSUM_WIDTH)+:PSUM_WIDTH]),
                .psum_tag          (cell_psum_tag[(cell_index*TAG_WIDTH)+:TAG_WIDTH]),
                .busy              (cell_busy[cell_index])
            );
        end
    endgenerate

endmodule
