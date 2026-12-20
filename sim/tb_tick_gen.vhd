-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_tick_gen.vhd   (self-checking testbench)
--
--  Checks (PERIOD_TICKS shrunk to 5):
--   T1  ticks come exactly every 5 clocks
--   T2  each tick is exactly one clock wide
--   T3  while clr = '1' there are no ticks; after clr the first tick
--       comes a full period later
--  Run:  vsim work.tb_tick_gen ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity tb_tick_gen is
end entity tb_tick_gen;

architecture sim of tb_tick_gen is
    constant P   : positive := 5;
    signal clk   : std_logic := '0';
    signal done  : std_logic := '0';
    signal rst_n : std_logic := '0';
    signal clr   : std_logic := '0';
    signal tick  : std_logic;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.tick_gen
        generic map (PERIOD_TICKS => P)
        port map (clk => clk, rst_n => rst_n, clr => clr, tick => tick);

    stim : process
        variable errors : natural := 0;
        variable gap    : natural;

        procedure tick_n (n : natural) is
        begin
            for i in 1 to n loop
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

        -- count clocks until the next tick
        procedure wait_tick (count : out natural) is
            variable c : natural := 0;
        begin
            loop
                tick_n(1);
                c := c + 1;
                exit when tick = '1' or c > 50;
            end loop;
            count := c;
        end procedure;

    begin
        rst_n <= '0'; tick_n(2);
        check(tick = '0', "no tick during reset");
        rst_n <= '1';

        -- T1 + T2
        wait_tick(gap);                 -- first tick (phase alignment)
        for k in 1 to 4 loop
            tick_n(1);
            check(tick = '0', "T2 tick must be one clock wide");
            wait_tick(gap);
            check(gap = P - 1, "T1 tick spacing should be " & integer'image(P)
                                   & ", got " & integer'image(gap + 1));
        end loop;

        -- T3: clr holds it
        clr <= '1';
        for k in 1 to 3 * P loop
            tick_n(1);
            check(tick = '0', "T3 no tick while clr = 1");
        end loop;
        clr <= '0';
        wait_tick(gap);
        check(gap = P, "T3 first tick after clr should come after a full period, got "
                           & integer'image(gap));

        if errors = 0 then
            report "tb_tick_gen: ALL CHECKS PASSED" severity note;
        else
            report "tb_tick_gen: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
