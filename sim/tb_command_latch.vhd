-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_command_latch.vhd   (self-checking testbench)
--
--  CONFLICT_TICKS is shrunk to 10. Checks:
--   T1  events while OFF (enable = 0) are ignored                   (C8)
--   T2  one F event -> command stays F (latched)                    (C10)
--   T3  the same letter again inside the window -> still F          (C16)
--   T4  a DIFFERENT direction inside the window -> STOP (conflict)  (C15)
--   T5  a different direction AFTER the window -> accepted
--   T6  stop event -> STOP
--   T7  power off while driving -> STOP; power on again -> stays STOP  (C4, C6)
--  Run:  vsim work.tb_command_latch ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_command_latch is
end entity tb_command_latch;

architecture sim of tb_command_latch is
    constant W       : positive := 10;
    signal clk       : std_logic := '0';
    signal done      : std_logic := '0';
    signal rst_n     : std_logic := '0';
    signal enable    : std_logic := '0';
    signal dir_evt   : std_logic := '0';
    signal dir_cmd   : cmd_t := CMD_STOP;
    signal stop_evt  : std_logic := '0';
    signal cmd       : cmd_t;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.command_latch
        generic map (CONFLICT_TICKS => W)
        port map (clk => clk, rst_n => rst_n, enable => enable,
                  dir_evt => dir_evt, dir_cmd => dir_cmd,
                  stop_evt => stop_evt, cmd => cmd);

    stim : process
        variable errors : natural := 0;

        procedure tick (count : natural) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;
        end procedure;

        procedure check (cond : boolean; msg : string) is
        begin
            if not cond then
                report "FAIL: " & msg severity error;
                errors := errors + 1;
            end if;
        end procedure;

        -- one-clock direction event
        procedure send_dir (c : cmd_t) is
        begin
            dir_cmd <= c; dir_evt <= '1';
            tick(1);
            dir_evt <= '0';
            tick(1);
        end procedure;

        procedure send_stop is
        begin
            stop_evt <= '1'; tick(1);
            stop_evt <= '0'; tick(1);
        end procedure;

    begin
        rst_n <= '0'; tick(3);
        check(cmd = CMD_STOP, "reset: cmd must be STOP");
        rst_n <= '1'; tick(2);

        -- T1
        send_dir(CMD_FWD);
        check(cmd = CMD_STOP, "T1 events while OFF must be ignored");

        enable <= '1'; tick(2);

        -- T2
        send_dir(CMD_FWD);
        check(cmd = CMD_FWD, "T2 F must be stored");
        tick(5 * W);
        check(cmd = CMD_FWD, "T2 F must stay latched");

        -- T3
        send_dir(CMD_FWD);
        tick(2);
        send_dir(CMD_FWD);
        check(cmd = CMD_FWD, "T3 same letter twice is not a conflict");

        -- T4
        tick(2 * W);
        send_dir(CMD_LEFT);
        check(cmd = CMD_LEFT, "T4 L after the window must be accepted");
        tick(2);
        send_dir(CMD_BWD);                -- only ~3 clocks after L
        check(cmd = CMD_STOP, "T4 B right after L must be a conflict -> STOP");

        -- T5
        tick(2 * W);
        send_dir(CMD_RIGHT);
        check(cmd = CMD_RIGHT, "T5 R after the window must be accepted");

        -- T6
        send_stop;
        check(cmd = CMD_STOP, "T6 stop event must give STOP");

        -- T7
        tick(2 * W);
        send_dir(CMD_FWD);
        check(cmd = CMD_FWD, "T7 F accepted");
        enable <= '0'; tick(2);
        check(cmd = CMD_STOP, "T7 power off must clear the command");
        enable <= '1'; tick(5);
        check(cmd = CMD_STOP, "T7 after power on the car must wait (STOP)");

        if errors = 0 then
            report "tb_command_latch: ALL CHECKS PASSED" severity note;
        else
            report "tb_command_latch: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
