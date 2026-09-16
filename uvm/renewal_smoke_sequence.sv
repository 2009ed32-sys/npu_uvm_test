class renewal_smoke_sequence extends uvm_sequence #(uvm_sequence_item);

    `uvm_object_utils(renewal_smoke_sequence)
    `uvm_declare_p_sequencer(renewal_virtual_sequencer)

    function new(string name = "renewal_smoke_sequence");
        super.new(name);
    endfunction

    task automatic axi_write32(
        input xil_axi_ulong address,
        input bit [31:0] data
    );
        bit [63:0] payload;
        xil_axi_resp_t response;

        payload = 64'd0;
        payload[31:0] = data;
        p_sequencer.control_agent.AXI4LITE_WRITE_BURST(
            address,
            3'b000,
            payload,
            response
        );

        if (response != XIL_AXI_RESP_OKAY) begin
            `uvm_fatal(
                "SMOKE_SEQUENCE",
                $sformatf(
                    "CSB write failed: address=0x%08h data=0x%08h response=%0d",
                    address,
                    data,
                    response
                )
            )
        end
    endtask

    task automatic axi_read32(
        input  xil_axi_ulong address,
        output bit [31:0] data
    );
        bit [63:0] payload;
        xil_axi_resp_t response;

        payload = 64'd0;
        p_sequencer.control_agent.AXI4LITE_READ_BURST(
            address,
            3'b000,
            payload,
            response
        );
        data = payload[31:0];

        if (response != XIL_AXI_RESP_OKAY) begin
            `uvm_fatal(
                "SMOKE_SEQUENCE",
                $sformatf(
                    "CSB read failed: address=0x%08h response=%0d",
                    address,
                    response
                )
            )
        end
    endtask

    task automatic preload_memory();
        renewal_layer_config layer_config;

        layer_config = p_sequencer.layer_config;
        foreach (layer_config.input_words[index]) begin
            p_sequencer.memory_agent.mem_model.backdoor_memory_write(
                layer_config.data_base + (index * 4),
                layer_config.input_words[index],
                4'hF
            );
        end

        foreach (layer_config.weight_words[index]) begin
            p_sequencer.memory_agent.mem_model.backdoor_memory_write(
                layer_config.weight_base + (index * 4),
                layer_config.weight_words[index],
                4'hF
            );
        end
    endtask

    task automatic program_operation();
        renewal_layer_config layer_config;
        bit [31:0] pointer_value;
        bit [31:0] packed_value;

        layer_config = p_sequencer.layer_config;

        axi_read32(32'h0000_007c, pointer_value);
        axi_write32(32'h0000_007c, {31'd0, pointer_value[16]});

        axi_write32(32'h0000_0008, layer_config.input_width);
        axi_write32(32'h0000_000c, layer_config.input_height);
        axi_write32(32'h0000_0010, layer_config.input_channels);
        axi_write32(32'h0000_0018, layer_config.data_base);
        axi_write32(32'h0000_001c, layer_config.kernel_width);
        axi_write32(32'h0000_0020, layer_config.kernel_height);
        axi_write32(32'h0000_0024, layer_config.input_channels);
        axi_write32(32'h0000_002c, layer_config.weight_base);

        packed_value = {
            layer_config.input_height[15:0],
            layer_config.input_width[15:0]
        };
        axi_write32(32'h0000_0044, packed_value);
        axi_write32(32'h0000_0048, layer_config.input_channels);

        packed_value = {
            layer_config.kernel_height[15:0],
            layer_config.kernel_width[15:0]
        };
        axi_write32(32'h0000_004c, packed_value);

        packed_value = {
            layer_config.stride_y[15:0],
            layer_config.stride_x[15:0]
        };
        axi_write32(32'h0000_0050, packed_value);

        packed_value = {
            layer_config.output_height[15:0],
            layer_config.output_width[15:0]
        };
        axi_write32(32'h0000_0054, packed_value);
        axi_write32(32'h0000_0058, layer_config.output_channels);

        packed_value = {
            layer_config.pad_bottom[7:0],
            layer_config.pad_top[7:0],
            layer_config.pad_right[7:0],
            layer_config.pad_left[7:0]
        };
        axi_write32(32'h0000_0080, packed_value);
        axi_write32(
            32'h0000_0084,
            layer_config.weight_kernels_per_chunk
        );

        packed_value = {
            layer_config.output_height[15:0],
            layer_config.output_width[15:0]
        };
        axi_write32(32'h0000_0064, packed_value);
        axi_write32(32'h0000_0068, layer_config.output_channels);
        axi_write32(32'h0000_006c, 32'd0);

        axi_write32(32'h0000_005c, 32'h0000_0001);
        axi_write32(32'h0000_0000, 32'h0000_0003);
        axi_write32(32'h0000_0030, 32'h0000_0001);
    endtask

    task body();
        if (p_sequencer == null ||
            p_sequencer.control_agent == null ||
            p_sequencer.memory_agent == null ||
            p_sequencer.layer_config == null) begin
            `uvm_fatal(
                "SMOKE_SEQUENCE",
                "Virtual sequencer configuration is incomplete"
            )
        end

        preload_memory();
        program_operation();
    endtask

endclass
