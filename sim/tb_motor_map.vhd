-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_motor_map.vhd   (self-checking testbench)
--
--  Checks the L298N truth table for all 5 movements              (C9)
--  and that no motor ever gets IN = 1,1.
--  Run:  vsim work.tb_motor_map ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_motor_map is
end entity tb_motor_map;

architecture sim of tb_motor_map is
    signal clk   : std_logic := '0';
    signal done  : std_logic := '0';
    signal rst_n : std_logic := '0';
    signal move  : cmd_t := CMD_STOP;
    signal in1, in2, in3, in4 : std_logic;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.motor_map
        port map (clk => clk, rst_n => rst_n, move => move,
                  in1 => in1, in2 => in2, in3 => in3, in4 => in4);

    stim : process
        variable errors : natural := 0;
        variable pins   : std_logic_vector(3 downto 0);

        procedure tick (count : natural) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;
        end procedure;

        procedure expect (m : cmd_t; pattern : std_logic_vector(3 downto 0); name : string) is
        begin
            move <= m;
            tick(2);
            pins := in1 & in2 & in3 & in4;
            if pins /= pattern then
                report "FAIL: wrong IN1-IN4 for " & name severity error;
                errors := errors + 1;
            end if;
            if (in1 = '1' and in2 = '1') or (in3 = '1' and in4 = '1') then
                report "FAIL: a motor got 1,1 for " & name severity error;
                errors := errors + 1;
            end if;
        end procedure;

    begin
        rst_n <= '0'; tick(2);
        pins := in1 & in2 & in3 & in4;
        if pins /= "0000" then
            report "FAIL: outputs must be 0000 in reset" severity error;
            errors := errors + 1;
        end if;
        rst_n <= '1';

        expect(CMD_FWD,   "1010", "FWD");
        expect(CMD_BWD,   "0101", "BWD");
        expect(CMD_LEFT,  "0010", "LEFT");
        expect(CMD_RIGHT, "1000", "RIGHT");
        expect(CMD_STOP,  "0000", "STOP");

        if errors = 0 then
            report "tb_motor_map: ALL CHECKS PASSED" severity note;
        else
            report "tb_motor_map: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
