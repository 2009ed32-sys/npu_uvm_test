`timescale 1ns/1ps

module AXI_read_master #(
    parameter int AXI_ID_WIDTH   = 1,
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_DATA_WIDTH = 256
) (
    input  logic                        clk,
    input  logic                        rst_n,

    input  logic                        cmd_valid,
    output logic                        cmd_ready,
    input  logic [AXI_ADDR_WIDTH-1:0]   cmd_addr,
    input  logic [7:0]                  cmd_len,

    output logic                        data_valid,
    input  logic                        data_ready,
    output logic [AXI_DATA_WIDTH-1:0]   data,
    output logic                        data_last,
    output logic [1:0]                  data_resp,

    output logic                        done_valid,
    input  logic                        done_ready,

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

    typedef enum logic [2:0] {
        S_IDLE,
        S_SEND_AR,
        S_READ,
        S_DRAIN_LAST,
        S_DONE
    } state_t;

    state_t state;

    logic [AXI_ADDR_WIDTH-1:0] command_address;
    logic [7:0] command_length;
    logic [7:0] beat_count;
    logic command_fire;
    logic address_fire;
    logic read_fire;
    logic data_fire;
    logic done_fire;
    logic expected_last;

    assign cmd_ready = (state == S_IDLE);
    assign command_fire = cmd_valid && cmd_ready;
    assign address_fire = m_axi_arvalid && m_axi_arready;
    assign read_fire = m_axi_rvalid && m_axi_rready;
    assign data_fire = data_valid && data_ready;
    assign done_fire = done_valid && done_ready;
    assign expected_last = (beat_count == command_length);

    assign m_axi_arid = '0;
    assign m_axi_araddr = command_address;
    assign m_axi_arlen = command_length;
    assign m_axi_arsize = $clog2(AXI_DATA_WIDTH / 8);
    assign m_axi_arburst = 2'b01;
    assign m_axi_arlock = 1'b0;
    assign m_axi_arcache = 4'b0010;
    assign m_axi_arprot = 3'b000;
    assign m_axi_arqos = 4'b0000;
    assign m_axi_arvalid = (state == S_SEND_AR);

    // One-entry elastic buffer separates AXI R and arbiter handshakes.
    assign m_axi_rready = (state == S_READ) && (!data_valid || data_ready);
    assign done_valid = (state == S_DONE);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            command_address <= '0;
            command_length <= '0;
            beat_count <= '0;
            data_valid <= 1'b0;
            data <= '0;
            data_last <= 1'b0;
            data_resp <= 2'b00;
        end else begin
            if (read_fire) begin
                data <= m_axi_rdata;
                data_resp <= m_axi_rresp;
                data_last <= expected_last;
                data_valid <= 1'b1;
            end else if (data_fire) begin
                data_valid <= 1'b0;
            end

            unique case (state)
                S_IDLE: begin
                    beat_count <= '0;
                    data_valid <= 1'b0;
                    data_last <= 1'b0;
                    data_resp <= 2'b00;
                    if (command_fire) begin
                        command_address <= cmd_addr;
                        command_length <= cmd_len;
                        state <= S_SEND_AR;
                    end
                end

                S_SEND_AR: begin
                    if (address_fire) begin
                        state <= S_READ;
                    end
                end

                S_READ: begin
                    if (read_fire) begin
                        if (expected_last) begin
                            state <= S_DRAIN_LAST;
                        end else begin
                            beat_count <= beat_count + 1'b1;
                        end
                    end
                end

                S_DRAIN_LAST: begin
                    if (data_fire && data_last) begin
                        state <= S_DONE;
                    end
                end

                S_DONE: begin
                    if (done_fire) begin
                        state <= S_IDLE;
                    end
                end

                default: begin
                    state <= S_IDLE;
                    data_valid <= 1'b0;
                end
            endcase
        end
    end

    // RRESP travels with each accepted beat; the packetizer discards error data.
    // RID and RLAST consistency checks are intentionally deferred.
    logic unused_response_signals;
    assign unused_response_signals = ^{m_axi_rid, m_axi_rlast};

endmodule
