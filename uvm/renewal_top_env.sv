class renewal_top_env #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_env;

    `uvm_component_param_utils(renewal_top_env #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))

    axi_vip_0_mst_t control_agent;
    axi_vip_1_slv_mem_t memory_agent;
    renewal_layer_config layer_config;
    renewal_virtual_sequencer virtual_sequencer;

    renewal_convolution_predictor #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ) predictor;
    renewal_result_scoreboard #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ) scoreboard;

    renewal_env #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ) result_env;

    function new(string name = "renewal_top_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db #(axi_vip_0_mst_t)::get(
            this,
            "",
            "control_agent",
            control_agent
        )) begin
            `uvm_fatal("TOP_ENV", "AXI control master VIP agent was not provided")
        end

        if (!uvm_config_db #(axi_vip_1_slv_mem_t)::get(
            this,
            "",
            "memory_agent",
            memory_agent
        )) begin
            `uvm_fatal("TOP_ENV", "AXI memory slave VIP agent was not provided")
        end

        if (!uvm_config_db #(renewal_layer_config)::get(
            this,
            "",
            "layer_config",
            layer_config
        )) begin
            `uvm_fatal("TOP_ENV", "Layer configuration was not provided")
        end

        virtual_sequencer = renewal_virtual_sequencer::type_id::create(
            "virtual_sequencer",
            this
        );

        predictor = renewal_convolution_predictor #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        )::type_id::create("predictor", this);
        scoreboard = renewal_result_scoreboard #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        )::type_id::create("scoreboard", this);

        result_env = renewal_env #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        )::type_id::create("result_env", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        virtual_sequencer.control_agent = control_agent;
        virtual_sequencer.memory_agent = memory_agent;
        virtual_sequencer.layer_config = layer_config;
        predictor.layer_config = layer_config;
        scoreboard.layer_config = layer_config;
        predictor.expected_port.connect(scoreboard.expected_fifo.analysis_export);
        result_env.result_agent.monitor.result_port.connect(
            scoreboard.actual_fifo.analysis_export
        );
    endfunction

endclass
