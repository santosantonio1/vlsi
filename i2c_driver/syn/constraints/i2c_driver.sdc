# ------------------------------------------------------------------
# Clock mestre: 100 MHz
# ------------------------------------------------------------------
create_clock -name clk -period 10.0 -waveform {0 5} [get_ports clock]

# Incertezas (jitter + skew estimado antes do CTS)
set_clock_uncertainty -setup 0.20 [get_clocks clk]
set_clock_uncertainty -hold  0.05 [get_clocks clk]
set_clock_transition  0.10        [get_clocks clk]

# ------------------------------------------------------------------
# Entradas sincronas ao clock
# ------------------------------------------------------------------
set_input_delay  2.0 -clock clk [get_ports {data_p[*] enable}]

# ------------------------------------------------------------------
# Reset assincrono e SDA na entrada (vem do escravo e passa por 2 FFs):
# fora da analise
# ------------------------------------------------------------------
set_input_delay  2.0 -clock clk [get_ports {reset sda}]
set_false_path   -from [get_ports {reset sda}]

# ------------------------------------------------------------------
# Saidas registradas (SDA na saida e o buffer tri-state):
# orcamento de 30% do periodo para o sistema externo
# ------------------------------------------------------------------
set_output_delay 3.0 -clock clk [get_ports {busy scl sda}]

# ------------------------------------------------------------------
# Ambiente eletrico
# ------------------------------------------------------------------
set_input_transition 0.10 [remove_from_collection [all_inputs] [get_ports clock]]
set_load             0.01 [all_outputs]
