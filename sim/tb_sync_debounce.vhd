-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_sync_debounce.vhd   (self-checking testbench)
--
--  Checks (STABLE_TICKS shrunk to 4 so the run is short):
--   T1  after reset the output equals INIT_VALUE ('0' and '1' versions)
--   T2  bouncing input (pulses shorter than 4 clocks) never changes dout  (C30)
--   T3  a stable new level is accepted, not earlier than 4 clocks
--   T4  a short glitch back to 0 is ignored
--   T5  a stable return to 0 is accepted
--  Run:  vsim work.tb_sync_debounce ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity tb_sync_debounce is
end entity tb_sync_debounce;

architecture sim of tb_sync_debounce is
    constant N      : positive := 4;          -- STABLE_TICKS for the test
    signal clk      : std_logic := '0';
    signal done     : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal din      : std_logic := '0';
    signal dout     : std_logic;
    signal din_hi   : std_logic := '1';
    signal dout_hi  : std_logic;
begin

    -- 50 MHz clock (20 ns period); stops when done = '1'
    clk <= not clk after 10 ns when done = '0' else '0';

    -- Unit under test, idle level '0' (like a switch)
    dut : entity work.sync_debounce
        generic map (STABLE_TICKS => N, INIT_VALUE => '0')
        port map (clk => clk, rst_n => rst_n, din => din, dout => dout);

    -- Second copy, idle level '1' (like an IR sensor)
    dut_hi : entity work.sync_debounce
        generic map (STABLE_TICKS => N, INIT_VALUE => '1')
        port map (clk => clk, rst_n => rst_n, din => din_hi, dout => dout_hi);

    stim : process
        variable errors : natural := 0;
        variable cycles : natural;

        procedure tick (count : natural) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;     -- look at outputs just after the edge
        end procedure;

        procedure check (cond : boolean; msg : string) is
        begin
            if not cond then
                report "FAIL: " & msg severity error;
                errors := errors + 1;
            end if;
        end procedure;

    begin
        -- ---- T1: reset ----
        rst_n <= '0'; tick(3);
        check(dout = '0',    "T1 reset value should be 0");
        check(dout_hi = '1', "T1 reset value of IR version should be 1");
        rst_n <= '1'; tick(2);

        -- ---- T2: bouncing input, every pulse shorter than N ----
        for k in 1 to 5 loop
            din <= '1'; tick(2);
            din <= '0'; tick(1);
            check(dout = '0', "T2 bounce must not change dout");
        end loop;
        din <= '1'; tick(3);
        din <= '0'; tick(N + 4);
        check(dout = '0', "T2 output must still be 0 after bouncing");

        -- ---- T3: stable '1' is accepted after N cycles ----
        din <= '1';
        cycles := 0;
        while dout = '0' and cycles < 20 loop
            tick(1);
            cycles := cycles + 1;
        end loop;
        check(dout = '1', "T3 stable 1 never accepted");
        check(cycles >= N, "T3 accepted too early: " & integer'image(cycles) & " cycles");
        check(cycles <= N + 3, "T3 accepted too late: " & integer'image(cycles) & " cycles");

        -- ---- T4: glitch to 0 shorter than N ----
        din <= '0'; tick(2);
        din <= '1'; tick(N + 4);
        check(dout = '1', "T4 short glitch must be ignored");

        -- ---- T5: stable 0 accepted ----
        din <= '0'; tick(N + 4);
        check(dout = '0', "T5 stable 0 must be accepted");

        -- ---- IR version: obstacle (0) accepted, flicker ignored ----
        din_hi <= '0'; tick(2); din_hi <= '1'; tick(N + 4);
        check(dout_hi = '1', "IR flicker must be ignored");
        din_hi <= '0'; tick(N + 4);
        check(dout_hi = '0', "IR obstacle must be accepted");

        -- ---- verdict ----
        if errors = 0 then
            report "tb_sync_debounce: ALL CHECKS PASSED" severity note;
        else
            report "tb_sync_debounce: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
