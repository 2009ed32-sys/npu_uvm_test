`timescale 1ns/1ps

interface renewal_result_if #(
    parameter int MACCELL_NUM = 4,
    parameter int PSUM_WIDTH = 32,
    parameter int TAG_WIDTH = 32
) (
    input logic clk,
    input logic resetn
);

    logic                                    delivery_valid;
    logic                                    delivery_ready;
    logic [MACCELL_NUM-1:0]                  delivery_valid_mask;
    logic [(MACCELL_NUM*PSUM_WIDTH)-1:0]     delivery_data;
    logic [TAG_WIDTH-1:0]                    delivery_tag;
    logic                                    delivery_last;

    clocking monitor_cb @(posedge clk);
        default input #1step output #0;
        input resetn;
        input delivery_valid;
        input delivery_ready;
        input delivery_valid_mask;
        input delivery_data;
        input delivery_tag;
        input delivery_last;
    endclocking

    clocking ready_driver_cb @(posedge clk);
        default input #1step output #0;
        input resetn;
        input delivery_valid;
        input delivery_valid_mask;
        input delivery_data;
        input delivery_tag;
        input delivery_last;
        output delivery_ready;
    endclocking

    modport dut (
        input  clk,
        input  resetn,
        input  delivery_ready,
        output delivery_valid,
        output delivery_valid_mask,
        output delivery_data,
        output delivery_tag,
        output delivery_last
    );

    modport monitor (clocking monitor_cb);
    modport ready_driver (clocking ready_driver_cb);

endinterface
