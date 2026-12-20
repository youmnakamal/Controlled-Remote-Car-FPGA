# =============================================================================
#  CSEN 605 - Project I: Controlled Remote Car
#  compile_all.do  -  compiles every VHDL file in the right order (ModelSim)
#
#  HOW TO USE
#   1. ModelSim: File -> Change Directory... -> choose the "sim" folder.
#   2. Transcript:   do compile_all.do
#   3. Then run one testbench, for example:
#          vsim work.tb_safety_ctrl
#          add wave -r /*
#          run -all
#      or the full-system story (for the video):
#          do wave_top.do
#      or every testbench one after the other:
#          do run_all_tests.do
#
#  ORDER MATTERS: a file can only be compiled after the files it uses.
# =============================================================================

if {[file exists work]} { vdel -lib work -all }
vlib work
vmap work work

# ---- design files (also used by Quartus) -----------------------------------
vcom -93 -work work ../src/car_pkg.vhd
vcom -93 -work work ../src/sync_debounce.vhd
vcom -93 -work work ../src/tick_gen.vhd
vcom -93 -work work ../src/rf_decoder.vhd
vcom -93 -work work ../src/command_latch.vhd
vcom -93 -work work ../src/safety_ctrl.vhd
vcom -93 -work work ../src/motor_map.vhd
vcom -93 -work work ../src/police_lights.vhd
vcom -93 -work work ../src/sound_gen.vhd
vcom -93 -work work ../src/seg7_driver.vhd
vcom -93 -work work ../src/car_lights.vhd
vcom -93 -work work ../src/top_level.vhd

# ---- testbenches (ModelSim only) -------------------------------------------
vcom -93 -work work tb_car_pkg.vhd
vcom -93 -work work tb_sync_debounce.vhd
vcom -93 -work work tb_tick_gen.vhd
vcom -93 -work work tb_rf_decoder.vhd
vcom -93 -work work tb_command_latch.vhd
vcom -93 -work work tb_safety_ctrl.vhd
vcom -93 -work work tb_motor_map.vhd
vcom -93 -work work tb_motor_pwm.vhd
vcom -93 -work work tb_police_lights.vhd
vcom -93 -work work tb_sound_gen.vhd
vcom -93 -work work tb_seg7_driver.vhd
vcom -93 -work work tb_car_lights.vhd
vcom -93 -work work tb_top_level.vhd

echo "compile_all.do: all files compiled."
