# Janela de ondas da primeira escrita (0xA5): START, 0x70, ACK, dado, ACK e STOP
# Uso: make compile; vsim -t ps -work worklib tb_top_i2c_driver -voptargs=+acc -do wave.do
add wave -noupdate                    /tb_top_i2c_driver/reset
add wave -noupdate                    /tb_top_i2c_driver/enable
add wave -noupdate -radix hexadecimal /tb_top_i2c_driver/data_p
add wave -noupdate                    /tb_top_i2c_driver/busy
add wave -noupdate                    /tb_top_i2c_driver/i2c_driver1/state
add wave -noupdate -radix unsigned    /tb_top_i2c_driver/i2c_driver1/phase
add wave -noupdate -radix unsigned    /tb_top_i2c_driver/i2c_driver1/bit_cnt
add wave -noupdate -radix hexadecimal /tb_top_i2c_driver/i2c_driver1/shreg
add wave -noupdate                    /tb_top_i2c_driver/i2c_driver1/sda_low
add wave -noupdate                    /tb_top_i2c_driver/ack_drv
add wave -noupdate                    /tb_top_i2c_driver/scl
add wave -noupdate                    /tb_top_i2c_driver/sda
add wave -noupdate                    /tb_top_i2c_driver/i2c_driver1/nack
add wave -noupdate -radix hexadecimal /tb_top_i2c_driver/porta
configure wave -signalnamewidth 1
configure wave -namecolwidth 110
configure wave -valuecolwidth 70
configure wave -timelineunits us
run 230us
wave zoom range 5us 222us
