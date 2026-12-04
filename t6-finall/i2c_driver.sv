module i2c_driver #(
    parameter logic A2       = 1'b0,            // PCF8574A address pins (spec item 12)
    parameter logic A1       = 1'b0,
    parameter logic A0       = 1'b0,
    parameter int   CLK_FREQ = 100_000_000,
    parameter int   SCL_FREQ = 100_000          // spec item 6: at most 100 kHz
) (
    input  logic       clock,
    input  logic       reset,
    input  logic [7:0] data_p,
    input  logic       enable,
    output logic       busy,
    output logic       scl,
    inout  wire        sda
);

    // every SCL period is 4 quarters: low, low (SDA changes), high, high (ACK sampled at the start)
    localparam int         QUARTER = CLK_FREQ / (4 * SCL_FREQ);    // 250 cycles = 2.5 us
    localparam logic [7:0] ADDR_W  = {4'b0111, A2, A1, A0, 1'b0};  // address + write: 0x70

    typedef enum logic [2:0] {IDLE, START, BITS, ACK, STOP, BUF} state_t;

    state_t                     state;
    logic [$clog2(QUARTER)-1:0] qcnt;
    logic                       tick;
    logic [1:0]                 phase;
    logic [2:0]                 bit_cnt;
    logic [7:0]                 shift;
    logic [7:0]                 data_q;
    logic                       data_sent;  // the byte in BITS/ACK is the data byte, not the address
    logic                       nack;
    logic [1:0]                 sda_s;
    logic                       sda_low;    // open drain: 1 pulls SDA low, 0 releases it
    logic                       scl_d;
    logic                       sda_low_d;

    assign sda  = sda_low ? 1'b0 : 1'bz;
    assign tick = (qcnt == 0);

    // bus levels for the current state and quarter; registered below, so scl/sda never glitch
    always_comb begin
        scl_d     = 1;
        sda_low_d = sda_low;    // quarter 0 keeps SDA: hold time after SCL falls
        case (state)
            IDLE, BUF: begin
                sda_low_d = 0;
            end
            START: begin
                sda_low_d = phase[1];   // SDA falls with SCL high
            end
            BITS: begin
                scl_d = phase[1];
                if (phase != 0) begin
                    sda_low_d = ~shift[7];  // MSB first
                end
            end
            ACK: begin
                scl_d = phase[1];
                if (phase != 0) begin
                    sda_low_d = 0;      // release SDA for the slave
                end
            end
            STOP: begin
                scl_d = phase[1];
                if (phase != 0) begin
                    sda_low_d = 1;      // SDA low, then released with SCL high in BUF
                end
            end
            default: begin
                sda_low_d = 0;
            end
        endcase
    end

    // START, address byte, ACK, data byte, ACK, STOP, bus free time; asynchronous reset
    always_ff @(posedge clock or posedge reset) begin
        if (reset) begin
            state     <= IDLE;
            qcnt      <= QUARTER - 1;
            phase     <= 0;
            bit_cnt   <= 0;
            shift     <= 0;
            data_q    <= 0;
            data_sent <= 0;
            nack      <= 0;
            sda_s     <= '1;
            busy      <= 0;
            scl       <= 1;
            sda_low   <= 0;
        end
        else begin
            sda_s   <= {sda_s[0], sda};    // SDA comes from the bus: 2-FF synchronizer
            scl     <= scl_d;
            sda_low <= sda_low_d;

            if (state == IDLE) begin
                qcnt  <= QUARTER - 1;
                phase <= 0;
                // enable is ignored while busy (spec item 8)
                if (enable) begin
                    data_q <= data_p;
                    busy   <= 1;
                    state  <= START;
                end
            end
            else begin
                qcnt <= tick ? QUARTER - 1 : qcnt - 1;
                if (tick) begin
                    phase <= phase + 1;
                    case (state)
                        START: begin
                            if (phase == 3) begin
                                shift     <= ADDR_W;
                                data_sent <= 0;
                                state     <= BITS;
                            end
                        end
                        BITS: begin
                            if (phase == 3) begin
                                shift   <= shift << 1;
                                bit_cnt <= bit_cnt + 1;
                                if (bit_cnt == 7) begin
                                    state <= ACK;
                                end
                            end
                        end
                        ACK: begin
                            if (phase == 2) begin
                                nack <= sda_s[1];   // middle of SCL high
                            end
                            if (phase == 3) begin
                                // a NACK ends the transaction with a STOP
                                if (nack || data_sent) begin
                                    state <= STOP;
                                end
                                else begin
                                    shift     <= data_q;
                                    data_sent <= 1;
                                    state     <= BITS;
                                end
                            end
                        end
                        STOP: begin
                            if (phase == 3) begin
                                state <= BUF;
                            end
                        end
                        BUF: begin
                            // 2 quarters (5 us) of bus free time before the next START
                            if (phase == 1) begin
                                busy  <= 0;
                                state <= IDLE;
                            end
                        end
                        default: begin
                            state <= IDLE;
                        end
                    endcase
                end
            end
        end
    end

endmodule
