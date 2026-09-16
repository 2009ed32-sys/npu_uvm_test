class renewal_result_monitor #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_monitor;

    `uvm_component_param_utils(renewal_result_monitor #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))

    virtual renewal_result_if #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ).monitor vif;

    uvm_analysis_port #(renewal_result_item #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    )) result_port;

    longint unsigned result_count;

    function new(string name = "renewal_result_monitor", uvm_component parent = null);
        super.new(name, parent);
        result_port = new("result_port", this);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db #(virtual renewal_result_if #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH 
            ).monitor)::get(this, "", "vif", vif)) 
        begin
            `uvm_fatal("RESULT_MONITOR", "renewal_result_if was not provided through uvm_config_db")
        end
    endfunction

    task run_phase(uvm_phase phase);
        renewal_result_item #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        ) item;

        result_count = 0;

        forever begin
            @(vif.monitor_cb);

            if (!vif.monitor_cb.resetn) begin
                result_count = 0;
            end else if (
                vif.monitor_cb.delivery_valid &&
                vif.monitor_cb.delivery_ready
            ) begin
                item = renewal_result_item #(
                    MACCELL_NUM,
                    PSUM_WIDTH,
                    TAG_WIDTH
                )::type_id::create(
                    $sformatf("result_item_%0d", result_count)
                );

                item.valid_mask = vif.monitor_cb.delivery_valid_mask;
                item.data = vif.monitor_cb.delivery_data;
                item.last = vif.monitor_cb.delivery_last;
                item.debug_tag = vif.monitor_cb.delivery_tag;
                item.sample_index = result_count;
                item.sample_time = $time;

                result_port.write(item);
                result_count++;
            end
        end
    endtask

endclass
