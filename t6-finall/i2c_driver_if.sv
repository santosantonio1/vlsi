interface i2c_driver_if (
    input logic clock
);

    // input
    logic       reset;
    logic [7:0] data_p;
    logic       enable;

    // output
    logic       busy;
    logic       scl;

    // I2C bus: pull-up resistor on SDA, and the slave model pulling it low
    wire        sda;
    logic       sda_slave = 0;

    assign (pull1, strong0) sda = sda_slave ? 1'b0 : 1'b1;

endinterface
