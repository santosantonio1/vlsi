# Ambiente: source /soft64/source_gaph; module load genus
# Gerar antes o VCD: make golden em sim/

GENUS = genus -batch -files ../scripts/genus_i2c_driver.tcl

default: synth

synth:
	mkdir -p run
	cd run && $(GENUS) -log genus

clean:
	rm -rf run
