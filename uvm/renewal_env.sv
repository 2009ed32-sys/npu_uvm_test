class renewal_env #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_env;

    `uvm_component_param_utils(renewal_env #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))

    renewal_result_agent #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ) result_agent;

    function new(string name = "renewal_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        uvm_config_db #(uvm_active_passive_enum)::set(
            this,
            "result_agent",
            "is_active",
            UVM_PASSIVE
        );

        result_agent = renewal_result_agent #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        )::type_id::create("result_agent", this);
    endfunction

endclass
