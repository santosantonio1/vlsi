`timescale 1ns/1ps

module tb;
    localparam CLK_PERIOD = 10ns;   // 100 MHz

    logic clock_in;

    uart_tx_if vif (
        .clock_in (clock_in)
    );

    uart_tx dut (
        .clock_in         (vif.clock_in        ),
        .reset_in         (vif.reset_in        ),
        .data_p_in        (vif.data_p_in       ),
        .data_p_en_in     (vif.data_p_en_in    ),
        .uart_rate_tx_sel (vif.uart_rate_tx_sel),
        .uart_data_tx     (vif.uart_data_tx    )
    );

    initial begin
        clock_in = 0;
        forever #(CLK_PERIOD/2) clock_in = ~clock_in;
    end

    // uart_rate_tx_sel -> bps (spec Tabela 2)
    int         baud [4] = '{9600, 19200, 28800, 57600};
    logic [7:0] patterns [] = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h01, 8'h80, 8'h41};

    logic [7:0] exp_q [$];
    int         errors   = 0;
    bit         abort    = 0;   // the current frame is cut by reset_in, don't check it
    bit         in_frame = 0;
    realtime    t0;             // start bit falling edge
    real        t_bit;          // bit time of the current frame, in ns
    event       frame_done;

    function automatic real bit_time();
        return 1e9 / baud[vif.uart_rate_tx_sel];
    endfunction

    // receiver: start bit, 8 data bits LSB first, stop bit, each sampled in the middle of the bit
    initial begin
        forever begin
            logic [7:0] data;
            logic       start;
            logic       stop;

            @(negedge vif.uart_data_tx);
            t0       = $realtime;
            t_bit    = bit_time();
            in_frame = 1;
            #(t_bit/2);
            start = vif.uart_data_tx;
            for (int i = 0; i < 8; i++) begin
                #(t_bit);
                data[i] = vif.uart_data_tx;
            end
            #(t_bit);
            stop = vif.uart_data_tx;
            #(t_bit/2);
            in_frame = 0;

            if (!abort) begin
                assert (start === 0 && stop === 1)
                else begin
                    $error("bad framing: start = %b, stop = %b", start, stop);
                    errors++;
                end
                assert (exp_q.size() > 0 && data === exp_q.pop_front())
                else begin
                    $error("unexpected frame, data = %h", data);
                    errors++;
                end
            end
            -> frame_done;
        end
    end

    // every edge inside a frame must fall on a bit boundary (1% of a bit), which checks the baud rate
    always @(vif.uart_data_tx) begin
        if (in_frame && !abort) begin
            real k;

            k = ($realtime - t0) / t_bit;
            assert (k - $floor(k + 0.5) < 0.01 && k - $floor(k + 0.5) > -0.01 && k < 9.5)
            else begin
                $error("edge at %.3f bits from the start bit", k);
                errors++;
            end
        end
    end

    // a missing frame would leave the test waiting forever (the full test takes ~22 ms)
    initial begin
        #50ms;
        $error("timeout: a frame never arrived");
        $display("FAIL: timeout");
        $finish;
    end

    // one-cycle data_p_en_in pulse, then data_p_in changes: the DUT must have latched it
    task automatic send(input logic [7:0] data, input bit expected = 1);
        @(posedge clock_in);
        vif.data_p_in    <= data;
        vif.data_p_en_in <= 1;
        @(posedge clock_in);
        vif.data_p_en_in <= 0;
        vif.data_p_in    <= ~data;
        if (expected) begin
            exp_q.push_back(data);
        end
    endtask

    task automatic wait_frame();
        @(frame_done);
        repeat (10) @(posedge clock_in);
    endtask

    task automatic tx_byte(input logic [7:0] data);
        send(data);
        wait_frame();
    endtask

    initial begin
        vif.reset_in         = 1;
        vif.data_p_in        = 0;
        vif.data_p_en_in     = 0;
        vif.uart_rate_tx_sel = 0;
        repeat (3) @(posedge clock_in);
        #1;
        assert (vif.uart_data_tx === 1)
        else begin
            $error("uart_data_tx not idle (1) after reset");
            errors++;
        end
        vif.reset_in = 0;
        repeat (3) @(posedge clock_in);

        // every rate: corner patterns and random bytes
        foreach (baud[r]) begin
            vif.uart_rate_tx_sel = r;
            foreach (patterns[i]) begin
                tx_byte(patterns[i]);
            end
            repeat (3) begin
                tx_byte($urandom);
            end
        end

        // data_p_en_in during a frame is ignored
        send(8'h3C);
        repeat (100) @(posedge clock_in);
        send(8'hC3, 0);
        wait_frame();

        // changing uart_rate_tx_sel during a frame doesn't change that frame
        send(8'h96);
        repeat (100) @(posedge clock_in);
        vif.uart_rate_tx_sel = 0;
        wait_frame();
        vif.uart_rate_tx_sel = 3;

        // synchronous reset: a pulse between clock_in edges is ignored
        send(8'hA5);
        #(bit_time() * 3.5);
        @(posedge clock_in);
        #2;
        vif.reset_in = 1;
        #3;
        vif.reset_in = 0;
        wait_frame();

        // reset in the start bit: uart_data_tx goes to 1 only at the next clock_in edge
        abort = 1;
        send(8'h5A, 0);
        repeat (100) @(posedge clock_in);
        #2;
        vif.reset_in = 1;
        #4;
        assert (vif.uart_data_tx === 0)
        else begin
            $error("reset acted before the clock_in edge (asynchronous)");
            errors++;
        end
        @(posedge clock_in);
        #1;
        assert (vif.uart_data_tx === 1)
        else begin
            $error("uart_data_tx not 1 after reset");
            errors++;
        end
        vif.reset_in = 0;
        @(frame_done);
        abort = 0;
        repeat (10) @(posedge clock_in);
        tx_byte(8'h7E);

        repeat (10) @(posedge clock_in);
        assert (exp_q.size() == 0)
        else begin
            $error("%0d expected frames never arrived", exp_q.size());
            errors++;
        end

        if (errors == 0) begin
            $display("PASS");
        end
        else begin
            $display("FAIL: %0d errors", errors);
        end
        $finish;
    end
endmodule
