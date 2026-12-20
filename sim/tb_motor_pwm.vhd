-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_motor_pwm.vhd   (self-checking testbench for the motor speed)
--
--  Uses the REAL speed values from car_pkg (base 75 %, left trim 90 %,
--  inner wheel 45 %) and counts, over one full PWM period (100 steps),
--  how many steps each IN pin is '1'. That count IS the duty in percent.
--  Also checks that a motor never gets forward and backward together.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
library work;
use work.car_pkg.all;

entity tb_motor_pwm is
end entity;

architecture sim of tb_motor_pwm is
    constant DL  : natural := (SPEED_BASE_PCT * SPEED_LEFT_TRIM)  / 100;
    constant DR  : natural := (SPEED_BASE_PCT * SPEED_RIGHT_TRIM) / 100;
    constant DLB : natural := (SPEED_BASE_PCT * SPEED_LEFT_TRIM_BWD) / 100;
    constant DLI : natural := (TURN_INNER_PCT * SPEED_LEFT_TRIM)  / 100;
    constant DRI : natural := (TURN_INNER_PCT * SPEED_RIGHT_TRIM) / 100;
    signal clk  : std_logic := '0';
    signal rstn : std_logic := '0';
    signal move : cmd_t := CMD_STOP;
    signal i1, i2, i3, i4 : std_logic;
    signal done : boolean := false;
begin
    clk <= not clk after 10 ns when not done else '0';

    dut : entity work.motor_map
        generic map (BASE_PCT => SPEED_BASE_PCT, LEFT_TRIM => SPEED_LEFT_TRIM, LEFT_TRIM_BWD => SPEED_LEFT_TRIM_BWD,
                     RIGHT_TRIM => SPEED_RIGHT_TRIM, TURN_PCT => TURN_INNER_PCT,
                     STEP_TICKS => 1)
        port map (clk, rstn, move, i1, i2, i3, i4);

    process
        variable errors : natural := 0;
        variable c1, c2, c3, c4 : natural;
        procedure measure (m : cmd_t; e1, e2, e3, e4 : natural; name : string) is
        begin
            move <= m;
            for k in 1 to 300 loop wait until rising_edge(clk); end loop;  -- settle
            c1 := 0; c2 := 0; c3 := 0; c4 := 0;
            for k in 1 to 100 loop
                wait until rising_edge(clk); wait for 1 ns;
                if i1 = '1' then c1 := c1 + 1; end if;
                if i2 = '1' then c2 := c2 + 1; end if;
                if i3 = '1' then c3 := c3 + 1; end if;
                if i4 = '1' then c4 := c4 + 1; end if;
                if (i1 = '1' and i2 = '1') or (i3 = '1' and i4 = '1') then
                    report name & ": forward and backward on together!" severity error;
                    errors := errors + 1;
                end if;
            end loop;
            if c1 /= e1 or c2 /= e2 or c3 /= e3 or c4 /= e4 then
                report name & ": duty IN1..IN4 = " & integer'image(c1) & " " & integer'image(c2) & " "
                       & integer'image(c3) & " " & integer'image(c4) severity error;
                errors := errors + 1;
            else
                report name & " OK: IN1..IN4 on for " & integer'image(c1) & "% " & integer'image(c2) & "% "
                       & integer'image(c3) & "% " & integer'image(c4) & "%" severity note;
            end if;
        end procedure;
    begin
        wait for 50 ns; rstn <= '1';
        measure(CMD_FWD,   DL,  0,  DR,  0,  "FWD");
        measure(CMD_BWD,   0,   DLB, 0,  DR, "BWD");
        measure(CMD_LEFT,  DLI, 0,  DR,  0,  "LEFT");
        measure(CMD_RIGHT, DL,  0,  DRI, 0,  "RIGHT");
        measure(CMD_STOP,  0,   0,  0,   0,  "STOP");
        if errors = 0 then
            report "tb_motor_pwm: ALL CHECKS PASSED" severity note;
        else
            report "tb_motor_pwm: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= true; wait;
    end process;
end architecture;
