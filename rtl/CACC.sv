`timescale 1ns/1ps

module CACC #(
    parameter int MACCELL_NUM   = 4,
    parameter int PSUM_WIDTH    = 32,
    parameter int TAG_WIDTH     = 32,
    parameter int DELIVERY_DEPTH = 1024
) (
    input  logic clk,
    input  logic rst_n,

    input  logic        cacc_op_enable_level,
    input  logic        consumer_pointer,
    output logic        cacc_op_enable_clear,
    output logic [1:0]  cacc_status,
    input  logic [31:0] CACC_D_DATAOUT_SIZE_0,
    input  logic [31:0] CACC_D_DATAOUT_SIZE_1,

    input  logic                                        cacc_valid,
    output logic                                        cacc_ready,
    input  logic [MACCELL_NUM-1:0]                      cacc_valid_mask,
    input  logic [(MACCELL_NUM*PSUM_WIDTH)-1:0]         cacc_data,
    input  logic [TAG_WIDTH-1:0]                        cacc_tag,

    output logic                                        delivery_valid,
    input  logic                                        delivery_ready,
    output logic [MACCELL_NUM-1:0]                      delivery_valid_mask,
    output logic [(MACCELL_NUM*PSUM_WIDTH)-1:0]         delivery_data,
    output logic [TAG_WIDTH-1:0]                        delivery_tag,
    output logic                                        delivery_last
);

    localparam int POINTER_WIDTH = $clog2(DELIVERY_DEPTH);
    localparam int COUNT_WIDTH = $clog2(DELIVERY_DEPTH + 1);
    localparam int METADATA_WIDTH = TAG_WIDTH + MACCELL_NUM;

    // Store all MACCells in one packed word for block RAM inference.
    (* ram_style = "block" *) logic [(MACCELL_NUM*PSUM_WIDTH)-1:0]
        delivery_memory [0:DELIVERY_DEPTH-1];
    (* ram_style = "block" *) logic [METADATA_WIDTH-1:0]
        metadata_memory [0:DELIVERY_DEPTH-1];
    // Keep one read register before splitting tag and mask into output ports.
    logic [METADATA_WIDTH-1:0] delivery_metadata;

    logic [POINTER_WIDTH-1:0] write_pointer;
    logic [POINTER_WIDTH-1:0] read_pointer;
    logic [COUNT_WIDTH-1:0] memory_count;
    logic [31:0] expected_entry_count;
    logic [31:0] delivered_entry_count;
    logic        operation_active;
    logic        active_group;
    logic        input_fire;
    logic        output_fire;
    logic        prefetch;
    logic [31:0] output_width;
    logic [31:0] output_height;
    logic [31:0] output_channels;
    logic [31:0] output_channel_groups;
    logic [63:0] expected_entry_calculation;

    assign output_width = {16'd0, CACC_D_DATAOUT_SIZE_0[15:0]};
    assign output_height = {16'd0, CACC_D_DATAOUT_SIZE_0[31:16]};
    assign output_channels = {16'd0, CACC_D_DATAOUT_SIZE_1[15:0]};
    assign output_channel_groups =
        (output_channels + MACCELL_NUM - 1) / MACCELL_NUM;
    assign expected_entry_calculation =
        output_width * output_height * output_channel_groups;

    assign cacc_ready = operation_active &&
                        (memory_count < DELIVERY_DEPTH);
    assign input_fire = cacc_valid && cacc_ready;
    assign output_fire = delivery_valid && delivery_ready;
    assign prefetch = operation_active &&
                      (!delivery_valid || delivery_ready) &&
                      (memory_count != 0);
    assign delivery_last = delivery_valid &&
                           ((delivered_entry_count + 1) >=
                            expected_entry_count);
    assign {delivery_tag, delivery_valid_mask} = delivery_metadata;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            write_pointer <= 0;
            read_pointer <= 0;
            memory_count <= 0;
            expected_entry_count <= 0;
            delivered_entry_count <= 0;
            operation_active <= 1'b0;
            active_group <= 1'b0;
            cacc_op_enable_clear <= 1'b0;
            cacc_status <= 2'b00;
            delivery_valid <= 1'b0;
            delivery_metadata <= 0;
            delivery_data <= 0;
        end else begin
            cacc_op_enable_clear <= 1'b0;

            if (cacc_op_enable_level && !operation_active) begin
                write_pointer <= 0;
                read_pointer <= 0;
                memory_count <= 0;
                expected_entry_count <= expected_entry_calculation[31:0];
                delivered_entry_count <= 0;
                active_group <= consumer_pointer;
                delivery_valid <= 1'b0;
                delivery_metadata <= 0;
                delivery_data <= 0;
                cacc_op_enable_clear <= 1'b1;

                if (expected_entry_calculation != 0) begin
                    operation_active <= 1'b1;
                    cacc_status[consumer_pointer] <= 1'b1;
                end else begin
                    operation_active <= 1'b0;
                    cacc_status[consumer_pointer] <= 1'b0;
                end
            end else begin
                if (input_fire) begin
                    delivery_memory[write_pointer] <= cacc_data;
                    metadata_memory[write_pointer] <=
                        {cacc_tag, cacc_valid_mask};
                    write_pointer <= write_pointer + 1'b1;
                end

                if (prefetch) begin
                    delivery_data <= delivery_memory[read_pointer];
                    // Read tag/mask as one synchronous RAM word.
                    delivery_metadata <= metadata_memory[read_pointer];
                    delivery_valid <= 1'b1;
                    read_pointer <= read_pointer + 1'b1;
                end else if (output_fire) begin
                    delivery_valid <= 1'b0;
                end

                unique case ({input_fire, prefetch})
                    2'b10: memory_count <= memory_count + 1'b1;
                    2'b01: memory_count <= memory_count - 1'b1;
                    default: memory_count <= memory_count;
                endcase

                if (output_fire) begin
                    delivered_entry_count <= delivered_entry_count + 1'b1;
                    if ((delivered_entry_count + 1) >=
                        expected_entry_count) begin
                        operation_active <= 1'b0;
                        cacc_status[active_group] <= 1'b0;
                    end
                end
            end
        end
    end

endmodule
