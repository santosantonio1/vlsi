`timescale 1ns/1ps

module tb #(
    parameter logic [2:0] ADDR_PINS = 3'b000    // A2 A1 A0
);
    localparam CLK_PERIOD = 10ns;   // 100 MHz

    localparam logic [7:0] ADDR_W = {4'b0111, ADDR_PINS, 1'b0};

    // I2C standard mode (100 kHz) limits, in ns
    localparam real T_SCL    = 10000;
    localparam real T_LOW    = 4700;
    localparam real T_HIGH   = 4000;
    localparam real T_HD_STA = 4000;
    localparam real T_SU_STO = 4000;
    localparam real T_BUF    = 4700;
    localparam real T_SU_DAT = 250;
    localparam real T_VD_DAT = 3450;

    logic clock;

    i2c_driver_if vif (
        .clock (clock)
    );

    i2c_driver #(
        .A2 (ADDR_PINS[2]),
        .A1 (ADDR_PINS[1]),
        .A0 (ADDR_PINS[0])
    ) dut (
        .clock  (vif.clock ),
        .reset  (vif.reset ),
        .data_p (vif.data_p),
        .enable (vif.enable),
        .busy   (vif.busy  ),
        .scl    (vif.scl   ),
        .sda    (vif.sda   )
    );

    initial begin
        clock = 0;
        forever #(CLK_PERIOD/2) clock = ~clock;
    end

    typedef logic [7:0] bytes_t [$];

    bytes_t     patterns = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h01, 8'h80};
    bytes_t     exp_q [$];      // expected transactions: address byte, then data byte unless NACKed
    int         errors = 0;
    bit         abort  = 0;     // the bus is being cut by reset, don't check it

    // PCF8574A model and bus monitor
    bit         ack_addr = 1;   // 0: the slave doesn't answer its address
    bit         ack_data = 1;   // 0: the slave NACKs the data byte
    bit         acking;
    bit         in_txn   = 0;
    bit         first_fall;
    int         nbit;
    logic       bit_val;
    logic [7:0] rx;
    bytes_t     rx_bytes;
    realtime    t_start, t_stop, t_rise, t_fall, t_sda;

    function automatic void check(input bit ok, input string msg);
        if (!ok) begin
            $error("%s", msg);
            errors++;
        end
    endfunction

    // START: SDA falls with SCL high
    always @(negedge vif.sda) begin
        if (vif.scl === 1 && !abort) begin
            check(!in_txn, "START inside a transaction");
            check(t_stop == 0 || $realtime - t_stop >= T_BUF, "tBUF too short");
            check(vif.busy === 1, "busy low at START");
            in_txn     = 1;
            first_fall = 1;
            nbit       = 0;
            rx_bytes   = {};
            t_start    = $realtime;
        end
    end

    // STOP: SDA rises with SCL high; the transaction is checked here
    always @(posedge vif.sda) begin
        if (vif.scl === 1 && in_txn && !abort) begin
            check(nbit == 0, "STOP in the middle of a byte");
            check($realtime - t_rise >= T_SU_STO, "tSU;STO too short");
            check(vif.busy === 1, "busy low at STOP");
            in_txn = 0;
            t_stop = $realtime;
            if (exp_q.size() == 0) begin
                check(0, $sformatf("unexpected transaction %p", rx_bytes));
            end
            else begin
                bytes_t exp;

                exp = exp_q.pop_front();
                check(rx_bytes == exp, $sformatf("transaction %p, expected %p", rx_bytes, exp));
            end
        end
    end

    // a bit is read on the SCL rising edge and counted on the falling edge (a STOP has no falling edge)
    always @(posedge vif.scl) begin
        if (in_txn && !abort) begin
            check($realtime - t_rise >= T_SCL, "SCL above 100 kHz");
            check($realtime - t_fall >= T_LOW, "tLOW too short");
            check($realtime - t_sda >= T_SU_DAT, "tSU;DAT too short");
            t_rise  = $realtime;
            bit_val = vif.sda;
        end
    end

    always @(negedge vif.scl) begin
        if (in_txn && !abort) begin
            t_fall = $realtime;
            if (first_fall) begin
                check($realtime - t_start >= T_HD_STA, "tHD;STA too short");
                first_fall = 0;
            end
            else begin
                check($realtime - t_rise >= T_HIGH, "tHIGH too short");
                if (nbit < 8) begin
                    rx = {rx[6:0], bit_val};
                    nbit++;
                    if (nbit == 8) begin
                        // the slave acks its own address, then the data byte
                        rx_bytes.push_back(rx);
                        acking = (rx_bytes.size() == 1) ? (ack_addr && rx == ADDR_W) : ack_data;
                        fork
                            #300ns vif.sda_slave = acking;
                        join_none
                    end
                end
                else begin
                    // ACK clock: the master must have released SDA
                    check(bit_val === !acking, "SDA not released by the master in the ACK bit");
                    nbit = 0;
                    fork
                        #300ns vif.sda_slave = 0;
                    join_none
                end
            end
        end
    end

    // SDA changes only while SCL is low (START/STOP aside), within tVD;DAT; never driven high
    always @(vif.sda) begin
        if (in_txn && !abort && vif.scl === 0) begin
            check($realtime - t_fall <= T_VD_DAT, "tVD;DAT too long");
        end
        check(vif.sda !== 1'bx, "SDA contention: driven high by the master");
        t_sda = $realtime;
    end

    // when busy falls the bus is idle and a new byte can be written (spec item 8)
    always @(negedge vif.busy) begin
        if (!abort && !vif.reset) begin
            check(!in_txn && vif.scl === 1 && vif.sda === 1, "busy low with the bus active");
        end
    end

    // a missing transaction would leave the test waiting forever
    initial begin
        #20ms;
        $error("timeout: busy never fell");
        $display("FAIL: timeout");
        $finish;
    end

    // one-cycle enable pulse (spec item 7), then data_p changes: the DUT must have latched it
    task automatic send(input logic [7:0] data);
        @(posedge clock);
        vif.data_p <= data;
        vif.enable <= 1;
        @(posedge clock);
        vif.enable <= 0;
        vif.data_p <= ~data;
        #1;
        check(vif.busy === 1, "busy not high after enable");
    endtask

    task automatic write(input logic [7:0] data, input bit a_addr = 1, input bit a_data = 1);
        ack_addr = a_addr;
        ack_data = a_data;
        if (a_addr) begin
            exp_q.push_back('{ADDR_W, data});
        end
        else begin
            exp_q.push_back('{ADDR_W});
        end
        send(data);
        @(negedge vif.busy);
    endtask

    initial begin
        vif.reset  = 1;
        vif.data_p = 0;
        vif.enable = 0;
        repeat (3) @(posedge clock);
        check(vif.busy === 0 && vif.scl === 1 && vif.sda === 1, "bus not idle after reset");
        vif.reset = 0;
        repeat (3) @(posedge clock);

        // corner patterns and random bytes, back to back: each write starts as soon as busy falls
        foreach (patterns[i]) begin
            write(patterns[i]);
        end
        repeat (3) begin
            write($urandom);
        end

        // enable while busy is ignored
        ack_addr = 1;
        ack_data = 1;
        exp_q.push_back('{ADDR_W, 8'h3C});
        send(8'h3C);
        repeat (1000) @(posedge clock);
        send(8'hC3);
        @(negedge vif.busy);

        // no slave at the address: STOP right after the address byte
        write(8'h96, 0);

        // data byte NACKed: STOP as usual
        write(8'h69, 1, 0);

        // asynchronous reset in the address byte: a 2 ns pulse between clock edges frees the bus at once
        send(8'h5A);
        #30us;
        @(posedge clock);
        #2;
        abort     = 1;
        vif.reset = 1;
        #1;
        check(vif.busy === 0 && vif.scl === 1 && vif.sda === 1, "reset is not asynchronous");
        #1;
        vif.reset = 0;
        in_txn    = 0;
        t_stop    = 0;
        #10us;
        abort = 0;
        write(8'h7E);

        repeat (10) @(posedge clock);
        check(exp_q.size() == 0, $sformatf("%0d expected transactions never happened", exp_q.size()));

        if (errors == 0) begin
            $display("PASS (address byte %h)", ADDR_W);
        end
        else begin
            $display("FAIL: %0d errors (address byte %h)", errors, ADDR_W);
        end
        $finish;
    end
endmodule
