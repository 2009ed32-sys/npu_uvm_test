`timescale 1ns/1ps

module renewal_uvm_TB;

    import uvm_pkg::*;
    import axi_vip_pkg::*;
    import axi_vip_0_pkg::*;
    import axi_vip_1_pkg::*;
    import renewal_uvm_pkg::*;

    localparam int MACCELL_NUM = 4;
    localparam int PSUM_WIDTH = 32;
    localparam int TAG_WIDTH = 32;
    localparam int SCENARIO = 2;

    logic clk;
    logic resetn;

    axi_vip_0_mst_t control_agent;
    axi_vip_1_slv_mem_t memory_agent;

    renewal_result_if #(
        .MACCELL_NUM(MACCELL_NUM),
        .PSUM_WIDTH(PSUM_WIDTH),
        .TAG_WIDTH(TAG_WIDTH)
    ) result_if (
        .clk(clk),
        .resetn(resetn)
    );

    renewal_uvm_wrapper #(
        .MACCELL_NUM(MACCELL_NUM),
        .PSUM_WIDTH(PSUM_WIDTH),
        .TAG_WIDTH(TAG_WIDTH)
    ) u_dut (
        .clk(clk),
        .resetn(resetn),
        .delivery_valid(result_if.delivery_valid),
        .delivery_ready(result_if.delivery_ready),
        .delivery_valid_mask(result_if.delivery_valid_mask),
        .delivery_data(result_if.delivery_data),
        .delivery_tag(result_if.delivery_tag),
        .delivery_last(result_if.delivery_last)
    );

    always #10 clk = ~clk;

    // This randomized scenario must finish using only the initial CBUF loads.
    always @(posedge clk) begin
        if (resetn && ((SCENARIO == 1) || (SCENARIO == 2))) begin
            if (u_dut.u_renewal.data_refill_valid) begin
                $fatal(1, "Random no-refill layer requested a DATA refill");
            end
            if (u_dut.u_renewal.weight_cbuf_refill_req) begin
                $fatal(1, "Random no-refill layer requested a WEIGHT refill");
            end
        end
    end

    initial begin
        clk = 1'b0;
        resetn = 1'b0;
        result_if.delivery_ready = 1'b1;
        repeat (20) @(posedge clk);
        resetn = 1'b1;
    end

    initial begin
        control_agent = new(
            "Renewal CSB AXI4-Lite master agent",
            u_dut.u_control_vip.inst.IF
        );
        control_agent.set_agent_tag("CONTROL_MASTER_VIP");
        control_agent.set_verbosity(0);
        control_agent.start_master();

        memory_agent = new(
            "Renewal DDR AXI slave memory agent",
            u_dut.u_memory_vip.inst.IF
        );
        memory_agent.set_agent_tag("MEMORY_SLAVE_VIP");
        memory_agent.set_verbosity(0);
        memory_agent.start_slave();
        memory_agent.mem_model.set_memory_fill_policy(
            XIL_AXI_MEMORY_FILL_FIXED
        );
        memory_agent.mem_model.set_default_memory_value(32'h0000_0000);

        uvm_config_db #(axi_vip_0_mst_t)::set(
            null,
            "*",
            "control_agent",
            control_agent
        );
        uvm_config_db #(axi_vip_1_slv_mem_t)::set(
            null,
            "*",
            "memory_agent",
            memory_agent
        );
        uvm_config_db #(virtual renewal_result_if #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        ).monitor)::set(null, "*", "vif", result_if);
        uvm_config_db #(int)::set(null, "uvm_test_top", "scenario", SCENARIO);
        run_test("renewal_base_test");
    end

endmodule
