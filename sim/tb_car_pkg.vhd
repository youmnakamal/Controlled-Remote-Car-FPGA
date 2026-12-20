-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_car_pkg.vhd
--  Part    : testbench for the shared package
--
--  PURPOSE
--  -------
--  A package has no inputs/outputs, so there is no waveform to look at.
--  Instead this testbench CHECKS every important number with "assert":
--  if a value is wrong, ModelSim prints an ERROR in the transcript.
--  If everything is right, it prints "car_pkg: ALL CHECKS PASSED".
--
--  HOW TO RUN (ModelSim transcript):   do compile_all.do
--                                      vsim work.tb_car_pkg
--                                      run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_car_pkg is
    -- A testbench never has ports: it is the "whole world" of the simulation.
end entity tb_car_pkg;

architecture sim of tb_car_pkg is

    -- A dummy signal so the ModelSim wave window has something to display.
    signal dummy : std_logic := '0';

begin

    check_proc : process
        variable errors : natural := 0;

        -- Small helper: compare two integers and report a mismatch.
        procedure check_int (name : string; got : natural; expected : natural) is
        begin
            if got /= expected then
                report "WRONG " & name & ": got " & integer'image(got)
                       & ", expected " & integer'image(expected)
                       severity error;
                errors := errors + 1;
            end if;
        end procedure;

        -- Small helper: compare two 7-segment codes.
        procedure check_seg (name : string; got : seg_t; expected : seg_t) is
        begin
            if got /= expected then
                report "WRONG 7-segment code for " & name severity error;
                errors := errors + 1;
            end if;
        end procedure;

        -- number of '1' bits (pressed lines) in a remote code
        function ones (v : rf_code_t) return natural is
            variable n : natural := 0;
        begin
            for i in v'range loop
                if v(i) = '1' then n := n + 1; end if;
            end loop;
            return n;
        end function;

    begin
        -- ---------------------------------------------------------------
        -- 1. Timing constants (ticks at 50 MHz)
        -- ---------------------------------------------------------------
        check_int("SW_DEBOUNCE_TICKS",   SW_DEBOUNCE_TICKS,      500_000);
        check_int("IR_FILTER_TICKS",     IR_FILTER_TICKS,        250_000);
        check_int("RF_STABLE_TICKS",     RF_STABLE_TICKS,      1_000_000);
        check_int("CONFLICT_TICKS",      CONFLICT_TICKS,       5_000_000);
        check_int("REVERSE_PAUSE_TICKS", REVERSE_PAUSE_TICKS,  5_000_000);
        check_int("BEEP_PHASE_TICKS",    BEEP_PHASE_TICKS,    10_000_000);
        check_int("SIREN_PHASE_TICKS",   SIREN_PHASE_TICKS,   25_000_000);
        check_int("LIGHT_SWAP_TICKS",    LIGHT_SWAP_TICKS,    12_500_000);
        check_int("DISP_BLINK_TICKS",    DISP_BLINK_TICKS,    12_500_000);
        check_int("BLINKER_TICKS",       BLINKER_TICKS,       15_000_000);

        -- ---------------------------------------------------------------
        -- 2. Tone half-periods:  CLK / (2 * f)
        -- ---------------------------------------------------------------
        check_int("TONE_BEEP_HALF (1 kHz)",  TONE_BEEP_HALF, 25_000);
        check_int("TONE_LOW_HALF (600 Hz)",  TONE_LOW_HALF,  41_666);
        check_int("TONE_HIGH_HALF (1200 Hz)",TONE_HIGH_HALF, 20_833);

        -- ---------------------------------------------------------------
        -- 4. 7-segment letters (DP g f e d c b a, active-low)
        -- ---------------------------------------------------------------
        check_seg("F", cmd_to_seg(CMD_FWD),   "10001110");
        check_seg("b", cmd_to_seg(CMD_BWD),   "10000011");
        check_seg("L", cmd_to_seg(CMD_LEFT),  "11000111");
        check_seg("r", cmd_to_seg(CMD_RIGHT), "10101111");
        check_seg("S", cmd_to_seg(CMD_STOP),  "10010010");
        check_seg("O", SEG_O,                 "11000000");
        check_seg("P", SEG_P,                 "10001100");
        check_seg("blank", SEG_BLANK,         "11111111");

        -- ---------------------------------------------------------------
        -- 5. is_moving()
        -- ---------------------------------------------------------------
        if is_moving(CMD_STOP) then
            report "WRONG: is_moving(CMD_STOP) should be FALSE" severity error;
            errors := errors + 1;
        end if;
        if not (is_moving(CMD_FWD) and is_moving(CMD_BWD) and
                is_moving(CMD_LEFT) and is_moving(CMD_RIGHT)) then
            report "WRONG: is_moving() should be TRUE for F, B, L, R" severity error;
            errors := errors + 1;
        end if;

        -- ---------------------------------------------------------------
        -- 6. Remote codes: all different, and no two-direction combination
        --    (a conflict) equals a function code
        -- ---------------------------------------------------------------
        assert RF_FWD = "0001" and RF_BWD = "0010" and RF_LEFT = "0100" and
               RF_RIGHT = "1000" and RF_STOP = "0011"
            report "WRONG movement codes" severity error;
        if RF_POWER_ON = RF_POWER_OFF or RF_POLICE_ON = RF_POLICE_OFF or
           RF_POWER_ON = RF_POLICE_ON or RF_POWER_OFF = RF_POLICE_OFF then
            report "WRONG: two function codes are equal" severity error;
            errors := errors + 1;
        end if;
        -- every function code uses 3 lines, so 2 buttons can never make it
        check_int("lines in RF_POWER_ON",   ones(RF_POWER_ON),   3);
        check_int("lines in RF_POWER_OFF",  ones(RF_POWER_OFF),  3);
        check_int("lines in RF_POLICE_ON",  ones(RF_POLICE_ON),  3);
        check_int("lines in RF_POLICE_OFF", ones(RF_POLICE_OFF), 3);

        -- ---------------------------------------------------------------
        -- Final verdict
        -- ---------------------------------------------------------------
        dummy <= '1';
        wait for 10 ns;
        if errors = 0 then
            report "car_pkg: ALL CHECKS PASSED" severity note;
        else
            report "car_pkg: " & integer'image(errors) & " CHECK(S) FAILED"
                   severity failure;
        end if;
        wait;   -- stop this process forever -> simulation ends
    end process;

end architecture sim;
