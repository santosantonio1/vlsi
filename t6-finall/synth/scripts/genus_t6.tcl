set KIT_PATH		"/soft64/design-kits/stm/65nm-cmos065_536"
set RTL_PATH		"../../"
set LIB_PATH 		"$KIT_PATH/CORE65GPSVT_5.1/libs/"
set LEF_PATH		"$KIT_PATH/CORE65GPSVT_5.1/CADENCE/LEF/"
set TLEF_PATH		"$KIT_PATH/EncounterTechnoKit_cmos065_7m4x0y2z_AP@5.3.1/TECH/"
set SDC_PATH		"../constraints/"
set OUT_PATH		"../outputs/"
set REP_PATH		"../reports/"
set DESIGN 		"i2c_driver"

# STM 65 nm instead of the lab 2 ASAP7: this library has tri-state cells for the inout sda
set LIB_LIST { CORE65GPSVT_wc_0.90V_125C.lib }

set LEF_LIST { cmos065_7m4x0y2z_AP_Worst.lef CORE65GPSVT_soc.lef }

set RTL_LIST {i2c_driver.sv}

set_db init_lib_search_path "$LIB_PATH $LEF_PATH $TLEF_PATH"
set_db init_hdl_search_path $RTL_PATH
set_db / .library "$LIB_LIST"
set_db lef_library "$LEF_LIST"

# no clock gating: this library has no usable integrated clock-gating cell [POPT-78]

read_hdl -sv ${RTL_LIST}
elaborate $DESIGN
check_design -unresolved
read_sdc $SDC_PATH/$DESIGN.sdc

syn_generic
syn_map
syn_opt
write_hdl > $OUT_PATH/$DESIGN.netlist.v
write_sdc > $OUT_PATH/$DESIGN.sdc

report_area
report_timing -fields "timing_point cell delay arrival"
report_power -unit mW -format %.4f

report clocks       > $REP_PATH/$DESIGN.clocks.rep
report timing -lint > $REP_PATH/$DESIGN.lint.rep
report timing       > $REP_PATH/$DESIGN.timing.rep
report timing -from [all_registers] -to [all_registers] > $REP_PATH/$DESIGN.timing_reg2reg.rep
report timing -to [get_ports sda] > $REP_PATH/$DESIGN.timing_sda.rep
report area         > $REP_PATH/$DESIGN.area.rep
report gates        > $REP_PATH/$DESIGN.gates.rep
report power        > $REP_PATH/$DESIGN.power.rep
