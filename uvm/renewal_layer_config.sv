class renewal_layer_config extends uvm_object;

    `uvm_object_utils(renewal_layer_config)

    rand int unsigned input_width;
    rand int unsigned input_height;
    int unsigned input_channels;
    rand int unsigned kernel_width;
    rand int unsigned kernel_height;
    rand int unsigned output_channels;
    rand int unsigned stride_x;
    rand int unsigned stride_y;
    rand int unsigned pad_left;
    rand int unsigned pad_right;
    rand int unsigned pad_top;
    rand int unsigned pad_bottom;
    int unsigned output_width;
    int unsigned output_height;
    int unsigned words_per_position;
    int unsigned weight_kernels_per_chunk;
    int unsigned kernel_count;

    bit [31:0] data_base;
    bit [31:0] weight_base;
    rand bit [31:0] data_pattern;
    rand bit [31:0] weight_pattern;
    bit [31:0] input_words[];
    bit [31:0] weight_words[];

    constraint random_layer_config {
        input_width inside {[6:7]};
        input_height inside {[6:7]};
        kernel_width inside {[1:5]};
        kernel_height inside {[1:5]};
        output_channels inside {[1:4]};
        kernel_width <= input_width;
        kernel_height <= input_height;
        stride_x inside {[1:2]};
        stride_y inside {[1:2]};
        pad_left inside {[0:1]};
        pad_right inside {[0:1]};
        pad_top inside {[0:1]};
        pad_bottom inside {[0:1]};
        input_width + pad_left + pad_right >= kernel_width;
        input_height + pad_top + pad_bottom >= kernel_height;
        // Keep both input positions and complete kernels inside one CBUF row span.
        input_width * input_height <= 1024;
        output_channels * kernel_width * kernel_height <= 1024;
    }

    function new(string name = "renewal_layer_config");
        super.new(name);
    endfunction

    function void configure_default();
        input_width = 5;
        input_height = 5;
        input_channels = 32;
        kernel_width = 3;
        kernel_height = 3;
        output_channels = 1;
        stride_x = 1;
        stride_y = 1;
        pad_left = 0;
        pad_right = 0;
        pad_top = 0;
        pad_bottom = 0;
        data_base = 32'h0100_0000;
        weight_base = 32'h0200_0000;
        data_pattern = 32'hD000_0000;
        weight_pattern = 32'hA000_0000;
        weight_kernels_per_chunk = 1;

        finalize_config();
    endfunction

    function void configure_random();
        configure_default();
        if (!this.randomize()) begin
            `uvm_fatal("LAYER_CONFIG", "Could not randomize layer configuration")
        end
        weight_kernels_per_chunk = output_channels;
        finalize_config();
    endfunction

    function void configure_multiple_kernels();
        configure_random();
        output_channels = kernel_count;
        weight_kernels_per_chunk = 1;
        finalize_config();
    endfunction

    function void finalize_config();
        kernel_count = output_channels;
        output_width =
            ((input_width + pad_left + pad_right - kernel_width) / stride_x) + 1;
        output_height =
            ((input_height + pad_top + pad_bottom - kernel_height) / stride_y) + 1;
        words_per_position = (input_channels + 3) / 4;

        build_vectors();
    endfunction

    function void build_vectors();
        int unsigned input_word_count;
        int unsigned weight_word_count;

        input_word_count =
            input_width * input_height * words_per_position;
        weight_word_count =
            output_channels * kernel_width * kernel_height * words_per_position;

        input_words = new[input_word_count];
        weight_words = new[weight_word_count];

        foreach (input_words[index]) begin
            input_words[index] = data_pattern + index;
        end
        foreach (weight_words[index]) begin
            weight_words[index] = weight_pattern + index;
        end
    endfunction

endclass
