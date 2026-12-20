-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : police_lights.vhd
--
--  PURPOSE
--  -------
--  Police light bar (task 9a): while "enable" is '1', the red and blue
--  lights alternate, each staying on for SWAP_TICKS (0.25 s):
--
--     enable : __|------------------------------------------|____
--     red    : __|--------|________|--------|________|-----|____
--     blue   : ___________|--------|________|--------|__________
--                 0.25 s    0.25 s
--
--  The pattern always starts with RED the moment it is enabled (the tick
--  generator is cleared while disabled). When disabled, both are off.
--  "enable" = system power AND police request, so OFF also kills the lights.
--
--  GENERIC
--    SWAP_TICKS : board 12,500,000 (0.25 s).
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity police_lights is
    generic (
        SWAP_TICKS : positive := 12_500_000
    );
    port (
        clk    : in  std_logic;
        rst_n  : in  std_logic;
        enable : in  std_logic;   -- '1' = police mode active (and system ON)
        red    : out std_logic;   -- red light bar
        blue   : out std_logic    -- blue light bar
    );
end entity police_lights;

architecture rtl of police_lights is
    signal tick    : std_logic;
    signal clr     : std_logic;
    signal phase   : std_logic := '0';   -- '0' = red turn, '1' = blue turn
    signal red_r   : std_logic := '0';
    signal blue_r  : std_logic := '0';
begin

    clr <= not enable;   -- hold the timer at zero while disabled

    -- one tick every SWAP_TICKS
    u_tick : entity work.tick_gen
        generic map (PERIOD_TICKS => SWAP_TICKS)
        port map (clk => clk, rst_n => rst_n, clr => clr, tick => tick);

    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' or enable = '0' then
                phase  <= '0';
                red_r  <= '0';
                blue_r <= '0';
            else
                if tick = '1' then
                    phase <= not phase;        -- swap colours
                end if;
                red_r  <= not phase;
                blue_r <= phase;
            end if;
        end if;
    end process;

    red  <= red_r;
    blue <= blue_r;

end architecture rtl;
