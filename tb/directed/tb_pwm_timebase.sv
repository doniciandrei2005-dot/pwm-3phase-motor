`timescale 1ns/1ps
 
// Directed testbench for pwm_timebase.
// Prints the counter on every clock and automatically checks the
// round length (clocks between two upd_event_o pulses) against the spec:
//   edge   : (PRESC+1) * (PERIOD+1)
//   center : (PRESC+1) * 2 * PERIOD
 
module tb_pwm_timebase ();
 
logic        clk;
logic        rst_n;
logic        en_i;
logic [15:0] period_i;
logic [7:0]  prescaler_i;
logic        mode_i;
logic        upd_event_o;
logic [15:0] counter_o;
 
int errors = 0;
 
// DUT: .* connects every port to the TB signal with the same name
pwm_timebase dut (.*);
 
// 100 MHz clock: 10 ns period
initial begin
    clk = 0;
    forever #5 clk = ~clk;
end
 
// Print one line per clock
always @(posedge clk) begin
    $display("%8t  en=%0b mode=%0b presc=%0d period=%0d | cnt=%0d upd=%0b",
             $time, en_i, mode_i, prescaler_i, period_i, counter_o, upd_event_o);
end
 
// Check on every clock
always @(posedge clk) begin
    if (rst_n && upd_event_o && counter_o != 0) begin
        $display("FAIL: upd_event_o = 1 but cnt = %0d (expected 0)", counter_o);
        errors++;
    end
end
 
// Apply a configuration, then measure n_rounds rounds and compare with the formula
task automatic run_config(input logic mode, input int presc, input int period, input int n_rounds);
    int expected, clocks;
    @(negedge clk);                 // change inputs away from the sampling edge
    mode_i      = mode;
    prescaler_i = presc;
    period_i    = period;
 
    expected = (mode == 0) ? (presc + 1) * (period + 1)
                           : (presc + 1) * 2 * period;
 
    $display("---- mode=%0s presc=%0d period=%0d, expected round = %0d clocks ----",
             mode ? "center" : "edge", presc, period, expected);
 
    // the first round after a change can be irregular: sync on a pulse first
    do @(posedge clk); while (!upd_event_o);
 
    repeat (n_rounds) begin
        clocks = 0;
        do begin
            @(posedge clk);
            clocks++;
        end while (!upd_event_o);
 
        if (clocks == expected)
            $display("PASS: round = %0d clocks", clocks);
        else begin
            $display("FAIL: round = %0d clocks, expected %0d", clocks, expected);
            errors++;
        end
    end
endtask
 
// Test script
initial begin
    $timeformat(-9, 0, " ns", 8);   // print times in ns
    rst_n       = 0;
    en_i        = 0;
    mode_i      = 0;
    prescaler_i = 0;
    period_i    = 0;
    repeat (3) @(posedge clk);
 
    @(negedge clk);
    rst_n = 1;
    en_i  = 1;
 
    run_config(0, 0, 3, 3);   // edge,   no prescaler
    run_config(0, 2, 3, 2);   // edge,   prescaler 2
    run_config(1, 0, 3, 3);   // center, no prescaler
    run_config(1, 2, 3, 2);   // center, prescaler 2
 
    // stop and restart: the counter must go back to 0 and start a clean round
    $display("---- EN = 0 for 5 clocks, then EN = 1 ----");
    @(negedge clk);
    en_i = 0;
    repeat (5) @(posedge clk);
    @(negedge clk);
    if (counter_o != 0) begin
        $display("FAIL: cnt = %0d while EN = 0, expected 0", counter_o);
        errors++;
    end
    en_i = 1;
    repeat (12) @(posedge clk);
 
    if (errors == 0) $display("==== TEST PASSED ====");
    else             $display("==== TEST FAILED: %0d errors ====", errors);
    $finish;
end
 
endmodule
 