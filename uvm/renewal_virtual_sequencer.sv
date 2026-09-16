class renewal_virtual_sequencer extends uvm_sequencer #(uvm_sequence_item);

    `uvm_component_utils(renewal_virtual_sequencer)

    axi_vip_0_mst_t control_agent;
    axi_vip_1_slv_mem_t memory_agent;
    renewal_layer_config layer_config;

    function new(
        string name = "renewal_virtual_sequencer",
        uvm_component parent = null
    );
        super.new(name, parent);
    endfunction

endclass
