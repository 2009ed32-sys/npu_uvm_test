class renewal_result_agent #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_agent;

    `uvm_component_param_utils(renewal_result_agent #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))

    renewal_result_monitor #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ) monitor;

    function new(string name = "renewal_result_agent", uvm_component parent = null);
        super.new(name, parent);
        is_active = UVM_PASSIVE;
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        monitor = renewal_result_monitor #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        )::type_id::create("monitor", this);
    endfunction

endclass
