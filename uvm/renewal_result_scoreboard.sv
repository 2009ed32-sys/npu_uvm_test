class renewal_result_scoreboard #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_scoreboard;

    `uvm_component_param_utils(renewal_result_scoreboard #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))

    uvm_tlm_analysis_fifo #(renewal_result_item #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    )) expected_fifo;
    uvm_tlm_analysis_fifo #(renewal_result_item #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    )) actual_fifo;

    renewal_layer_config layer_config;
    logic [(MACCELL_NUM*PSUM_WIDTH)-1:0] expected_results[$];
    logic [(MACCELL_NUM*PSUM_WIDTH)-1:0] actual_results[$];

    longint unsigned compared_count;
    longint unsigned mismatch_count;
    longint unsigned first_mismatch_index;
    time first_mismatch_time;
    bit comparison_complete;
    uvm_event comparison_done;

    function new(
        string name = "renewal_result_scoreboard",
        uvm_component parent = null
    );
        super.new(name, parent);
        comparison_done = new("comparison_done");
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        expected_fifo = new("expected_fifo", this);
        actual_fifo = new("actual_fifo", this);
    endfunction

    task run_phase(uvm_phase phase);
        renewal_result_item #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        ) expected_item;
        renewal_result_item #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        ) actual_item;

        compared_count = 0;
        mismatch_count = 0;
        first_mismatch_index = 0;
        first_mismatch_time = 0;
        comparison_complete = 1'b0;

        forever begin
            expected_fifo.get(expected_item);
            actual_fifo.get(actual_item);
            expected_results.push_back(expected_item.data);
            actual_results.push_back(actual_item.data);

            if (actual_item.valid_mask !== expected_item.valid_mask ||
                actual_item.data !== expected_item.data ||
                actual_item.last !== expected_item.last) begin
                if (mismatch_count == 0) begin
                    first_mismatch_index = compared_count;
                    first_mismatch_time = $time;
                end
                mismatch_count++;
                `uvm_error(
                    "RESULT_SCOREBOARD",
                    $sformatf(
                        "Mismatch compare_time=%0t index=%0d expected_time=%0t expected(mask=%h data=%h last=%0b) actual_time=%0t actual(mask=%h data=%h last=%0b tag=%h)",
                        $time,
                        compared_count,
                        expected_item.sample_time,
                        expected_item.valid_mask,
                        expected_item.data,
                        expected_item.last,
                        actual_item.sample_time,
                        actual_item.valid_mask,
                        actual_item.data,
                        actual_item.last,
                        actual_item.debug_tag
                    )
                )
            end else begin
                `uvm_info(
                    "RESULT_SCOREBOARD",
                    $sformatf(
                        "PASS index=%0d mask=%h data=%h last=%0b",
                        compared_count,
                        actual_item.valid_mask,
                        actual_item.data,
                        actual_item.last
                    ),
                    UVM_MEDIUM
                )
            end

            compared_count++;
            if (expected_item.last) begin
                comparison_complete = 1'b1;
                comparison_done.trigger();
            end
        end
    endtask

    function void check_phase(uvm_phase phase);
        super.check_phase(phase);

        if (mismatch_count != 0) begin
            `uvm_error(
                "RESULT_SCOREBOARD",
                $sformatf("Detected %0d result mismatch(es)", mismatch_count)
            )
        end
        if (expected_fifo.used() != 0 || actual_fifo.used() != 0) begin
            `uvm_error(
                "RESULT_SCOREBOARD",
                $sformatf(
                    "Unmatched transactions remain: expected=%0d actual=%0d",
                    expected_fifo.used(),
                    actual_fifo.used()
                )
            )
        end
    endfunction

    // Each DDR word contains four INT8 channels, with channel 0 in the low byte.
    function string format_channels(input bit [31:0] words[], input int unsigned word_base);
        string values;
        bit [31:0] packed_word;
        int signed element;

        values = "";
        for (int channel = 0; channel < layer_config.input_channels; channel++) begin
            packed_word = words[word_base + (channel / 4)];
            element = $signed(packed_word[((channel % 4) * 8)+:8]);
            values = {values, $sformatf("%s%0d", (channel == 0) ? "" : ",", element)};
        end
        return values;
    endfunction

    function void report_matrices();
        int unsigned word_base;
        int unsigned kernel_position_count;
        int unsigned output_channel_groups;
        int unsigned result_index;
        int unsigned cell_index;
        logic [(MACCELL_NUM*PSUM_WIDTH)-1:0] packed_result;
        logic [PSUM_WIDTH-1:0] result_value;
        string actual_row;
        string expected_row;

        if (layer_config == null) begin
            `uvm_error("RESULT_SCOREBOARD", "Layer configuration is missing from matrix report")
            return;
        end

        `uvm_info("LAYER_MATRIX", $sformatf("INPUT %0dx%0dx%0d (y,x,channel; signed INT8)",
            layer_config.input_width, layer_config.input_height, layer_config.input_channels), UVM_NONE)
        for (int y = 0; y < layer_config.input_height; y++) begin
            for (int x = 0; x < layer_config.input_width; x++) begin
                word_base = (y * layer_config.input_width + x) * layer_config.words_per_position;
                `uvm_info("LAYER_MATRIX", $sformatf("input[y=%0d,x=%0d] = [%s]", y, x,
                    format_channels(layer_config.input_words, word_base)), UVM_NONE)
            end
        end

        kernel_position_count = layer_config.kernel_width * layer_config.kernel_height;
        `uvm_info("LAYER_MATRIX", $sformatf("WEIGHT count=%0d size=%0dx%0dx%0d (output_channel,y,x,input_channel; signed INT8)",
            layer_config.kernel_count, layer_config.kernel_width, layer_config.kernel_height,
            layer_config.input_channels), UVM_NONE)
        for (int output_channel = 0; output_channel < layer_config.output_channels; output_channel++) begin
            for (int y = 0; y < layer_config.kernel_height; y++) begin
                for (int x = 0; x < layer_config.kernel_width; x++) begin
                    word_base = (output_channel * kernel_position_count + y * layer_config.kernel_width + x) *
                        layer_config.words_per_position;
                    `uvm_info("LAYER_MATRIX", $sformatf("weight[oc=%0d,y=%0d,x=%0d] = [%s]",
                        output_channel, y, x, format_channels(layer_config.weight_words, word_base)), UVM_NONE)
                end
            end
        end

        output_channel_groups = (layer_config.output_channels + MACCELL_NUM - 1) / MACCELL_NUM;
        `uvm_info("LAYER_MATRIX", $sformatf("RESULT %0dx%0dx%0d (output_channel,y,x; signed %0d-bit)",
            layer_config.output_width, layer_config.output_height, layer_config.output_channels,
            PSUM_WIDTH), UVM_NONE)
        for (int output_channel = 0; output_channel < layer_config.output_channels; output_channel++) begin
            cell_index = output_channel % MACCELL_NUM;
            for (int y = 0; y < layer_config.output_height; y++) begin
                actual_row = "";
                expected_row = "";
                for (int x = 0; x < layer_config.output_width; x++) begin
                    result_index = (y * layer_config.output_width + x) * output_channel_groups +
                        (output_channel / MACCELL_NUM);
                    if (result_index < actual_results.size()) begin
                        packed_result = actual_results[result_index];
                        result_value = packed_result[(cell_index * PSUM_WIDTH)+:PSUM_WIDTH];
                        actual_row = {actual_row, $sformatf("%s%0d", (x == 0) ? "" : ",", $signed(result_value))};
                    end else begin
                        actual_row = {actual_row, (x == 0) ? "missing" : ",missing"};
                    end
                    if (result_index < expected_results.size()) begin
                        packed_result = expected_results[result_index];
                        result_value = packed_result[(cell_index * PSUM_WIDTH)+:PSUM_WIDTH];
                        expected_row = {expected_row, $sformatf("%s%0d", (x == 0) ? "" : ",", $signed(result_value))};
                    end else begin
                        expected_row = {expected_row, (x == 0) ? "missing" : ",missing"};
                    end
                end
                `uvm_info("LAYER_MATRIX", $sformatf("result[oc=%0d,y=%0d] actual=[%s] expected=[%s]",
                    output_channel, y, actual_row, expected_row), UVM_NONE)
            end
        end
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);

        if (mismatch_count == 0 &&
            expected_fifo.used() == 0 &&
            actual_fifo.used() == 0) begin
            `uvm_info(
                "RESULT_SCOREBOARD",
                $sformatf("TEST PASS: compared=%0d", compared_count),
                UVM_NONE
            )
        end else begin
            `uvm_info(
                "RESULT_SCOREBOARD",
                $sformatf(
                    "TEST FAIL: compared=%0d mismatches=%0d first_mismatch_index=%0d first_mismatch_time=%0t",
                    compared_count,
                    mismatch_count,
                    first_mismatch_index,
                    first_mismatch_time
                ),
                UVM_NONE
            )
        end
        report_matrices();
    endfunction

endclass
