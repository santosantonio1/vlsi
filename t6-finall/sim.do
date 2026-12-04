if {[ file exists work ]} {
    vdel -lib work -all
}

vlib work

vlog -sv i2c_driver.sv
vlog -sv i2c_driver_if.sv
vlog -sv tb.sv

# A2 A1 A0 = 000 (spec item 12), then 101 to check the address generic
vsim -voptargs=+acc -onfinish stop work.tb -l out.log
run -all
quit -sim

vsim -voptargs=+acc -onfinish stop -gADDR_PINS=5 work.tb -l out_addr101.log
run -all
