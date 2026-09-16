class renewal_convolution_predictor #(
    int MACCELL_NUM = 4,
    int PSUM_WIDTH = 32,
    int TAG_WIDTH = 32
) extends uvm_component;

    `uvm_component_param_utils(renewal_convolution_predictor #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    ))

    renewal_layer_config layer_config;
    uvm_analysis_port #(renewal_result_item #(
        MACCELL_NUM,
        PSUM_WIDTH,
        TAG_WIDTH
    )) expected_port;

    function new(
        string name = "renewal_convolution_predictor",
        uvm_component parent = null
    );
        super.new(name, parent);
        expected_port = new("expected_port", this);
    endfunction

    function automatic integer signed_byte(input bit [7:0] value);
        return $signed(value);
    endfunction

    task run_phase(uvm_phase phase);
        int unsigned output_channel_groups;
        int unsigned kernel_position_count;
        int unsigned result_index;
        int signed input_x;
        int signed input_y;
        int signed data_value;
        int signed weight_value;
        longint signed accumulator;
        int unsigned data_position;
        int unsigned kernel_position;
        int unsigned input_word_index;
        int unsigned weight_word_index;
        int unsigned output_channel;
        bit [31:0] data_word;
        bit [31:0] weight_word;
        renewal_result_item #(
            MACCELL_NUM,
            PSUM_WIDTH,
            TAG_WIDTH
        ) expected_item;

        if (layer_config == null) begin
            `uvm_fatal("PREDICTOR", "Layer configuration was not provided")
        end

        output_channel_groups =
            (layer_config.output_channels + MACCELL_NUM - 1) / MACCELL_NUM;
        kernel_position_count =
            layer_config.kernel_width * layer_config.kernel_height;
        result_index = 0;

        for (int unsigned output_y = 0;
             output_y < layer_config.output_height;
             output_y++) begin
            for (int unsigned output_x = 0;
                 output_x < layer_config.output_width;
                 output_x++) begin
                for (int unsigned output_group = 0;
                     output_group < output_channel_groups;
                     output_group++) begin
                    expected_item = renewal_result_item #(
                        MACCELL_NUM,
                        PSUM_WIDTH,
                        TAG_WIDTH
                    )::type_id::create(
                        $sformatf("expected_item_%0d", result_index)
                    );
                    expected_item.valid_mask = '0;
                    expected_item.data = '0;

                    for (int unsigned cell_index = 0;
                         cell_index < MACCELL_NUM;
                         cell_index++) begin
                        output_channel =
                            output_group * MACCELL_NUM + cell_index;
                        if (output_channel < layer_config.output_channels) begin
                            accumulator = 0;
                            expected_item.valid_mask[cell_index] = 1'b1;

                            for (int unsigned kernel_y = 0;
                                 kernel_y < layer_config.kernel_height;
                                 kernel_y++) begin
                                for (int unsigned kernel_x = 0;
                                     kernel_x < layer_config.kernel_width;
                                     kernel_x++) begin
                                    input_x =
                                        output_x * layer_config.stride_x +
                                        kernel_x - layer_config.pad_left;
                                    input_y =
                                        output_y * layer_config.stride_y +
                                        kernel_y - layer_config.pad_top;
                                    kernel_position =
                                        kernel_y * layer_config.kernel_width +
                                        kernel_x;

                                    if (input_x >= 0 &&
                                        input_x < layer_config.input_width &&
                                        input_y >= 0 &&
                                        input_y < layer_config.input_height) begin
                                        data_position =
                                            input_y * layer_config.input_width +
                                            input_x;

                                        for (int unsigned channel = 0;
                                             channel < layer_config.input_channels;
                                             channel++) begin
                                            input_word_index =
                                                data_position *
                                                layer_config.words_per_position +
                                                (channel / 4);
                                            weight_word_index =
                                                (output_channel *
                                                 kernel_position_count +
                                                 kernel_position) *
                                                layer_config.words_per_position +
                                                (channel / 4);
                                            data_word =
                                                layer_config.input_words[
                                                    input_word_index
                                                ];
                                            weight_word =
                                                layer_config.weight_words[
                                                    weight_word_index
                                                ];
                                            data_value = signed_byte(
                                                data_word[
                                                    ((channel % 4) * 8)+:8
                                                ]
                                            );
                                            weight_value = signed_byte(
                                                weight_word[
                                                    ((channel % 4) * 8)+:8
                                                ]
                                            );
                                            accumulator +=
                                                data_value * weight_value;
                                        end
                                    end
                                end
                            end

                            expected_item.data[
                                (cell_index*PSUM_WIDTH)+:PSUM_WIDTH
                            ] = accumulator;
                        end
                    end

                    expected_item.last =
                        (result_index + 1) ==
                        (layer_config.output_width *
                         layer_config.output_height *
                         output_channel_groups);
                    expected_item.debug_tag =
                        ((result_index + 1) * kernel_position_count) - 1;
                    expected_item.sample_index = result_index;
                    expected_item.sample_time = $time;
                    expected_port.write(expected_item);
                    result_index++;
                end
            end
        end
    endtask

endclass
