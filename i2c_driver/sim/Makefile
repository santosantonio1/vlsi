# Ambiente Questa (equivale ao 'module load questa').
# Sobrescreva com: make QUESTA_HOME=/caminho/outra/versao
QUESTA_HOME ?= /soft64/mentor/ferramentas/questa/2025.3/questasim
CELLS       ?= /soft64/design-kits/stm/65nm-cmos065_536/CORE65GPSVT_5.1/behaviour/verilog/CORE65GPSVT.v

export PATH := $(QUESTA_HOME)/bin:$(QUESTA_HOME)/linux_x86_64:$(PATH)
export MTI_HOME := $(QUESTA_HOME)
export MODELSIM_HOME := $(QUESTA_HOME)
export MTI_BYPASS_SC_PLATFORM_CHECK := 1
export QSIM_VCO_MODE := 64
export LM_LICENSE_FILE ?= 27005@paxos.inf.pucrs.br
export MGLS_LICENSE_FILE ?= 27005@paxos.inf.pucrs.br
export SALT_LICENSE_SERVER ?= 27006@paxos.inf.pucrs.br

default: golden

compile:
	rm -rf worklib modelsim.ini
	vlib worklib
	vmap worklib worklib
	vlog -sv -work worklib ../rtl/i2c_driver.sv ../tb/tb_top_i2c_driver.sv

# gera tambem o VCD usado na estimativa de potencia do Genus
golden: compile
	vsim -c -t ps -onfinish stop -work worklib tb_top_i2c_driver -voptargs=+acc -l sim.log \
	     -do "vcd file i2c_driver.vcd; vcd add -r /tb_top_i2c_driver/i2c_driver1/*; run -all; vcd flush; quit -f"
	mv relatorio_verificacao.txt relatorio_verificacao_rtl.txt

waves: compile
	vsim -t ps -work worklib tb_top_i2c_driver -voptargs=+acc -wlfdeleteonquit -do "add wave -r sim:/*; run -all"

# simulacao pos-sintese: netlist do Genus + SDF, no mesmo testbench
# o SDF so traz o valor max do triplet, por isso -sdfmax
compile_gate:
	rm -rf worklib_gate
	vlib worklib_gate
	vlog -work worklib_gate $(CELLS) ../syn/run/i2c_driver.netlist.v
	vlog -sv -work worklib_gate ../tb/tb_top_i2c_driver.sv

gate: compile_gate
	vsim -c -t ps -onfinish stop -work worklib_gate tb_top_i2c_driver -l sim_gate.log \
	     -sdfmax /tb_top_i2c_driver/i2c_driver1=../syn/run/i2c_driver.sdf -do "run -all; quit -f"
	mv relatorio_verificacao.txt relatorio_verificacao_gate.txt

clean:
	@echo
	@echo "------------------- CLEAN -------------------"
	rm -rf worklib worklib_gate modelsim.ini transcript vsim.wlf
	rm -rf i2c_driver.vcd sim.log sim_gate.log
	rm -rf *.txt
