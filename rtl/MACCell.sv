`timescale 1ns/1ps

module MACCell #(
    parameter int ELEMENT_WIDTH = 8,
    parameter int MAC_NUM       = 32,
    parameter int PSUM_WIDTH    = 32,
    parameter int TAG_WIDTH     = 32
) (
    input  logic clk,
    input  logic rst_n,

    input  logic                                      operand_valid,
    output logic                                      operand_ready,
    input  logic [(MAC_NUM*ELEMENT_WIDTH)-1:0]        operand_data,
    input  logic [(MAC_NUM*ELEMENT_WIDTH)-1:0]        operand_weight,
    input  logic                                      operand_acc_clear,
    input  logic                                      operand_acc_last,
    input  logic [TAG_WIDTH-1:0]                      operand_tag,

    output logic                                      psum_valid,
    input  logic                                      psum_ready,
    output logic [PSUM_WIDTH-1:0]                     psum_data,
    output logic [TAG_WIDTH-1:0]                      psum_tag,
    output logic                                      busy
);

    localparam int PRODUCT_WIDTH = ELEMENT_WIDTH * 2;
    localparam int REDUCE1_COUNT = (MAC_NUM + 1) / 2;
    localparam int REDUCE2_COUNT = (REDUCE1_COUNT + 1) / 2;
    localparam int REDUCE3_COUNT = (REDUCE2_COUNT + 1) / 2;
    localparam int REDUCE4_COUNT = (REDUCE3_COUNT + 1) / 2;
    localparam int REDUCE5_COUNT = (REDUCE4_COUNT + 1) / 2;

    (* use_dsp = "yes" *)
    logic signed [PRODUCT_WIDTH-1:0] product_pipeline [0:MAC_NUM-1];
    (* use_dsp = "yes" *)
    logic signed [PSUM_WIDTH-1:0] lane_accumulator [0:MAC_NUM-1];
    // Keep the final 32-lane reduction in LUTs so each MACCell uses 32 DSPs.
    (* use_dsp = "no" *)
    logic signed [PSUM_WIDTH-1:0] reduction_stage1 [0:REDUCE1_COUNT-1];
    (* use_dsp = "no" *)
    logic signed [PSUM_WIDTH-1:0] reduction_stage2 [0:REDUCE2_COUNT-1];
    (* use_dsp = "no" *)
    logic signed [PSUM_WIDTH-1:0] reduction_stage3 [0:REDUCE3_COUNT-1];
    (* use_dsp = "no" *)
    logic signed [PSUM_WIDTH-1:0] reduction_stage4 [0:REDUCE4_COUNT-1];
    (* use_dsp = "no" *)
    logic signed [PSUM_WIDTH-1:0] reduction_stage5 [0:REDUCE5_COUNT-1];

    logic product_valid;
    logic product_clear;
    logic product_last;
    logic reduction_start;
    logic reduction_stage1_valid;
    logic reduction_stage2_valid;
    logic reduction_stage3_valid;
    logic reduction_stage4_valid;
    logic reduction_stage5_valid;
    logic last_operand_pending;
    logic [TAG_WIDTH-1:0] product_tag;
    logic [TAG_WIDTH-1:0] result_tag;

    assign operand_ready = !last_operand_pending;
    assign busy = last_operand_pending || product_valid || reduction_start ||
                  reduction_stage1_valid || reduction_stage2_valid ||
                  reduction_stage3_valid || reduction_stage4_valid ||
                  reduction_stage5_valid || psum_valid;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            product_valid <= 1'b0;
            product_clear <= 1'b0;
            product_last <= 1'b0;
            product_tag <= '0;
            reduction_start <= 1'b0;
            reduction_stage1_valid <= 1'b0;
            reduction_stage2_valid <= 1'b0;
            reduction_stage3_valid <= 1'b0;
            reduction_stage4_valid <= 1'b0;
            reduction_stage5_valid <= 1'b0;
            last_operand_pending <= 1'b0;
            result_tag <= '0;
            psum_valid <= 1'b0;
            psum_data <= '0;
            psum_tag <= '0;

            for (int lane = 0; lane < MAC_NUM; lane++) begin
                product_pipeline[lane] <= '0;
                lane_accumulator[lane] <= '0;
            end
            for (int index = 0; index < REDUCE1_COUNT; index++) begin
                reduction_stage1[index] <= '0;
            end
            for (int index = 0; index < REDUCE2_COUNT; index++) begin
                reduction_stage2[index] <= '0;
            end
            for (int index = 0; index < REDUCE3_COUNT; index++) begin
                reduction_stage3[index] <= '0;
            end
            for (int index = 0; index < REDUCE4_COUNT; index++) begin
                reduction_stage4[index] <= '0;
            end
            for (int index = 0; index < REDUCE5_COUNT; index++) begin
                reduction_stage5[index] <= '0;
            end
        end else begin
            product_valid <= operand_valid && operand_ready;
            reduction_start <= product_valid && product_last;
            reduction_stage1_valid <= reduction_start;
            reduction_stage2_valid <= reduction_stage1_valid;
            reduction_stage3_valid <= reduction_stage2_valid;
            reduction_stage4_valid <= reduction_stage3_valid;
            reduction_stage5_valid <= reduction_stage4_valid;

            if (operand_valid && operand_ready) begin
                product_clear <= operand_acc_clear;
                product_last <= operand_acc_last;
                product_tag <= operand_tag;
                if (operand_acc_last) begin
                    last_operand_pending <= 1'b1;
                end
                for (int lane = 0; lane < MAC_NUM; lane++) begin
                    product_pipeline[lane] <=
                        $signed(operand_data[(lane*ELEMENT_WIDTH)+:ELEMENT_WIDTH]) *
                        $signed(operand_weight[(lane*ELEMENT_WIDTH)+:ELEMENT_WIDTH]);
                end
            end

            if (product_valid) begin
                for (int lane = 0; lane < MAC_NUM; lane++) begin
                    if (product_clear) begin
                        lane_accumulator[lane] <= $signed(product_pipeline[lane]);
                    end else begin
                        lane_accumulator[lane] <=
                            lane_accumulator[lane] + $signed(product_pipeline[lane]);
                    end
                end
                if (product_last) begin
                    result_tag <= product_tag;
                end
            end

            if (reduction_start) begin
                for (int index = 0; index < REDUCE1_COUNT; index++) begin
                    if ((index*2 + 1) < MAC_NUM) begin
                        reduction_stage1[index] <=
                            lane_accumulator[index*2] +
                            lane_accumulator[index*2 + 1];
                    end else begin
                        reduction_stage1[index] <= lane_accumulator[index*2];
                    end
                end
            end

            if (reduction_stage1_valid) begin
                for (int index = 0; index < REDUCE2_COUNT; index++) begin
                    if ((index*2 + 1) < REDUCE1_COUNT) begin
                        reduction_stage2[index] <=
                            reduction_stage1[index*2] +
                            reduction_stage1[index*2 + 1];
                    end else begin
                        reduction_stage2[index] <= reduction_stage1[index*2];
                    end
                end
            end

            if (reduction_stage2_valid) begin
                for (int index = 0; index < REDUCE3_COUNT; index++) begin
                    if ((index*2 + 1) < REDUCE2_COUNT) begin
                        reduction_stage3[index] <=
                            reduction_stage2[index*2] +
                            reduction_stage2[index*2 + 1];
                    end else begin
                        reduction_stage3[index] <= reduction_stage2[index*2];
                    end
                end
            end

            if (reduction_stage3_valid) begin
                for (int index = 0; index < REDUCE4_COUNT; index++) begin
                    if ((index*2 + 1) < REDUCE3_COUNT) begin
                        reduction_stage4[index] <=
                            reduction_stage3[index*2] +
                            reduction_stage3[index*2 + 1];
                    end else begin
                        reduction_stage4[index] <= reduction_stage3[index*2];
                    end
                end
            end

            if (reduction_stage4_valid) begin
                for (int index = 0; index < REDUCE5_COUNT; index++) begin
                    if ((index*2 + 1) < REDUCE4_COUNT) begin
                        reduction_stage5[index] <=
                            reduction_stage4[index*2] +
                            reduction_stage4[index*2 + 1];
                    end else begin
                        reduction_stage5[index] <= reduction_stage4[index*2];
                    end
                end
            end

            if (reduction_stage5_valid) begin
                psum_valid <= 1'b1;
                psum_data <= reduction_stage5[0];
                psum_tag <= result_tag;
            end else if (psum_valid && psum_ready) begin
                psum_valid <= 1'b0;
                last_operand_pending <= 1'b0;
            end
        end
    end

endmodule
