`timescale 1ns/1ps

// Read-only, aligned INCR adapter: <=32 wide beats become <=256 narrow beats.
module AXI_read_width_adapter (
    input logic clk, rst_n,
    input logic s_arvalid,
    output logic s_arready,
    input logic [7:0] s_arlen,
    output logic [255:0] s_rdata,
    output logic [1:0] s_rresp,
    output logic s_rlast, s_rvalid,
    input logic s_rready,
    output logic m_arvalid,
    input logic m_arready,
    output logic [7:0] m_arlen,
    input logic [31:0] m_rdata,
    input logic [1:0] m_rresp,
    input logic m_rlast, m_rvalid,
    output logic m_rready
);
    logic busy;
    logic [2:0] word_index;
    logic [1:0] merged_resp;
    logic [1:0] next_resp;
    logic read_fire;

    assign m_arvalid = s_arvalid && !busy;
    assign s_arready = m_arready && !busy;
    assign m_arlen = ((9'(s_arlen) + 1) << 3) - 1;
    assign m_rready = busy && (!s_rvalid || s_rready);
    assign read_fire = m_rvalid && m_rready;
    assign next_resp = (m_rresp > merged_resp) ? m_rresp : merged_resp;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            busy <= 0;
            word_index <= 0;
            merged_resp <= 0;
            s_rdata <= 0;
            s_rresp <= 0;
            s_rlast <= 0;
            s_rvalid <= 0;
        end else begin
            if (s_arvalid && s_arready) begin
                busy <= 1;
                word_index <= 0;
                merged_resp <= 0;
            end
            if (s_rvalid && s_rready) begin
                s_rvalid <= 0;
                if (s_rlast) busy <= 0;
            end
            if (read_fire) begin
                s_rdata[word_index * 32 +: 32] <= m_rdata;
                word_index <= word_index + 1'b1;
                merged_resp <= next_resp;
                if (word_index == 7) begin
                    s_rresp <= next_resp;
                    s_rlast <= m_rlast;
                    s_rvalid <= 1;
                    merged_resp <= 0;
                end
            end
        end
    end
endmodule
