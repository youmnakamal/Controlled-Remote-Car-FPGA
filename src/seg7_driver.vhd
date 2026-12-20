-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : seg7_driver.vhd
--
--  PURPOSE
--  -------
--  Drives the six 7-segment displays of the DE10-Lite (task 12):
--
--     condition                 HEX5 HEX4 HEX3   HEX2 HEX1   HEX0
--     system OFF                 O    F    F     -    -      -
--     ON, normal                 -    -    -     -    -      F / b / L / r / S
--     ON, police mode            P    O    L     -    -      F / b / L / r / S
--     selected dir. blocked      (as above)      -    -      letter BLINKS (0.25 s)
--     ("-" = blank)
--
--  HEX0 always shows the command the user selected, so the command is
--  visible in Police Mode too. The blinking letter shows at a glance that
--  this command is being refused because of an obstacle.
--
--  The displays are ACTIVE-LOW (common anode): '0' lights a segment. The
--  codes come from car_pkg. Outputs are registered (no flicker/glitches).
--
--  GENERIC
--    BLINK_TICKS : blink half-period. Board 12,500,000 (0.25 s).
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity seg7_driver is
    generic (
        BLINK_TICKS : positive := 12_500_000
    );
    port (
        clk     : in  std_logic;
        rst_n   : in  std_logic;
        power   : in  std_logic;   -- '1' = system ON
        police  : in  std_logic;   -- '1' = police mode active
        cmd     : in  cmd_t;       -- command selected by the user
        blocked : in  std_logic;   -- '1' = selected direction blocked
        hex0    : out seg_t;
        hex1    : out seg_t;
        hex2    : out seg_t;
        hex3    : out seg_t;
        hex4    : out seg_t;
        hex5    : out seg_t
    );
end entity seg7_driver;

architecture rtl of seg7_driver is
    signal tick      : std_logic;
    signal clr       : std_logic;
    signal blink_off : std_logic := '0';   -- '1' = letter hidden in this blink phase
    signal h0, h1, h2, h3, h4, h5 : seg_t := SEG_BLANK;
begin

    clr <= not blocked;   -- blink timer runs only while blocked

    u_tick : entity work.tick_gen
        generic map (PERIOD_TICKS => BLINK_TICKS)
        port map (clk => clk, rst_n => rst_n, clr => clr, tick => tick);

    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                blink_off <= '0';
                h0 <= SEG_BLANK; h1 <= SEG_BLANK; h2 <= SEG_BLANK;
                h3 <= SEG_BLANK; h4 <= SEG_BLANK; h5 <= SEG_BLANK;
            else
                -- blink phase: starts "visible" every time a block begins
                if blocked = '0' then
                    blink_off <= '0';
                elsif tick = '1' then
                    blink_off <= not blink_off;
                end if;

                h2 <= SEG_BLANK;
                h1 <= SEG_BLANK;

                if power = '0' then
                    -- "OFF" on the left, everything else blank
                    h5 <= SEG_O; h4 <= SEG_F; h3 <= SEG_F;
                    h0 <= SEG_BLANK;
                else
                    -- status on the left
                    if police = '1' then
                        h5 <= SEG_P; h4 <= SEG_O; h3 <= SEG_L;
                    else
                        h5 <= SEG_BLANK; h4 <= SEG_BLANK; h3 <= SEG_BLANK;
                    end if;
                    -- command letter on the right (blinking when blocked)
                    if blocked = '1' and blink_off = '1' then
                        h0 <= SEG_BLANK;
                    else
                        h0 <= cmd_to_seg(cmd);
                    end if;
                end if;
            end if;
        end if;
    end process;

    hex0 <= h0; hex1 <= h1; hex2 <= h2;
    hex3 <= h3; hex4 <= h4; hex5 <= h5;

end architecture rtl;
