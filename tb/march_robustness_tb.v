// Automated edge-case & robustness self-checking testbench for rtl_bist_top.
// Covers Task 4 assertions without altering existing march_tb behavior:
//   1. Fault-free completion, op_count, test_done, PASS/FAIL for mSR+ & mSR
//   2. Injected fault detection: first fail_addr, error_count, fail_type (2'b10 & 2'b11)
//   3. Busy-state start protection (0->mSR and mSR+->mSR mid-flight ignored)
//   4. Mid-test reset recovery + clean subsequent re-run
//   5. Invalid instructions (4'h3..4'hF) and held repeated start requests
//   6. Direct 4'h1 -> 4'h2 transition on test_done boundary without 4'h0 gap
//   7. Large-array scalability check (AW=12, 22N = 90,112 > 16-bit limit)
//   8. Continuous X/Z check on all IP outputs
`timescale 1ns/1ps
module march_robustness_tb;
    localparam AW = 8;
    localparam DW = 32;

    reg           clk = 1'b0;
    reg           reset = 1'b1;
    reg  [3:0]    jtag_instruction = 4'h0;
    reg  [3:0]    fault_case = 4'd0;

    wire [AW-1:0] sram_addr, fail_addr;
    wire [DW-1:0] sram_write_data, sram_read_data;
    wire          sram_wren, sram_rden, fail, test_done, pass_led, fail_led;
    wire [7:0]    error_count;
    wire [3:0]    bist_state;
    wire [15:0]   op_count;

    always #10 clk = ~clk;

    rtl_bist_top dut (
        .clk(clk), .reset(reset), .jtag_instruction(jtag_instruction),
        .sram_read_data(sram_read_data), .sram_addr(sram_addr),
        .sram_write_data(sram_write_data), .sram_wren(sram_wren),
        .sram_rden(sram_rden), .fail(fail), .fail_addr(fail_addr),
        .test_done(test_done), .error_count(error_count),
        .pass_led(pass_led), .fail_led(fail_led),
        .bist_state(bist_state), .op_count(op_count)
    );

    fault_sram #(.AW(AW), .DW(DW)) sram (
        .clk(clk), .fault_case(fault_case),
        .addr(sram_addr), .wren(sram_wren), .rden(sram_rden),
        .wdata(sram_write_data), .rdata(sram_read_data)
    );

    // Secondary large-array DUT (AW=12 -> OW=17) with simple Behavioral 4096x8 SRAM
    localparam AW12 = 12;
    localparam OW12 = 17;
    reg             reset12 = 1'b1;
    reg  [3:0]      instr12 = 4'h0;
    reg  [7:0]      mem12 [0:(1<<AW12)-1];
    wire [AW12-1:0] addr12, fail_addr12;
    wire [7:0]      wdata12, rdata12, err_cnt12;
    wire            wren12, rden12, fail12, done12, pass12, fail_led12;
    wire [3:0]      state12;
    wire [OW12-1:0] ops12;

    always @(posedge clk)
        if (wren12) mem12[addr12] <= wdata12;
    assign rdata12 = rden12 ? mem12[addr12] : 8'h00;

    rtl_bist_top #(.AW(AW12), .DW(8)) dut_aw12 (
        .clk(clk), .reset(reset12), .jtag_instruction(instr12),
        .sram_read_data(rdata12), .sram_addr(addr12),
        .sram_write_data(wdata12), .sram_wren(wren12),
        .sram_rden(rden12), .fail(fail12), .fail_addr(fail_addr12),
        .test_done(done12), .error_count(err_cnt12),
        .pass_led(pass12), .fail_led(fail_led12),
        .bist_state(state12), .op_count(ops12)
    );

    integer checks_passed = 0;
    integer checks_failed = 0;
    reg     xz_enable = 1'b0;

    task assert_true;
        input        cond;
        input [8*80-1:0] msg;
        begin
            if (cond) begin
                checks_passed = checks_passed + 1;
            end else begin
                checks_failed = checks_failed + 1;
                $display("ASSERTION FAILED @ %0t: %0s", $time, msg);
            end
        end
    endtask

    // Continuous X/Z monitor on all primary DUT outputs after initial reset
    always @(posedge clk) begin
        if (xz_enable && !reset) begin
            if (^sram_addr === 1'bx || ^sram_write_data === 1'bx ||
                ^sram_wren === 1'bx || ^sram_rden === 1'bx ||
                ^fail === 1'bx || ^fail_addr === 1'bx ||
                ^test_done === 1'bx || ^error_count === 1'bx ||
                ^pass_led === 1'bx || ^fail_led === 1'bx ||
                ^bist_state === 1'bx || ^op_count === 1'bx) begin
                checks_failed = checks_failed + 1;
                $display("ASSERTION FAILED @ %0t: X/Z detected on primary DUT outputs", $time);
            end
        end
    end

    task wait_done;
        input integer max_cycles;
        integer k;
        begin
            // Allow at least 2 posedges so a newly started run clears previous test_done
            repeat (2) @(posedge clk);
            k = 0;
            while (!test_done && k < max_cycles) begin
                @(posedge clk);
                k = k + 1;
            end
            @(posedge clk);
        end
    endtask

    integer i;
    initial begin
        // ------------------------------------------------------------------
        // Initialize and run TEST 1: Fault-free mSR+ and verify test_done=0 during busy
        // ------------------------------------------------------------------
        fault_case = 4'd0;
        sram.load_case(fault_case);
        reset = 1'b1; reset12 = 1'b1;
        repeat (4) @(posedge clk);
        reset = 1'b0; xz_enable = 1'b1;
        @(posedge clk);

        assert_true(!test_done && !pass_led && !fail_led && op_count == 16'd0,
                    "Post-reset idle state clean");

        // TEST 2: Invalid instructions (4'h3..4'hF) must not trigger BIST
        for (i = 3; i < 16; i = i + 1) begin
            jtag_instruction = i[3:0];
            @(posedge clk);
            assert_true(!sram_wren && !sram_rden && !test_done && op_count == 16'd0,
                        "Invalid instruction ignored cleanly");
        end
        jtag_instruction = 4'h0;
        @(posedge clk);

        // TEST 3: Fault-free mSR+ (4'h1)
        jtag_instruction = 4'h1;
        repeat (10) @(posedge clk);
        assert_true(test_done == 1'b0, "test_done stays 0 while mSR+ is busy");

        // TEST 4: Busy-state start protection (attempt 4'h0->4'h2 mid-run)
        jtag_instruction = 4'h0;
        repeat (2) @(posedge clk);
        jtag_instruction = 4'h2;
        repeat (5) @(posedge clk);
        assert_true(dut.bist_ctrl.busy == 1'b1 && dut.test_mode_ctrl.alg_sel == 1'b0,
                    "Busy guard blocks mid-run restart and preserves alg_sel=mSR+");

        wait_done(7000);
        assert_true(test_done && pass_led && !fail_led && error_count == 8'd0 &&
                    fail_addr == 8'hFF && op_count == 16'd5632,
                    "mSR+ fault-free completed cleanly with 5632 ops");

        // TEST 5: Held instruction after test_done does not auto-restart;
        // also check request 1 cycle BEFORE completion vs immediately AFTER completion.
        repeat (50) @(posedge clk);
        assert_true(test_done && op_count == 16'd5632,
                    "No ghost restart while instruction remains held after completion");

        // Trigger clean mSR+ run and drop to 4'h0 early, then assert 4'h2 1 cycle before finish
        @(negedge clk);
        jtag_instruction = 4'h0;
        @(posedge clk);
        @(negedge clk);
        jtag_instruction = 4'h1;
        repeat (10) @(posedge clk);
        @(negedge clk);
        jtag_instruction = 4'h0;
        // Wait until final active operation (op_count == 5631, busy == 1, 1 cycle before test_done)
        while (op_count < 16'd5630) @(posedge clk);
        @(negedge clk);
        assert_true(op_count == 16'd5631 && dut.bist_ctrl.busy && !test_done,
                    "Mid final cycle: op_count=5631 and busy=1 before completion edge");
        jtag_instruction = 4'h2; // arrives 1 cycle before test_done while busy=1
        @(posedge clk);
        @(negedge clk);
        assert_true(test_done && op_count == 16'd5632 && !dut.bist_ctrl.busy,
                    "Request during final busy cycle does not abort completion");
        // Now test_done is 1 and busy is 0: direct 4'h2->4'h1 right on completion boundary
        jtag_instruction = 4'h1;
        repeat (5) @(posedge clk);
        assert_true(dut.bist_ctrl.busy && !test_done && dut.test_mode_ctrl.alg_sel == 1'b0,
                    "New request immediately after test_done starts cleanly");
        wait_done(7000);
        assert_true(test_done && pass_led && op_count == 16'd5632,
                    "Post-completion restart finishes cleanly with 5632 ops");

        // TEST 6: SAF fail_type = 2'b11 (expected 1 read wrong at 0x10)
        @(negedge clk);
        jtag_instruction = 4'h0;
        @(posedge clk);
        @(negedge clk);
        fault_case = 4'd1;
        sram.load_case(fault_case);
        jtag_instruction = 4'h1;
        wait_done(7000);
        assert_true(test_done && !pass_led && fail_led && error_count == 8'd12 &&
                    fail_addr == 8'h10 && dut.fault_log.fail_type == 2'b11 &&
                    op_count == 16'd5632,
                    "mSR+ SAF error_count=12, fail_addr=0x10, fail_type=2'b11");

        // TEST 7: Direct instruction change on test_done (4'h1 -> 4'h2 without 4'h0 gap)
        @(negedge clk);
        jtag_instruction = 4'h2;
        repeat (5) @(posedge clk);
        assert_true(dut.bist_ctrl.busy && dut.test_mode_ctrl.alg_sel == 1'b1 && !test_done,
                    "Direct 4'h1->4'h2 when idle starts mSR cleanly");
        wait_done(5000);
        assert_true(test_done && !pass_led && fail_led && error_count == 8'd7 &&
                    fail_addr == 8'h10 && op_count == 16'd3328,
                    "mSR SAF error_count=7, fail_addr=0x10, ops=3328");

        // TEST 8: CFin fail_type = 2'b10 check (expected 0 read wrong first at 0x09 in S3)
        @(negedge clk);
        fault_case = 4'd5;
        sram.load_case(fault_case);
        jtag_instruction = 4'h0;
        @(posedge clk);
        @(negedge clk);
        jtag_instruction = 4'h1;
        wait_done(7000);
        assert_true(test_done && fail_led && error_count == 8'd9 &&
                    fail_addr == 8'h09 && dut.fault_log.fail_type == 2'b10,
                    "mSR+ CFin fail_addr=0x09, error_count=9, fail_type=2'b10");

        // TEST 9: Reset assertion mid-operation and clean recovery
        @(negedge clk);
        fault_case = 4'd0; sram.load_case(fault_case);
        jtag_instruction = 4'h0;
        @(posedge clk);
        @(negedge clk);
        jtag_instruction = 4'h1;
        repeat (200) @(posedge clk);
        assert_true(op_count > 16'd50 && !test_done, "Mid-test active before reset");
        @(negedge clk);
        jtag_instruction = 4'h0;
        reset = 1'b1;
        #1;
        assert_true(!dut.bist_ctrl.busy && !test_done && !sram_wren && !sram_rden &&
                    error_count == 8'd0 && fail_addr == 8'hFF && op_count == 16'd0 &&
                    !pass_led && !fail_led,
                    "Async reset mid-run zeroes state and control outputs");
        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;
        @(posedge clk);
        @(negedge clk);
        jtag_instruction = 4'h2;
        wait_done(5000);
        assert_true(test_done && pass_led && error_count == 8'd0 && op_count == 16'd3328,
                    "Clean mSR rerun passes after mid-test reset");

        // TEST 10: AW=12 scalability check (22 * 4096 = 90,112 > 65,535)
        @(negedge clk);
        reset12 = 1'b0;
        @(posedge clk);
        @(negedge clk);
        instr12 = 4'h1;
        i = 0;
        while (!done12 && i < 100000) begin
            @(posedge clk);
            i = i + 1;
        end
        @(posedge clk);
        assert_true(done12 && pass12 && err_cnt12 == 8'd0 && ops12 == 17'd90112,
                    "AW=12 mSR+ completes 90112 ops without 16-bit counter overflow");

        $display("ROBUSTNESS_SUMMARY passed=%0d failed=%0d", checks_passed, checks_failed);
        if (checks_failed != 0)
            $display("ASSERTION ERROR: %0d robustness checks failed!", checks_failed);
        $finish;
    end
endmodule
