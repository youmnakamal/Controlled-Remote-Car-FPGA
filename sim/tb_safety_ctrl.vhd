-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_safety_ctrl.vhd   (self-checking testbench)
--
--  PAUSE_TICKS is shrunk to 8. Checks the priority rule and every
--  obstacle case of the design document:
--   T1  power off -> STOP whatever the command                      (C5)
--   T2  F with no obstacle -> FWD
--   T3  obstacle appears in front while driving F -> STOP + blocked  (C21, C24)
--   T4  obstacle removed -> FWD again by itself, blocked = 0          (C25)
--   T5  front blocked, user selects B -> pause, then BWD              (C22, C12)
--   T6  driving B, obstacle in front -> keeps going B, no warning     (C26)
--   T7  front blocked, user selects F while driving B -> STOP + blocked (C29)
--   T8  back / left / right obstacles block B / L / R                 (C27)
--   T9  front blocked, L selected (left clear) -> LEFT                (C23)
--   T10 S with obstacles all around -> STOP, NO warning               (C28)
--   T11 stopped longer than the pause, new direction -> starts at once (C14)
--   T12 F -> L while moving: motors 0 for the pause, then LEFT        (C13)
--   T13 power off while blocked -> OFF (no warning)                   (priority)
--  Run:  vsim work.tb_safety_ctrl ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_safety_ctrl is
end entity tb_safety_ctrl;

architecture sim of tb_safety_ctrl is
    constant P      : positive := 8;
    signal clk      : std_logic := '0';
    signal done     : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal power    : std_logic := '0';
    signal cmd      : cmd_t := CMD_STOP;
    signal of_s, ob_s, ol_s, or_s : std_logic := '0';   -- obstacles
    signal move     : cmd_t;
    signal blocked  : std_logic;
    signal pausing  : std_logic;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.safety_ctrl
        generic map (PAUSE_TICKS => P)
        port map (clk => clk, rst_n => rst_n, power => power, cmd => cmd,
                  obs_front => of_s, obs_back => ob_s,
                  obs_left => ol_s, obs_right => or_s,
                  move => move, blocked => blocked, pausing => pausing);

    stim : process
        variable errors : natural := 0;
        variable c      : natural;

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

        -- wait until move = target (max "limit" clocks); return clocks waited
        procedure wait_move (target : cmd_t; limit : natural; waited : out natural) is
            variable k : natural := 0;
        begin
            while move /= target and k < limit loop
                tick(1);
                k := k + 1;
            end loop;
            waited := k;
        end procedure;

    begin
        rst_n <= '0'; tick(3);
        check(move = CMD_STOP and blocked = '0', "reset: STOP, not blocked");
        rst_n <= '1';

        -- T1
        cmd <= CMD_FWD; tick(5);
        check(move = CMD_STOP, "T1 power off must stop the car");

        -- T2
        power <= '1'; tick(2);
        check(move = CMD_FWD, "T2 F with no obstacle must drive forward");

        -- T3
        of_s <= '1'; tick(1);
        check(move = CMD_STOP, "T3 front obstacle must stop F within 1 clock");
        check(blocked = '1', "T3 blocked must be 1");

        -- T4
        tick(20);
        of_s <= '0'; tick(2);
        check(move = CMD_FWD, "T4 car must continue when the obstacle is gone");
        check(blocked = '0', "T4 blocked must be 0 again");

        -- T5: front blocked, then B selected
        of_s <= '1'; tick(2);
        cmd <= CMD_BWD; tick(1);
        check(move = CMD_STOP, "T5 B right after F must first pause");
        check(pausing = '1', "T5 pausing flag must be 1");
        wait_move(CMD_BWD, 3 * P, c);
        check(move = CMD_BWD, "T5 B must start after the pause");
        check(c >= P - 3 and c <= P + 2, "T5 pause length wrong: " & integer'image(c));

        -- T6: driving B with front obstacle
        tick(10);
        check(move = CMD_BWD and blocked = '0', "T6 B must keep going, no warning");

        -- T7: user selects F while front is blocked
        cmd <= CMD_FWD; tick(1);
        check(move = CMD_STOP, "T7 F must be refused at once");
        check(blocked = '1', "T7 blocked must be 1");
        of_s <= '0';

        -- T8: back / left / right
        cmd <= CMD_STOP; tick(2 * P);
        cmd <= CMD_BWD; ob_s <= '1'; tick(2);
        check(move = CMD_STOP and blocked = '1', "T8 back obstacle must block B");
        ob_s <= '0'; cmd <= CMD_STOP; tick(2 * P);
        cmd <= CMD_LEFT; ol_s <= '1'; tick(2);
        check(move = CMD_STOP and blocked = '1', "T8 left obstacle must block L");
        ol_s <= '0'; cmd <= CMD_STOP; tick(2 * P);
        cmd <= CMD_RIGHT; or_s <= '1'; tick(2);
        check(move = CMD_STOP and blocked = '1', "T8 right obstacle must block R");
        or_s <= '0'; cmd <= CMD_STOP; tick(2 * P);

        -- T9: front blocked but left clear
        of_s <= '1'; cmd <= CMD_LEFT; tick(2);
        check(move = CMD_LEFT and blocked = '0', "T9 L must work while only the front is blocked");

        -- T10: S with obstacles everywhere
        cmd <= CMD_STOP; of_s <= '1'; ob_s <= '1'; ol_s <= '1'; or_s <= '1'; tick(2);
        check(move = CMD_STOP and blocked = '0', "T10 S with obstacles: STOP, no warning");
        of_s <= '0'; ob_s <= '0'; ol_s <= '0'; or_s <= '0';

        -- T11: stopped long enough, new direction starts immediately
        tick(2 * P);
        cmd <= CMD_RIGHT; tick(1);
        check(move = CMD_RIGHT, "T11 R after a long stop must start at once");

        -- T12: F -> L while moving
        cmd <= CMD_FWD; tick(2 * P);          -- R -> F pause, then F
        check(move = CMD_FWD, "T12 F must be running");
        cmd <= CMD_LEFT; tick(1);
        check(move = CMD_STOP and pausing = '1', "T12 F -> L must pause first");
        wait_move(CMD_LEFT, 3 * P, c);
        check(move = CMD_LEFT, "T12 L must start after the pause");

        -- T13: power off while blocked
        cmd <= CMD_LEFT; ol_s <= '1'; tick(2);
        check(blocked = '1', "T13 L blocked");
        power <= '0'; tick(1);
        check(move = CMD_STOP and blocked = '0', "T13 OFF has priority over the warning");

        if errors = 0 then
            report "tb_safety_ctrl: ALL CHECKS PASSED" severity note;
        else
            report "tb_safety_ctrl: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
