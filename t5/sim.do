if {[ file exists work ]} {
    vdel -lib work -all
}

vlib work

vlog -sv uart_tx.sv
vlog -sv uart_tx_if.sv
vlog -sv tb.sv

vsim -voptargs=+acc -onfinish stop work.tb -l out.log

run -all
