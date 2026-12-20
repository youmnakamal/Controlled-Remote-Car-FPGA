# =============================================================================
#  run_all_tests.do  -  runs every self-checking testbench one after another.
#  Use after "do compile_all.do". Each testbench prints
#  "<name>: ALL CHECKS PASSED" in the transcript (or the failed checks).
# =============================================================================

set tbs {tb_car_pkg tb_sync_debounce tb_tick_gen tb_rf_decoder tb_command_latch
         tb_safety_ctrl tb_motor_map tb_motor_pwm tb_police_lights tb_sound_gen
         tb_seg7_driver tb_car_lights tb_top_level}

foreach tb $tbs {
    echo "================ $tb ================"
    vsim -quiet work.$tb
    run -all
    quit -sim
}
echo "run_all_tests.do: finished. Look for ALL CHECKS PASSED above."
