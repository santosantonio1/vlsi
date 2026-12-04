# i2c_driver constraints. Units follow the STM 65 nm CORE65GPSVT library: ns, pF.

set CLK_PERIOD 10.0     ;# clock = 100 MHz (spec item 3)

create_clock -name clock -period $CLK_PERIOD [get_ports clock]
set_clock_uncertainty 0.1  [get_clocks clock]
set_clock_transition  0.02 [get_clocks clock]

# 30% of the period for logic outside the block, as in lab 2
set_input_delay  -clock clock [expr 0.3 * $CLK_PERIOD] [get_ports {reset data_p[*] enable sda}]
set_output_delay -clock clock [expr 0.3 * $CLK_PERIOD] [get_ports {busy scl sda}]

# SDA read back from the bus is asynchronous to clock and enters a 2-FF synchronizer
set_false_path -from [get_ports sda]

set_driving_cell -lib_cell HS65_GS_BFX7 [get_ports {reset data_p[*] enable sda}]
set_load 0.002 [get_ports {busy scl sda}]
