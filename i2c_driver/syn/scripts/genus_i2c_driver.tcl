set KIT_PATH 		"/soft64/design-kits/stm/65nm-cmos065_536"
set RTL_PATH		"../../rtl/"
set LIB_PATH 		"$KIT_PATH/CORE65GPSVT_5.1/libs/"
set LEF_PATH		"$KIT_PATH/CORE65GPSVT_5.1/CADENCE/LEF/"
set TLEF_PATH		"$KIT_PATH/EncounterTechnoKit_cmos065_7m4x0y2z_AP@5.3.1/TECH/"
set SDC_FILE		"../constraints/i2c_driver.sdc"
set VCD_FILE		"../../sim/i2c_driver.vcd"
set DESIGN 		"i2c_driver"
set RTL_LIST		{i2c_driver.sv}

set_db init_lib_search_path "$LIB_PATH $LEF_PATH $TLEF_PATH"
set_db init_hdl_search_path $RTL_PATH
set_db / .library {CORE65GPSVT_wc_0.90V_125C.lib}
set_db lef_library {cmos065_7m4x0y2z_AP_Worst.lef CORE65GPSVT_soc.lef}

read_hdl -sv ${RTL_LIST}
elaborate $DESIGN
check_design -unresolved > ./$DESIGN.check_design.rep

read_sdc $SDC_FILE
check_timing_intent > ./$DESIGN.check_timing.rep

syn_generic
syn_map
syn_opt
write_hdl > $DESIGN.netlist.v
write_sdc > $DESIGN.out.sdc
write_sdf -timescale ns > $DESIGN.sdf

report clocks > ./$DESIGN.clocks.rep
report timing > ./$DESIGN.timing.rep
report area   > ./$DESIGN.area.rep
report gates  > ./$DESIGN.gates.rep
report power  > ./$DESIGN.power.rep
report_qor    > ./$DESIGN.qor.rep
check_design -all > ./$DESIGN.check_design_final.rep

report_timing -fields "timing_point cell delay arrival" -from [all_registers] -to [all_registers] > ./$DESIGN.timing_reg2reg.rep
report_timing -fields "timing_point cell delay arrival" -from [all_inputs] -to [all_registers] > ./$DESIGN.timing_in2reg.rep
report_timing -fields "timing_point cell delay arrival" -from [all_registers] -to [all_outputs] > ./$DESIGN.timing_reg2out.rep

# sda e inout: a saida tem que ter virado um buffer tri-state
report_timing -fields "timing_point cell delay arrival" -to sda > ./$DESIGN.timing_to_sda.rep
foreach p {reset sda} {
    report_timing -fields "timing_point cell delay arrival" -from $p -unconstrained > ./timing_from_${p}_unconstrained.rep
}
set fp [open ./$DESIGN.tristate.rep w]
foreach i [get_db insts] {
    set c [get_db $i .base_cell]
    if {[get_db $c .is_tristate] || [regexp {BTH|ITH} [get_db $c .name]]} {
        puts $fp "[get_db $i .name] : [get_db $c .name]"
    }
}
close $fp

# potencia com a atividade da simulacao (gerar antes: make golden em sim/)
read_stimulus -file $VCD_FILE -format vcd -dut_instance /tb_top_i2c_driver/i2c_driver1
compute_power -mode average
report power > ./$DESIGN.power_vcd.rep

exit
