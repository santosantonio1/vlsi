module uart_tx (
    input  logic       clock_in,
    input  logic       reset_in,
    input  logic [7:0] data_p_in,
    input  logic       data_p_en_in,
    input  logic [1:0] uart_rate_tx_sel,
    output logic       uart_data_tx
);

    typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;

    state_t      state;
    logic [13:0] div_sel;
    logic [13:0] div;
    logic [13:0] cnt;
    logic [2:0]  bit_cnt;
    logic [7:0]  shift;

    // clock_in cycles per bit at 100 MHz, minus 1: round(100e6 / baud) - 1
    always_comb begin
        case (uart_rate_tx_sel)
            2'b00: div_sel = 14'd10417 - 1;    //  9600 bps
            2'b01: div_sel = 14'd5208 - 1;     // 19200 bps
            2'b10: div_sel = 14'd3472 - 1;     // 28800 bps
            2'b11: div_sel = 14'd1736 - 1;     // 57600 bps
        endcase
    end

    // frame: start (0), 8 data bits LSB first, stop (1); synchronous reset
    always_ff @(posedge clock_in) begin
        if (reset_in) begin
            state        <= IDLE;
            div          <= '0;
            cnt          <= '0;
            bit_cnt      <= '0;
            shift        <= '0;
            uart_data_tx <= 1;
        end
        else begin
            case (state)
                // data and rate are latched here; data_p_en_in is ignored outside IDLE
                IDLE: begin
                    if (data_p_en_in) begin
                        shift        <= data_p_in;
                        div          <= div_sel;
                        cnt          <= div_sel;
                        uart_data_tx <= 0;
                        state        <= START;
                    end
                end
                START: begin
                    if (cnt == 0) begin
                        cnt          <= div;
                        uart_data_tx <= shift[0];
                        shift        <= shift >> 1;
                        state        <= DATA;
                    end
                    else begin
                        cnt <= cnt - 1;
                    end
                end
                DATA: begin
                    if (cnt == 0) begin
                        cnt     <= div;
                        bit_cnt <= bit_cnt + 1;
                        if (bit_cnt == 7) begin
                            uart_data_tx <= 1;
                            state        <= STOP;
                        end
                        else begin
                            uart_data_tx <= shift[0];
                            shift        <= shift >> 1;
                        end
                    end
                    else begin
                        cnt <= cnt - 1;
                    end
                end
                STOP: begin
                    if (cnt == 0) begin
                        state <= IDLE;
                    end
                    else begin
                        cnt <= cnt - 1;
                    end
                end
            endcase
        end
    end

endmodule
