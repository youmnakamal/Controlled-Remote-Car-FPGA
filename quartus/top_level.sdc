# Timing constraints: one 50 MHz clock (20 ns period)
create_clock -name clk50 -period 20.000 [get_ports {MAX10_CLK1_50}]
derive_clock_uncertainty
# Board inputs/outputs are slow, asynchronous signals (synchronised inside
# the design), so they are excluded from timing analysis.
set_false_path -from [get_ports {KEY[*] SW[*] GPIO[*]}]
set_false_path -to   [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*] GPIO[*]}]
