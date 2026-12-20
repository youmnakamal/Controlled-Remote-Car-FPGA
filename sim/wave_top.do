# =============================================================================
#  wave_top.do  -  full-system simulation with a readable waveform window.
#  This is the run to screen-record for the ModelSim video (task 15).
#  Use after "do compile_all.do".
# =============================================================================

# -voptargs=+acc keeps internal signals visible in the wave window
vsim -voptargs=+acc work.tb_top_level

# Show enumerated values (FWD, ST_BLOCKED ...) by name, not as numbers
configure wave -signalnamewidth 1

add wave -divider "STORY"
add wave -label "step"            -radix unsigned /tb_top_level/step_no

add wave -divider "INPUTS: board"
add wave -label "KEY0 (reset)"    /tb_top_level/KEY(0)
add wave -label "SW0 kill switch" /tb_top_level/SW(0)
add wave -label "SW1 power bypass" /tb_top_level/SW(1)
add wave -label "SW2 police (board)" /tb_top_level/SW(2)

add wave -divider "INPUTS: wireless remote (HT12D)"
add wave -label "VT"              /tb_top_level/GPIO(4)
add wave -label "D3 (0=pressed)" /tb_top_level/GPIO(3)
add wave -label "D2 (0=pressed)" /tb_top_level/GPIO(2)
add wave -label "D1 (0=pressed)" /tb_top_level/GPIO(1)
add wave -label "D0 (0=pressed)" /tb_top_level/GPIO(0)
add wave -label "decoded code"    /tb_top_level/dut/rf_code

add wave -divider "INPUTS: IR sensors (0 = obstacle)"
add wave -label "IR front"        /tb_top_level/GPIO(5)
add wave -label "IR back"         /tb_top_level/GPIO(6)
add wave -label "IR left"         /tb_top_level/GPIO(7)
add wave -label "IR right"        /tb_top_level/GPIO(8)

add wave -divider "CONTROL"
add wave -label "system power"    /tb_top_level/dut/power
add wave -label "police active"   /tb_top_level/dut/police_act
add wave -label "selected cmd"    /tb_top_level/dut/cmd
add wave -label "FSM state"       /tb_top_level/dut/u_safety/state
add wave -label "allowed move"    /tb_top_level/dut/move
add wave -label "blocked"         /tb_top_level/dut/blocked

add wave -divider "OUTPUTS"
add wave -label "IN1 IN2 IN3 IN4" /tb_top_level/motors
add wave -label "warning LED"     /tb_top_level/warn_led
add wave -label "buzzer"          /tb_top_level/buzzer
add wave -label "light RED"       /tb_top_level/light_red
add wave -label "light BLUE"      /tb_top_level/light_blue
add wave -label "HEX0 (command)"  -radix binary /tb_top_level/HEX0
add wave -label "HEX5 (status)"   -radix binary /tb_top_level/HEX5
add wave -label "brake light"     /tb_top_level/GPIO(18)
add wave -label "blink L"         /tb_top_level/GPIO(19)
add wave -label "blink R"         /tb_top_level/GPIO(20)

run -all
wave zoom full
