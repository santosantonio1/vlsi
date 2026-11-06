interface uart_tx_if (
    input logic clock_in
);

    // input
    logic       reset_in;
    logic [7:0] data_p_in;
    logic       data_p_en_in;
    logic [1:0] uart_rate_tx_sel;

    // output
    logic       uart_data_tx;

endinterface
