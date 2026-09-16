`timescale 1ns/1ps

module CDMA_AXI_read_masters #(
    parameter int AXI_ID_WIDTH   = 1,
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_DATA_WIDTH = 256,
    parameter int BURST_LEN      = 32,
    parameter int PACKET_WIDTH   = AXI_DATA_WIDTH
) (
    input  logic clk,
    input  logic rst_n,

    input  logic                        data_axi_req_valid,
    output logic                        data_axi_ready,
    input  logic [AXI_ADDR_WIDTH-1:0]   data_req_addr,
    input  logic [7:0]                  data_req_len,
    output logic                        data_done_valid,
    input  logic                        data_done_ready,
    output logic                        data_axi_err,
    output logic                        data_axi_load_valid,
    input  logic                        data_axi_load_ready,
    output logic [PACKET_WIDTH-1:0]     loaded_data,

    input  logic                        weight_axi_req_valid,
    output logic                        weight_axi_ready,
    input  logic [AXI_ADDR_WIDTH-1:0]   weight_req_addr,
    input  logic [7:0]                  weight_req_len,
    output logic                        weight_done_valid,
    input  logic                        weight_done_ready,
    output logic                        weight_axi_err,
    output logic                        weight_axi_load_valid,
    input  logic                        weight_axi_load_ready,
    output logic [PACKET_WIDTH-1:0]     loaded_weight,

    output logic [AXI_ID_WIDTH-1:0]     m_data_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_data_axi_araddr,
    output logic [7:0]                  m_data_axi_arlen,
    output logic [2:0]                  m_data_axi_arsize,
    output logic [1:0]                  m_data_axi_arburst,
    output logic                        m_data_axi_arlock,
    output logic [3:0]                  m_data_axi_arcache,
    output logic [2:0]                  m_data_axi_arprot,
    output logic [3:0]                  m_data_axi_arqos,
    output logic                        m_data_axi_arvalid,
    input  logic                        m_data_axi_arready,
    input  logic [AXI_ID_WIDTH-1:0]     m_data_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m_data_axi_rdata,
    input  logic [1:0]                  m_data_axi_rresp,
    input  logic                        m_data_axi_rlast,
    input  logic                        m_data_axi_rvalid,
    output logic                        m_data_axi_rready,

    output logic [AXI_ID_WIDTH-1:0]     m_weight_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_weight_axi_araddr,
    output logic [7:0]                  m_weight_axi_arlen,
    output logic [2:0]                  m_weight_axi_arsize,
    output logic [1:0]                  m_weight_axi_arburst,
    output logic                        m_weight_axi_arlock,
    output logic [3:0]                  m_weight_axi_arcache,
    output logic [2:0]                  m_weight_axi_arprot,
    output logic [3:0]                  m_weight_axi_arqos,
    output logic                        m_weight_axi_arvalid,
    input  logic                        m_weight_axi_arready,
    input  logic [AXI_ID_WIDTH-1:0]     m_weight_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m_weight_axi_rdata,
    input  logic [1:0]                  m_weight_axi_rresp,
    input  logic                        m_weight_axi_rlast,
    input  logic                        m_weight_axi_rvalid,
    output logic                        m_weight_axi_rready
);


    logic data_stream_valid;
    logic data_stream_ready;
    logic [AXI_DATA_WIDTH-1:0] data_stream_data;
    logic data_stream_last;
    logic [1:0] data_stream_resp;
    logic weight_stream_valid;
    logic weight_stream_ready;
    logic [AXI_DATA_WIDTH-1:0] weight_stream_data;
    logic weight_stream_last;
    logic [1:0] weight_stream_resp;

    AXI_read_arbiter #(
        .AXI_ID_WIDTH   (AXI_ID_WIDTH),
        .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH (AXI_DATA_WIDTH),
        .FIFO_DEPTH     (4)
    ) u_read_arbiter (
        .clk                (clk),
        .rst_n              (rst_n),
        .data_cmd_valid     (data_axi_req_valid),
        .data_cmd_ready     (data_axi_ready),
        .data_cmd_addr      (data_req_addr),
        .data_cmd_len       (data_req_len),
        .data_done_valid    (data_done_valid),
        .data_done_ready    (data_done_ready),
        .data_done_error    (data_axi_err),
        .data_stream_valid  (data_stream_valid),
        .data_stream_ready  (data_stream_ready),
        .data_stream_data   (data_stream_data),
        .data_stream_last   (data_stream_last),
        .data_stream_resp   (data_stream_resp),
        .weight_cmd_valid   (weight_axi_req_valid),
        .weight_cmd_ready   (weight_axi_ready),
        .weight_cmd_addr    (weight_req_addr),
        .weight_cmd_len     (weight_req_len),
        .weight_done_valid  (weight_done_valid),
        .weight_done_ready  (weight_done_ready),
        .weight_done_error  (weight_axi_err),
        .weight_stream_valid(weight_stream_valid),
        .weight_stream_ready(weight_stream_ready),
        .weight_stream_data (weight_stream_data),
        .weight_stream_last (weight_stream_last),
        .weight_stream_resp (weight_stream_resp),
        .m_axi_arid         (m_data_axi_arid),
        .m_axi_araddr       (m_data_axi_araddr),
        .m_axi_arlen        (m_data_axi_arlen),
        .m_axi_arsize       (m_data_axi_arsize),
        .m_axi_arburst      (m_data_axi_arburst),
        .m_axi_arlock       (m_data_axi_arlock),
        .m_axi_arcache      (m_data_axi_arcache),
        .m_axi_arprot       (m_data_axi_arprot),
        .m_axi_arqos        (m_data_axi_arqos),
        .m_axi_arvalid      (m_data_axi_arvalid),
        .m_axi_arready      (m_data_axi_arready),
        .m_axi_rid          (m_data_axi_rid),
        .m_axi_rdata        (m_data_axi_rdata),
        .m_axi_rresp        (m_data_axi_rresp),
        .m_axi_rlast        (m_data_axi_rlast),
        .m_axi_rvalid       (m_data_axi_rvalid),
        .m_axi_rready       (m_data_axi_rready)
    );

    // One AXI beat is one CBUF write; no whole-burst packet assembly.
    assign data_axi_load_valid = data_stream_valid;
    assign data_stream_ready = data_axi_load_ready;
    assign loaded_data = data_stream_data;
    assign weight_axi_load_valid = weight_stream_valid;
    assign weight_stream_ready = weight_axi_load_ready;
    assign loaded_weight = weight_stream_data;

    // The shared master currently uses the existing DATA AXI top-level port.
    assign m_weight_axi_arid = '0;
    assign m_weight_axi_araddr = '0;
    assign m_weight_axi_arlen = '0;
    assign m_weight_axi_arsize = $clog2(AXI_DATA_WIDTH / 8);
    assign m_weight_axi_arburst = 2'b01;
    assign m_weight_axi_arlock = 1'b0;
    assign m_weight_axi_arcache = 4'b0010;
    assign m_weight_axi_arprot = 3'b000;
    assign m_weight_axi_arqos = 4'b0000;
    assign m_weight_axi_arvalid = 1'b0;
    assign m_weight_axi_rready = 1'b0;

    logic unused_weight_axi_inputs;
    assign unused_weight_axi_inputs = ^{m_weight_axi_arready, m_weight_axi_rid,
                                        m_weight_axi_rdata, m_weight_axi_rresp,
                                        m_weight_axi_rlast, m_weight_axi_rvalid};

endmodule

module AXI_read_arbiter #(
    parameter int AXI_ID_WIDTH   = 1,
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_DATA_WIDTH = 256,
    parameter int FIFO_DEPTH     = 4
) (
    input  logic                        clk,
    input  logic                        rst_n,

    input  logic                        data_cmd_valid,
    output logic                        data_cmd_ready,
    input  logic [AXI_ADDR_WIDTH-1:0]   data_cmd_addr,
    input  logic [7:0]                  data_cmd_len,
    output logic                        data_done_valid,
    input  logic                        data_done_ready,
    output logic                        data_done_error,
    output logic                        data_stream_valid,
    input  logic                        data_stream_ready,
    output logic [AXI_DATA_WIDTH-1:0]   data_stream_data,
    output logic                        data_stream_last,
    output logic [1:0]                  data_stream_resp,

    input  logic                        weight_cmd_valid,
    output logic                        weight_cmd_ready,
    input  logic [AXI_ADDR_WIDTH-1:0]   weight_cmd_addr,
    input  logic [7:0]                  weight_cmd_len,
    output logic                        weight_done_valid,
    input  logic                        weight_done_ready,
    output logic                        weight_done_error,
    output logic                        weight_stream_valid,
    input  logic                        weight_stream_ready,
    output logic [AXI_DATA_WIDTH-1:0]   weight_stream_data,
    output logic                        weight_stream_last,
    output logic [1:0]                  weight_stream_resp,

    output logic [AXI_ID_WIDTH-1:0]     m_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arlock,
    output logic [3:0]                  m_axi_arcache,
    output logic [2:0]                  m_axi_arprot,
    output logic [3:0]                  m_axi_arqos,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,
    input  logic [AXI_ID_WIDTH-1:0]     m_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready
);

    localparam int FIFO_ENTRY_WIDTH = AXI_DATA_WIDTH + 3;
    localparam int FIFO_ADDR_WIDTH = (FIFO_DEPTH <= 1) ? 1 : $clog2(FIFO_DEPTH);
    localparam int FIFO_COUNT_WIDTH = $clog2(FIFO_DEPTH + 1);

    logic selected_client;
    logic selected_valid;
    logic [AXI_ADDR_WIDTH-1:0] selected_address;
    logic [7:0] selected_length;
    logic active_client;
    logic owner_active;
    logic last_grant;

    logic master_cmd_valid;
    logic master_cmd_ready;
    logic master_data_valid;
    logic master_data_ready;
    logic [AXI_DATA_WIDTH-1:0] master_data;
    logic master_data_last;
    logic [1:0] master_data_resp;
    logic master_done_valid;
    logic master_done_ready;

    logic [FIFO_ENTRY_WIDTH-1:0] response_fifo [0:FIFO_DEPTH-1];
    logic [FIFO_COUNT_WIDTH-1:0] fifo_count;
    logic [FIFO_ENTRY_WIDTH-1:0] fifo_output;
    logic fifo_full;
    logic fifo_push;
    logic fifo_pop;
    logic selected_stream_ready;
    logic command_fire;
    logic completion_fire;
    logic last_data_consumed;
    logic response_error;
    logic discard_beat;

    always_comb begin
        selected_client = 1'b0;
        selected_valid = 1'b0;
        selected_address = '0;
        selected_length = '0;

        if (!owner_active) begin
            if (data_cmd_valid && weight_cmd_valid) begin
                selected_client = !last_grant;
            end else if (weight_cmd_valid) begin
                selected_client = 1'b1;
            end

            // Add further client request sources as separate cases.
            unique case (selected_client)
                1'b0: begin
                    selected_valid = data_cmd_valid;
                    selected_address = data_cmd_addr;
                    selected_length = data_cmd_len;
                end
                1'b1: begin
                    selected_valid = weight_cmd_valid;
                    selected_address = weight_cmd_addr;
                    selected_length = weight_cmd_len;
                end
                default: begin
                    selected_valid = 1'b0;
                    selected_address = '0;
                    selected_length = '0;
                end
            endcase
        end
    end

    assign master_cmd_valid = selected_valid;
    assign data_cmd_ready = !owner_active && !selected_client && master_cmd_ready;
    assign weight_cmd_ready = !owner_active && selected_client && master_cmd_ready;
    assign command_fire = master_cmd_valid && master_cmd_ready;

    assign fifo_full = (fifo_count == FIFO_DEPTH);
    assign fifo_output = response_fifo[0];
    assign selected_stream_ready = active_client ? weight_stream_ready : data_stream_ready;
    assign discard_beat = response_error || (fifo_output[AXI_DATA_WIDTH+1:AXI_DATA_WIDTH] != 2'b00);
    assign fifo_pop = owner_active && (fifo_count != 0) && (selected_stream_ready || discard_beat);
    assign master_data_ready = !fifo_full || fifo_pop;
    assign fifo_push = master_data_valid && master_data_ready;

    assign data_stream_valid = owner_active && !active_client && (fifo_count != 0) && !discard_beat;
    assign weight_stream_valid = owner_active && active_client && (fifo_count != 0) && !discard_beat;
    assign data_stream_data = fifo_output[AXI_DATA_WIDTH-1:0];
    assign weight_stream_data = fifo_output[AXI_DATA_WIDTH-1:0];
    assign data_stream_resp = fifo_output[AXI_DATA_WIDTH+1:AXI_DATA_WIDTH];
    assign weight_stream_resp = fifo_output[AXI_DATA_WIDTH+1:AXI_DATA_WIDTH];
    assign data_stream_last = fifo_output[AXI_DATA_WIDTH+2];
    assign weight_stream_last = fifo_output[AXI_DATA_WIDTH+2];

    // Completion waits for the selected DMA to drain its CBUF write path.
    assign data_done_valid = owner_active && !active_client && master_done_valid && last_data_consumed;
    assign weight_done_valid = owner_active && active_client && master_done_valid && last_data_consumed;
    assign data_done_error = data_done_valid && response_error;
    assign weight_done_error = weight_done_valid && response_error;
    assign master_done_ready = last_data_consumed && (active_client ? weight_done_ready : data_done_ready);
    assign completion_fire = master_done_valid && master_done_ready;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            active_client <= 1'b0;
            owner_active <= 1'b0;
            last_grant <= 1'b1;
            fifo_count <= '0;
            last_data_consumed <= 1'b0;
            response_error <= 1'b0;
        end else begin
            if (command_fire) begin
                active_client <= selected_client;
                owner_active <= 1'b1;
                last_grant <= selected_client;
                last_data_consumed <= 1'b0;
                response_error <= 1'b0;
            end

            // Four 256-bit slots shift only on pop; push appends after the shift.
            if (fifo_pop) begin
                for (int slot = 0; slot < FIFO_DEPTH - 1; slot++) begin
                    response_fifo[slot] <= response_fifo[slot + 1];
                end
                if (fifo_output[AXI_DATA_WIDTH+1:AXI_DATA_WIDTH] != 0) response_error <= 1'b1;
                if (fifo_output[AXI_DATA_WIDTH+2]) begin
                    last_data_consumed <= 1'b1;
                end
            end
            if (fifo_push) response_fifo[fifo_count - (fifo_pop ? 1 : 0)] <= {master_data_last, master_data_resp, master_data};

            unique case ({fifo_push, fifo_pop})
                2'b10: fifo_count <= fifo_count + 1'b1;
                2'b01: fifo_count <= fifo_count - 1'b1;
                default: fifo_count <= fifo_count;
            endcase

            if (completion_fire) begin
                owner_active <= 1'b0;
                last_data_consumed <= 1'b0;
            end
        end
    end

    AXI_read_master #(
        .AXI_ID_WIDTH   (AXI_ID_WIDTH),
        .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH (AXI_DATA_WIDTH)
    ) u_read_master (
        .clk            (clk),
        .rst_n          (rst_n),
        .cmd_valid      (master_cmd_valid),
        .cmd_ready      (master_cmd_ready),
        .cmd_addr       (selected_address),
        .cmd_len        (selected_length),
        .data_valid     (master_data_valid),
        .data_ready     (master_data_ready),
        .data           (master_data),
        .data_last      (master_data_last),
        .data_resp      (master_data_resp),
        .done_valid     (master_done_valid),
        .done_ready     (master_done_ready),
        .m_axi_arid     (m_axi_arid),
        .m_axi_araddr   (m_axi_araddr),
        .m_axi_arlen    (m_axi_arlen),
        .m_axi_arsize   (m_axi_arsize),
        .m_axi_arburst  (m_axi_arburst),
        .m_axi_arlock   (m_axi_arlock),
        .m_axi_arcache  (m_axi_arcache),
        .m_axi_arprot   (m_axi_arprot),
        .m_axi_arqos    (m_axi_arqos),
        .m_axi_arvalid  (m_axi_arvalid),
        .m_axi_arready  (m_axi_arready),
        .m_axi_rid      (m_axi_rid),
        .m_axi_rdata    (m_axi_rdata),
        .m_axi_rresp    (m_axi_rresp),
        .m_axi_rlast    (m_axi_rlast),
        .m_axi_rvalid   (m_axi_rvalid),
        .m_axi_rready   (m_axi_rready)
    );

endmodule
