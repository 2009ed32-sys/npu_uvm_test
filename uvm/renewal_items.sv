class renewal_result_item #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_sequence_item;

    logic [MACCELL_NUM-1:0]                  valid_mask;
    logic [(MACCELL_NUM*PSUM_WIDTH)-1:0]     data;
    bit                                      last;
    logic [TAG_WIDTH-1:0]                    debug_tag;
    longint unsigned                         sample_index;
    time                                     sample_time;

    `uvm_object_param_utils_begin(renewal_result_item #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))
        `uvm_field_int(valid_mask, UVM_HEX)
        `uvm_field_int(data, UVM_HEX)
        `uvm_field_int(last, UVM_DEFAULT)
        `uvm_field_int(debug_tag, UVM_HEX | UVM_NOCOMPARE)
        `uvm_field_int(sample_index, UVM_DEC | UVM_NOCOMPARE)
        `uvm_field_int(sample_time, UVM_TIME | UVM_NOCOMPARE)
    `uvm_object_utils_end

    function new(string name = "renewal_result_item");
        super.new(name);
    endfunction

endclass
