# ####################################################################

#  Created by Genus(TM) Synthesis Solution 21.12-s068_1 on Fri Dec 04 16:30:27 -03 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design i2c_driver

create_clock -name "clock" -period 10.0 -waveform {0.0 5.0} [get_ports clock]
set_clock_transition 0.02 [get_clocks clock]
set_load -pin_load 0.002 [get_ports busy]
set_load -pin_load 0.002 [get_ports scl]
set_load -pin_load 0.002 [get_ports sda]
set_false_path -from [get_ports sda]
set_clock_gating_check -setup 0.0 
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports reset]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[7]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[6]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[5]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[4]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[3]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[2]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[1]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports {data_p[0]}]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports enable]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports sda]
set_input_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports sda]
set_output_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports busy]
set_output_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports scl]
set_output_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports sda]
set_output_delay -clock [get_clocks clock] -add_delay 3.0 [get_ports sda]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports reset]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[7]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[6]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[5]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[4]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[3]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[2]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[1]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports {data_p[0]}]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports enable]
set_driving_cell -lib_cell HS65_GS_BFX7 -library CORE65GPSVT -pin "Z" [get_ports sda]
set_clock_uncertainty -setup 0.1 [get_clocks clock]
set_clock_uncertainty -hold 0.1 [get_clocks clock]
