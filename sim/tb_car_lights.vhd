-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_car_lights.vhd   (self-checking testbench)
--
--  BLINKER_TICKS shrunk to 5. Checks:
--   T1  system OFF -> every light off
--   T2  stopped -> brake on; moving forward -> brake off
--   T3  LEFT -> only the left blinker flashes; RIGHT -> only the right
--   T4  blocked -> both blinkers flash (hazard)
--   T5  headlights follow dark OR head_on, only while ON
--  Run:  vsim work.tb_car_lights ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_car_lights is
end entity tb_car_lights;

architecture sim of tb_car_lights is
    constant BK     : positive := 5;
    signal clk      : std_logic := '0';
    signal done     : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal power    : std_logic := '0';
    signal move     : cmd_t := CMD_STOP;
    signal blocked  : std_logic := '0';
    signal dark     : std_logic := '0';
    signal head_on  : std_logic := '0';
    signal head, brake, bl, br : std_logic;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.car_lights
        generic map (BLINKER_TICKS => BK)
        port map (clk => clk, rst_n => rst_n, power => power, move => move,
                  blocked => blocked, dark => dark, head_on => head_on,
                  headlight => head, brake => brake, blink_l => bl, blink_r => br);

    stim : process
        variable errors : natural := 0;
        variable nl, nr : natural;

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

        -- count how many clocks each blinker is on during 6 blink periods
        procedure count_blinks is
        begin
            nl := 0; nr := 0;
            for k in 1 to 6 * BK loop
                tick(1);
                if bl = '1' then nl := nl + 1; end if;
                if br = '1' then nr := nr + 1; end if;
            end loop;
        end procedure;

    begin
        rst_n <= '0'; tick(2); rst_n <= '1';

        -- T1
        dark <= '1'; head_on <= '1'; move <= CMD_LEFT; blocked <= '1'; tick(4);
        check(head = '0' and brake = '0' and bl = '0' and br = '0', "T1 all lights off while OFF");
        dark <= '0'; head_on <= '0'; move <= CMD_STOP; blocked <= '0';

        -- T2
        power <= '1'; tick(2);
        check(brake = '1', "T2 brake on when stopped");
        move <= CMD_FWD; tick(2);
        check(brake = '0', "T2 brake off when driving");

        -- T3
        move <= CMD_LEFT; tick(1);
        count_blinks;
        check(nl > 2 * BK and nl < 4 * BK and nr = 0, "T3 only the left blinker must flash on LEFT");
        move <= CMD_RIGHT; tick(1);
        count_blinks;
        check(nr > 2 * BK and nr < 4 * BK and nl = 0, "T3 only the right blinker must flash on RIGHT");

        -- T4
        move <= CMD_STOP; blocked <= '1'; tick(1);
        count_blinks;
        check(nl > 2 * BK and nr > 2 * BK, "T4 hazard: both blinkers must flash when blocked");
        blocked <= '0'; tick(2);
        check(bl = '0' and br = '0', "T4 blinkers off again");

        -- T5
        check(head = '0', "T5 headlights off in daylight");
        dark <= '1'; tick(2);
        check(head = '1', "T5 headlights on when dark");
        dark <= '0'; head_on <= '1'; tick(2);
        check(head = '1', "T5 headlights on when forced");

        if errors = 0 then
            report "tb_car_lights: ALL CHECKS PASSED" severity note;
        else
            report "tb_car_lights: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
