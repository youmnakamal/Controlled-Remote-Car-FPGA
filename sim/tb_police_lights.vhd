-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_police_lights.vhd   (self-checking testbench)
--
--  SWAP_TICKS is shrunk to 6. Checks                              (C31)
--   T1  disabled -> both lights off
--   T2  enabled  -> RED first, then BLUE, alternating every 6 clocks
--   T3  red and blue are never on together
--   T4  disabled again -> both off at once
--  Run:  vsim work.tb_police_lights ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity tb_police_lights is
end entity tb_police_lights;

architecture sim of tb_police_lights is
    constant SW     : positive := 6;
    signal clk      : std_logic := '0';
    signal done     : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal enable   : std_logic := '0';
    signal red, blue : std_logic;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.police_lights
        generic map (SWAP_TICKS => SW)
        port map (clk => clk, rst_n => rst_n, enable => enable,
                  red => red, blue => blue);

    stim : process
        variable errors : natural := 0;
        variable n_red, n_blue, swaps : natural;
        variable prev_red : std_logic;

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

    begin
        rst_n <= '0'; tick(2); rst_n <= '1';

        -- T1
        tick(20);
        check(red = '0' and blue = '0', "T1 lights must be off when disabled");

        -- T2 + T3
        enable <= '1'; tick(2);
        check(red = '1' and blue = '0', "T2 pattern must start with red");
        n_red := 0; n_blue := 0; swaps := 0; prev_red := red;
        for k in 1 to 8 * SW loop
            tick(1);
            check(not (red = '1' and blue = '1'), "T3 red and blue on together");
            check(red = '1' or blue = '1', "T3 one light must be on while enabled");
            if red = '1' then n_red := n_red + 1; else n_blue := n_blue + 1; end if;
            if red /= prev_red then swaps := swaps + 1; end if;
            prev_red := red;
        end loop;
        check(swaps = 8 or swaps = 7, "T2 expected 7-8 swaps in 8 periods, got " & integer'image(swaps));
        check(n_red = 4 * SW or n_red = 4 * SW + 1 or n_red = 4 * SW - 1,
              "T2 red and blue must share the time equally");

        -- T4
        enable <= '0'; tick(2);
        check(red = '0' and blue = '0', "T4 lights must go off when disabled");

        if errors = 0 then
            report "tb_police_lights: ALL CHECKS PASSED" severity note;
        else
            report "tb_police_lights: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
