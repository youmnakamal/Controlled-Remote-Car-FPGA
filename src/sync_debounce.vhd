-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : sync_debounce.vhd
--
--  PURPOSE
--  -------
--  Cleans ONE outside signal (a board switch, an IR sensor, the Arduino
--  "dark" line) before the rest of the design uses it. Two jobs:
--
--  1) SYNCHRONISE. An outside signal can change at any moment, also exactly
--     at a clock edge. A flip-flop that samples a changing input can become
--     "metastable" (neither 0 nor 1 for a short time). Passing the signal
--     through TWO flip-flops in a row gives the first one a full clock
--     period to settle, so the second one always holds a clean 0 or 1.
--
--  2) FILTER (debounce). Mechanical switches bounce 0-1-0-1 for a few
--     milliseconds; IR sensors flicker near their trigger distance. The
--     output only changes after the synchronised input has been DIFFERENT
--     from the output for STABLE_TICKS clock cycles in a row. Any shorter
--     pulse is ignored.
--
--          din   : __|-|_|--|_|---------------------
--          dout  : ______________________|---------   (changes once)
--                                <-- STABLE_TICKS -->
--
--  GENERICS
--    STABLE_TICKS : how many clock cycles the new value must last.
--                   Board: 500,000 (10 ms). Testbench: e.g. 4.
--    INIT_VALUE   : value of the output after reset (e.g. '1' for an IR
--                   sensor, whose "no obstacle" level is '1').
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity sync_debounce is
    generic (
        STABLE_TICKS : positive  := 500_000;
        INIT_VALUE   : std_logic := '0'
    );
    port (
        clk   : in  std_logic;   -- 50 MHz system clock
        rst_n : in  std_logic;   -- synchronous reset, active low
        din   : in  std_logic;   -- raw outside signal
        dout  : out std_logic    -- clean, synchronised, filtered signal
    );
end entity sync_debounce;

architecture rtl of sync_debounce is

    -- The two synchroniser flip-flops
    signal sync1, sync2 : std_logic := INIT_VALUE;
    -- The filtered output (registered)
    signal clean        : std_logic := INIT_VALUE;
    -- Counts how long sync2 has been different from "clean"
    signal cnt          : natural range 0 to STABLE_TICKS - 1 := 0;

begin

    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                sync1 <= INIT_VALUE;
                sync2 <= INIT_VALUE;
                clean <= INIT_VALUE;
                cnt   <= 0;
            else
                -- 1) two-flip-flop synchroniser
                sync1 <= din;
                sync2 <= sync1;

                -- 2) stability filter
                if sync2 = clean then
                    -- input agrees with output: nothing to do, restart count
                    cnt <= 0;
                elsif cnt = STABLE_TICKS - 1 then
                    -- input has been different long enough: accept it
                    clean <= sync2;
                    cnt   <= 0;
                else
                    -- input is different, but not for long enough yet
                    cnt <= cnt + 1;
                end if;
            end if;
        end if;
    end process;

    dout <= clean;

end architecture rtl;
