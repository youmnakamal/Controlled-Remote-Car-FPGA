-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tick_gen.vhd
--
--  PURPOSE
--  -------
--  Makes slow events out of the fast 50 MHz clock. It counts clock cycles
--  and outputs a ONE-CLOCK-WIDE pulse ("tick") every PERIOD_TICKS cycles.
--
--      clk  : |_|-|_|-|_|-|_|-|_|-|_|-|_|-|_|-|_|-|_|-|_|-|_|-|
--      tick : ____________________|---|___________________|---|__
--                     <---- PERIOD_TICKS cycles ---->
--
--  Other modules use "tick" as a clock ENABLE ("if tick = '1' then
--  toggle"). We never use it as a clock: the whole design keeps one single
--  clock, which is the safe way to design for FPGAs.
--
--  The "clr" input restarts the count from zero. Patterns (beep, siren,
--  lights, blinking) use it so they always start at the beginning of a
--  phase the instant they are switched on.
--
--  Example: PERIOD_TICKS = 12,500,000  ->  one tick every 0.25 s.
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity tick_gen is
    generic (
        PERIOD_TICKS : positive := 12_500_000
    );
    port (
        clk   : in  std_logic;   -- 50 MHz system clock
        rst_n : in  std_logic;   -- synchronous reset, active low
        clr   : in  std_logic;   -- '1' = hold the counter at zero
        tick  : out std_logic    -- one-clock pulse every PERIOD_TICKS
    );
end entity tick_gen;

architecture rtl of tick_gen is
    signal cnt    : natural range 0 to PERIOD_TICKS - 1 := 0;
    signal tick_r : std_logic := '0';
begin

    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' or clr = '1' then
                cnt    <= 0;
                tick_r <= '0';
            elsif cnt = PERIOD_TICKS - 1 then
                cnt    <= 0;        -- start the next period
                tick_r <= '1';      -- and give one pulse
            else
                cnt    <= cnt + 1;
                tick_r <= '0';
            end if;
        end if;
    end process;

    tick <= tick_r;

end architecture rtl;
