-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_seg7_driver.vhd   (self-checking testbench)
--
--  BLINK_TICKS shrunk to 5. Checks every row of the display table (C37):
--   T1  OFF -> "OFF" on HEX5-3, rest blank
--   T2  ON  -> letters F b L r S on HEX0, HEX5-1 blank
--   T3  police -> "POL" on HEX5-3 and the letter on HEX0
--   T4  blocked -> HEX0 blinks (letter / blank / letter ...)
--   T5  OFF wins over police
--  Run:  vsim work.tb_seg7_driver ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_seg7_driver is
end entity tb_seg7_driver;

architecture sim of tb_seg7_driver is
    constant BL     : positive := 5;
    signal clk      : std_logic := '0';
    signal done     : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal power    : std_logic := '0';
    signal police   : std_logic := '0';
    signal cmd      : cmd_t := CMD_STOP;
    signal blocked  : std_logic := '0';
    signal h0, h1, h2, h3, h4, h5 : seg_t;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.seg7_driver
        generic map (BLINK_TICKS => BL)
        port map (clk => clk, rst_n => rst_n, power => power, police => police,
                  cmd => cmd, blocked => blocked,
                  hex0 => h0, hex1 => h1, hex2 => h2, hex3 => h3, hex4 => h4, hex5 => h5);

    stim : process
        variable errors : natural := 0;
        variable n_on, n_off : natural;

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

        procedure expect_letter (c : cmd_t; code : seg_t; name : string) is
        begin
            cmd <= c; tick(2);
            check(h0 = code, "T2 HEX0 must show " & name);
            check(h5 = SEG_BLANK and h4 = SEG_BLANK and h3 = SEG_BLANK and
                  h2 = SEG_BLANK and h1 = SEG_BLANK, "T2 other displays must be blank");
        end procedure;

    begin
        rst_n <= '0'; tick(2); rst_n <= '1';

        -- T1
        tick(2);
        check(h5 = SEG_O and h4 = SEG_F and h3 = SEG_F, "T1 OFF must show O F F");
        check(h2 = SEG_BLANK and h1 = SEG_BLANK and h0 = SEG_BLANK, "T1 rest must be blank");

        -- T2
        power <= '1';
        expect_letter(CMD_FWD,   SEG_F, "F");
        expect_letter(CMD_BWD,   SEG_B, "b");
        expect_letter(CMD_LEFT,  SEG_L, "L");
        expect_letter(CMD_RIGHT, SEG_R, "r");
        expect_letter(CMD_STOP,  SEG_S, "S");

        -- T3
        police <= '1'; cmd <= CMD_LEFT; tick(2);
        check(h5 = SEG_P and h4 = SEG_O and h3 = SEG_L, "T3 police must show P O L");
        check(h0 = SEG_L, "T3 HEX0 must still show the command");

        -- T4
        police <= '0'; cmd <= CMD_FWD; blocked <= '1'; tick(2);
        check(h0 = SEG_F, "T4 blinking must start with the letter visible");
        n_on := 0; n_off := 0;
        for k in 1 to 6 * BL loop
            tick(1);
            if h0 = SEG_F then n_on := n_on + 1;
            elsif h0 = SEG_BLANK then n_off := n_off + 1;
            else check(false, "T4 HEX0 must be F or blank while blinking");
            end if;
        end loop;
        check(n_on >= 2 * BL and n_off >= 2 * BL, "T4 HEX0 must blink");
        blocked <= '0'; tick(2);
        check(h0 = SEG_F, "T4 letter steady again when no longer blocked");

        -- T5
        police <= '1'; power <= '0'; tick(2);
        check(h5 = SEG_O and h4 = SEG_F and h3 = SEG_F and h0 = SEG_BLANK,
              "T5 OFF must win over police");

        if errors = 0 then
            report "tb_seg7_driver: ALL CHECKS PASSED" severity note;
        else
            report "tb_seg7_driver: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
