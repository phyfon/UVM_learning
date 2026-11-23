class counter_coverage extends uvm_subscriber #(counter_transaction);
    `uvm_component_utils(counter_coverage)

    localparam bit [1:0] OP_RESET = 2'd0;
    localparam bit [1:0] OP_CLEAR = 2'd1;
    localparam bit [1:0] OP_COUNT = 2'd2;
    localparam bit [1:0] OP_HOLD  = 2'd3;

    localparam bit [2:0] TR_RESET = 3'd0;
    localparam bit [2:0] TR_CLEAR = 3'd1;
    localparam bit [2:0] TR_INC   = 3'd2;
    localparam bit [2:0] TR_WRAP  = 3'd3;
    localparam bit [2:0] TR_HOLD  = 3'd4;

    int unsigned samples = 0;
    int unsigned reset_samples = 0;
    int unsigned clear_samples = 0;
    int unsigned count_samples = 0;
    int unsigned hold_samples = 0;
    int unsigned wrap_samples = 0;

    bit [3:0] previous_count = '0;

    covergroup counter_cg with function sample(
        bit [1:0] operation,
        bit [3:0] threshold,
        bit [3:0] observed_count,
        bit observed_overflow,
        bit [2:0] transition,
        bit reset_with_controls,
        bit clear_with_enable
    );
        option.per_instance = 1;

        cp_operation: coverpoint operation {
            bins reset = {OP_RESET};
            bins clear = {OP_CLEAR};
            bins counting = {OP_COUNT};
            bins holding = {OP_HOLD};
        }

        cp_threshold: coverpoint threshold {
            bins zero = {0};
            bins one = {1};
            bins small_ = {[2:4]};
            bins medium_ = {[5:10]};
            bins high = {[11:14]};
            bins maximum = {15};
        }

        cp_count: coverpoint observed_count {
            bins every_count[] = {[0:15]};
        }

        cp_overflow: coverpoint observed_overflow {
            bins low = {0};
            bins high = {1};
        }

        cp_transition: coverpoint transition {
            bins reset = {TR_RESET};
            bins clear = {TR_CLEAR};
            bins increment = {TR_INC};
            bins wrap = {TR_WRAP};
            bins hold = {TR_HOLD};
        }

        cp_reset_priority: coverpoint reset_with_controls iff (operation == OP_RESET) {
            bins reset_without_competing_controls = {0};
            bins reset_overrides_controls = {1};
        }

        cp_clear_priority: coverpoint clear_with_enable iff (operation == OP_CLEAR) {
            bins clear_without_enable = {0};
            bins clear_overrides_enable = {1};
        }

        cx_operation_overflow: cross cp_operation, cp_overflow {
            // reset is asynchronous and always clears overflow_flag
            ignore_bins reset_cannot_overflow =
                binsof(cp_operation) intersect {OP_RESET} &&
                binsof(cp_overflow) intersect {1};
        }
    endgroup

    function new(string name = "counter_coverage", uvm_component parent = null);
        super.new(name, parent);
        counter_cg = new();
    endfunction

    virtual function void write(counter_transaction t);
	counter_transaction tr;
        bit [1:0] op;
        bit [2:0] transition;
        bit reset_priority;
        bit clear_priority;
	tr = t;

        if (!tr.nRST) begin
            op = OP_RESET;
            transition = TR_RESET;
            reset_samples++;
        end
        else if (tr.clear) begin
            op = OP_CLEAR;
            transition = TR_CLEAR;
            clear_samples++;
        end
        else if (tr.count_enable) begin
            op = OP_COUNT;
            count_samples++;
            if (int'(previous_count) + 1 > int'(tr.overflow_val)) begin
                transition = TR_WRAP;
                wrap_samples++;
            end
            else begin
                transition = TR_INC;
            end
        end
        else begin
            op = OP_HOLD;
            transition = TR_HOLD;
            hold_samples++;
        end

        reset_priority = (!tr.nRST && (tr.clear || tr.count_enable));
        clear_priority = (tr.nRST && tr.clear && tr.count_enable);

        counter_cg.sample(op, tr.overflow_val, tr.count_out, tr.overflow_flag,
                          transition, reset_priority, clear_priority);
        previous_count = tr.count_out;
        samples++;
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("COV_REPORT", $sformatf(
            "samples=%0d reset=%0d clear=%0d count=%0d hold=%0d wraps=%0d functional_coverage=%0.2f%%",
            samples, reset_samples, clear_samples, count_samples,
            hold_samples, wrap_samples, counter_cg.get_inst_coverage()), UVM_NONE)
    endfunction
endclass

