-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_rf_decoder.vhd   (self-checking testbench)
--
--  The testbench plays the role of the HT12D: it sets D0-D3 (active-low,
--  like the real chip) and raises VT while a "button" is held.
--  STABLE_TICKS is shrunk to 4.
--
--  Checks:
--   T1  F, B, L, R presses -> exactly one dir_evt with the right command
--   T2  holding a button for a long time -> still ONE event        (C11)
--   T3  releasing the button -> no event, nothing changes
--   T4  S -> stop_evt
--   T5  ON / OFF -> power_req 1 / 0 ; POLICE ON / OFF -> police_req 1 / 0
--   T6  two direction buttons together (e.g. L+R = "1100") -> stop_evt (C17)
--   T7  holding F, then also pressing B ("0011") -> stop_evt
--   T8  VT glitch shorter than 4 clocks -> ignored
--   T9  data flicker shorter than 4 clocks while VT is high -> ignored (C18)
--   T10 unknown code "1111" -> stop_evt
--   T11 the ACTIVE_LOW = false version (ready-made kit polarity) works too
--  Run:  vsim work.tb_rf_decoder ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_rf_decoder is
end entity tb_rf_decoder;

architecture sim of tb_rf_decoder is
    constant STB    : positive := 4;
    signal clk      : std_logic := '0';
    signal done     : std_logic := '0';
    signal rst_n    : std_logic := '0';

    -- wires from the "HT12D" (active-low data, like the real chip)
    signal rf_d     : std_logic_vector(3 downto 0) := "1111";
    signal rf_vt    : std_logic := '0';

    signal dir_evt, stop_evt, power_req, police_req, vt_clean : std_logic;
    signal dir_cmd  : cmd_t;
    signal code     : rf_code_t;

    -- second DUT with active-high inputs
    signal kit_d    : std_logic_vector(3 downto 0) := "0000";
    signal kit_vt   : std_logic := '0';
    signal kit_evt, kit_stop, kit_pwr, kit_pol, kit_vtc : std_logic;
    signal kit_cmd  : cmd_t;
    signal kit_code : rf_code_t;

    -- event counters filled by the monitor process
    signal n_dir, n_stop : natural := 0;
    signal last_cmd      : cmd_t := CMD_STOP;
    signal n_kit         : natural := 0;
    signal kit_last      : cmd_t := CMD_STOP;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.rf_decoder
        generic map (STABLE_TICKS => STB, ACTIVE_LOW => true)
        port map (clk => clk, rst_n => rst_n, rf_d => rf_d, rf_vt => rf_vt,
                  dir_evt => dir_evt, dir_cmd => dir_cmd, stop_evt => stop_evt,
                  power_req => power_req, police_req => police_req,
                  vt_clean => vt_clean, code_clean => code);

    dut_kit : entity work.rf_decoder
        generic map (STABLE_TICKS => STB, ACTIVE_LOW => false)
        port map (clk => clk, rst_n => rst_n, rf_d => kit_d, rf_vt => kit_vt,
                  dir_evt => kit_evt, dir_cmd => kit_cmd, stop_evt => kit_stop,
                  power_req => kit_pwr, police_req => kit_pol,
                  vt_clean => kit_vtc, code_clean => kit_code);

    -- counts every event pulse
    monitor : process (clk)
    begin
        if rising_edge(clk) then
            if dir_evt = '1' then
                n_dir    <= n_dir + 1;
                last_cmd <= dir_cmd;
            end if;
            if stop_evt = '1' then
                n_stop <= n_stop + 1;
            end if;
            if kit_evt = '1' then
                n_kit    <= n_kit + 1;
                kit_last <= kit_cmd;
            end if;
        end if;
    end process;

    stim : process
        variable errors : natural := 0;
        variable d0, s0 : natural;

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

        -- hold a remote button (given as PRESSED lines) for "hold" clocks,
        -- then release it and wait a little
        procedure press (code_in : rf_code_t; hold : natural) is
        begin
            rf_d  <= not code_in;     -- HT12D: pressed line = '0'
            rf_vt <= '1';
            tick(hold);
            rf_vt <= '0';
            tick(STB + 6);
        end procedure;

        -- press one button and check that exactly one direction event came
        procedure expect_dir (code_in : rf_code_t; c : cmd_t; name : string) is
        begin
            d0 := n_dir; s0 := n_stop;
            press(code_in, 3 * STB);
            check(n_dir = d0 + 1, name & ": expected exactly one dir_evt, got "
                                  & integer'image(n_dir - d0));
            check(last_cmd = c, name & ": wrong command");
            check(n_stop = s0, name & ": unexpected stop_evt");
        end procedure;

        -- press one button and check that exactly one stop event came
        procedure expect_stop (code_in : rf_code_t; name : string) is
        begin
            d0 := n_dir; s0 := n_stop;
            press(code_in, 3 * STB);
            check(n_stop = s0 + 1, name & ": expected exactly one stop_evt, got "
                                   & integer'image(n_stop - s0));
            check(n_dir = d0, name & ": unexpected dir_evt");
        end procedure;

    begin
        rst_n <= '0'; tick(3);
        check(power_req = '0' and police_req = '0', "reset: requests must be 0");
        rst_n <= '1'; tick(3);

        -- T1
        expect_dir(RF_FWD,   CMD_FWD,   "T1 F");
        expect_dir(RF_BWD,   CMD_BWD,   "T1 B");
        expect_dir(RF_LEFT,  CMD_LEFT,  "T1 L");
        expect_dir(RF_RIGHT, CMD_RIGHT, "T1 R");

        -- T2 + T3: long hold, then release
        d0 := n_dir;
        press(RF_FWD, 40 * STB);
        check(n_dir = d0 + 1, "T2 long hold must give exactly one event");
        check(vt_clean = '0', "T3 vt_clean must drop after release");

        -- T4
        expect_stop(RF_STOP, "T4 S");

        -- T5
        d0 := n_dir; s0 := n_stop;
        press(RF_POWER_ON, 3 * STB);
        check(power_req = '1', "T5 ON must set power_req");
        press(RF_POLICE_ON, 3 * STB);
        check(police_req = '1', "T5 POLICE ON must set police_req");
        check(power_req = '1', "T5 power_req must stay 1");
        press(RF_POLICE_OFF, 3 * STB);
        check(police_req = '0', "T5 POLICE OFF must clear police_req");
        press(RF_POWER_OFF, 3 * STB);
        check(power_req = '0', "T5 OFF must clear power_req");
        check(n_dir = d0 and n_stop = s0, "T5 function buttons must not give movement events");

        -- T6: two direction buttons together
        expect_stop("1100", "T6 L+R");
        expect_stop("0101", "T6 F+L");
        expect_stop("1010", "T6 B+R");

        -- T7: hold F, then also press B
        d0 := n_dir; s0 := n_stop;
        rf_d <= not RF_FWD; rf_vt <= '1'; tick(3 * STB);
        rf_d <= not "0011";               tick(3 * STB);
        rf_vt <= '0';                     tick(STB + 6);
        check(n_dir = d0 + 1,  "T7 F must be seen first");
        check(n_stop = s0 + 1, "T7 adding B must give a stop_evt");

        -- T8: VT glitch of 2 clocks
        d0 := n_dir; s0 := n_stop;
        rf_d <= not RF_LEFT; rf_vt <= '1'; tick(2);
        rf_vt <= '0'; tick(STB + 6);
        check(n_dir = d0 and n_stop = s0, "T8 short VT glitch must be ignored");

        -- T9: data flicker while holding R
        d0 := n_dir; s0 := n_stop;
        rf_d <= not RF_RIGHT; rf_vt <= '1'; tick(3 * STB);
        rf_d <= not "1111";               tick(2);       -- 2-clock flicker
        rf_d <= not RF_RIGHT;             tick(3 * STB);
        rf_vt <= '0';                     tick(STB + 6);
        check(n_dir = d0 + 1, "T9 R must give exactly one event");
        check(n_stop = s0, "T9 short flicker must be ignored");

        -- T10: unknown code
        expect_stop("1111", "T10 unknown 1111");

        -- T11: active-high kit
        kit_d <= RF_BWD; kit_vt <= '1'; tick(3 * STB);
        kit_vt <= '0'; tick(STB + 6);
        check(n_kit = 1 and kit_last = CMD_BWD, "T11 active-high version must decode B");

        if errors = 0 then
            report "tb_rf_decoder: ALL CHECKS PASSED" severity note;
        else
            report "tb_rf_decoder: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
