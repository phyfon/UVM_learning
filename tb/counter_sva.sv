`timescale 1ns / 1ps

module counter_sva #(
    parameter int NBITS = 4
)(
    input logic CLK,
    input logic nRST,
    input logic clear,
    input logic count_enable,
    input logic [NBITS-1:0] overflow_val,
    input logic [NBITS-1:0] count_out,
    input logic overflow_flag,
    input logic [NBITS-1:0] count,
    input logic [NBITS-1:0] n_count,
    input logic of,
    input logic n_of
);


    always @(negedge nRST) begin
        #1ps;
        assert (count_out === '0 && overflow_flag === 1'b0)
            else $error("COUNTER_SVA_ASYNC_RESET: asynchronous reset did not clear outputs");
    end

    a_reset_held: assert property (
        @(posedge CLK) !nRST |-> (count_out == '0 && overflow_flag == 1'b0)
    ) else $error("COUNTER_SVA_RESET: outputs not reset while nRST is low");

    a_clear: assert property (
        @(posedge CLK) disable iff (!nRST)
        clear |=> count_out == '0
    ) else $error("COUNTER_SVA_CLEAR: clear must force count to zero");

    a_hold: assert property (
        @(posedge CLK) disable iff (!nRST)
        (!clear && !count_enable) |=> count_out == $past(count_out)
    ) else $error("COUNTER_SVA_HOLD: counter changed while disabled");

    a_increment: assert property (
        @(posedge CLK) disable iff (!nRST)
        (!clear && count_enable && (int'(count_out) + 1 <= int'(overflow_val)))
        |=> count_out == ($past(count_out) + 1'b1)
    ) else $error("COUNTER_SVA_INCREMENT: incorrect count increment");

    a_wrap: assert property (
        @(posedge CLK) disable iff (!nRST)
        (!clear && count_enable && (int'(count_out) + 1 > int'(overflow_val)))
        |=> count_out == 1
    ) else $error("COUNTER_SVA_WRAP: count must wrap to one");

    a_overflow_flag: assert property (
        @(posedge CLK) disable iff (!nRST)
        1'b1 |=> overflow_flag == (count_out == $past(overflow_val))
    ) else $error("COUNTER_SVA_OVERFLOW: overflow flag does not match updated count");

    // Internal next-state checks, independent of the scoreboard. They sample
    // after input signals have settled from the driver's preceding negedge.
    a_internal_clear: assert property (
        @(posedge CLK) disable iff (!nRST)
        clear |-> n_count == '0
    ) else $error("COUNTER_SVA_NEXT_CLEAR: n_count must be zero on clear");

    a_internal_hold: assert property (
        @(posedge CLK) disable iff (!nRST)
        (!clear && !count_enable) |-> n_count == count
    ) else $error("COUNTER_SVA_NEXT_HOLD: n_count must equal count when holding");

    a_internal_increment: assert property (
        @(posedge CLK) disable iff (!nRST)
        (!clear && count_enable && (int'(count) + 1 <= int'(overflow_val)))
        |-> n_count == (count + 1'b1)
    ) else $error("COUNTER_SVA_NEXT_INCREMENT: incorrect n_count increment");

    a_internal_wrap: assert property (
        @(posedge CLK) disable iff (!nRST)
        (!clear && count_enable && (int'(count) + 1 > int'(overflow_val)))
        |-> n_count == 1
    ) else $error("COUNTER_SVA_NEXT_WRAP: incorrect n_count wrap");

    a_internal_overflow: assert property (
        @(posedge CLK) disable iff (!nRST)
        n_of == (n_count == overflow_val)
    ) else $error("COUNTER_SVA_NEXT_OVERFLOW: n_of disagrees with n_count/threshold");

    a_output_mapping: assert property (
        @(posedge CLK) disable iff (!nRST)
        (count_out == count) && (overflow_flag == of)
    ) else $error("COUNTER_SVA_OUTPUT_MAPPING: output differs from internal state");

    a_known_values: assert property (
        @(posedge CLK) !$isunknown({nRST, clear, count_enable,
                                    overflow_val, count_out, overflow_flag})
    ) else $error("COUNTER_SVA_UNKNOWN: interface signal contains X/Z");

endmodule

