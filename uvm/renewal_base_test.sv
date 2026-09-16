class renewal_base_test extends uvm_test;

    `uvm_component_utils(renewal_base_test)

    renewal_top_env top_env;
    renewal_layer_config layer_config;
    virtual renewal_result_if #(4, 32, 32).monitor result_vif;
    int scenario;

    function new(string name = "renewal_base_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db #(int)::get(this, "", "scenario", scenario)) begin
            `uvm_fatal("BASE_TEST", "Scenario was not provided")
        end
        layer_config = renewal_layer_config::type_id::create("layer_config");
        if (scenario == 0) begin
            layer_config.configure_default();
        end else if (scenario == 1) begin
            layer_config.configure_random();
        end else if (scenario == 2) begin
            layer_config.configure_random();
        end else begin
            `uvm_fatal("BASE_TEST", $sformatf("Unsupported scenario %0d", scenario))
        end
        `uvm_info(
            "BASE_TEST",
            $sformatf(
                "scenario=%0d input=%0dx%0dx%0d kernel=%0dx%0d kernel_count=%0d output=%0dx%0dx%0d stride=%0dx%0d pad=%0d,%0d,%0d,%0d data_pattern=%08h weight_pattern=%08h",
                scenario,
                layer_config.input_width,
                layer_config.input_height,
                layer_config.input_channels,
                layer_config.kernel_width,
                layer_config.kernel_height,
                layer_config.kernel_count,
                layer_config.output_width,
                layer_config.output_height,
                layer_config.output_channels,
                layer_config.stride_x,
                layer_config.stride_y,
                layer_config.pad_left,
                layer_config.pad_right,
                layer_config.pad_top,
                layer_config.pad_bottom,
                layer_config.data_pattern,
                layer_config.weight_pattern
            ),
            UVM_LOW
        )
        if (!uvm_config_db #(virtual renewal_result_if #(
            4,
            32,
            32
        ).monitor)::get(this, "", "vif", result_vif)) begin
            `uvm_fatal("BASE_TEST", "Result interface was not provided")
        end
        uvm_config_db #(renewal_layer_config)::set(
            this,
            "top_env",
            "layer_config",
            layer_config
        );
        top_env = renewal_top_env::type_id::create("top_env", this);
    endfunction

    task run_phase(uvm_phase phase);
        renewal_smoke_sequence smoke_sequence;
        bit timeout_expired;

        phase.raise_objection(this);

        do begin
            @(result_vif.monitor_cb);
        end while (!result_vif.monitor_cb.resetn);

        smoke_sequence = renewal_smoke_sequence::type_id::create(
            "smoke_sequence"
        );
        smoke_sequence.start(top_env.virtual_sequencer);

        timeout_expired = 1'b0;
        fork
            begin
                if (!top_env.scoreboard.comparison_complete) begin
                    top_env.scoreboard.comparison_done.wait_trigger();
                end
            end
            begin
                #10ms;
                timeout_expired = 1'b1;
            end
        join_any
        disable fork;

        if (timeout_expired &&
            !top_env.scoreboard.comparison_complete) begin
            `uvm_fatal(
                "BASE_TEST",
                "Timed out while waiting for the final DUT result"
            )
        end

        `uvm_info(
            "BASE_TEST",
            $sformatf(
                "Completed %0d comparison(s), mismatches=%0d",
                top_env.scoreboard.compared_count,
                top_env.scoreboard.mismatch_count
            ),
            UVM_LOW
        )

        phase.drop_objection(this);
    endtask

endclass
