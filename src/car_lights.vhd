-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : car_lights.vhd   (EXTRA - makes the model realistic)
--
--  PURPOSE
--  -------
--  Normal car lights, all controlled by the FPGA:
--    headlight : ON when the system is ON and it is dark (LDR via Arduino,
--                the bonus analog sensor) or when SW3 forces them on.
--    brake     : ON when the system is ON and the car is not moving
--                (STOP, blocked or direction-change pause).
--    blink_l   : flashes while turning LEFT.
--    blink_r   : flashes while turning RIGHT.
--    hazard    : BOTH blinkers flash while the car is blocked by an obstacle.
--  When the system is OFF, every light is off.
--
--  GENERIC
--    BLINKER_TICKS : blinker half-period. Board 15,000,000 (0.3 s).
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity car_lights is
    generic (
        BLINKER_TICKS : positive := 15_000_000
    );
    port (
        clk       : in  std_logic;
        rst_n     : in  std_logic;
        power     : in  std_logic;   -- '1' = system ON
        move      : in  cmd_t;       -- movement actually performed
        blocked   : in  std_logic;   -- '1' = blocked by an obstacle
        dark      : in  std_logic;   -- '1' = it is dark (from the Arduino + LDR)
        head_on   : in  std_logic;   -- '1' = headlights forced on (SW3)
        headlight : out std_logic;
        brake     : out std_logic;
        blink_l   : out std_logic;
        blink_r   : out std_logic
    );
end entity car_lights;

architecture rtl of car_lights is
    signal tick     : std_logic;
    signal clr      : std_logic;
    signal want_l   : std_logic;      -- left blinker requested
    signal want_r   : std_logic;      -- right blinker requested
    signal phase    : std_logic := '0';
    signal head_r, brake_r, bl_r, br_r : std_logic := '0';
begin

    want_l <= '1' when power = '1' and (move = CMD_LEFT  or blocked = '1') else '0';
    want_r <= '1' when power = '1' and (move = CMD_RIGHT or blocked = '1') else '0';
    clr    <= not (want_l or want_r);        -- blinker timer only runs when needed

    u_tick : entity work.tick_gen
        generic map (PERIOD_TICKS => BLINKER_TICKS)
        port map (clk => clk, rst_n => rst_n, clr => clr, tick => tick);

    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                phase  <= '0';
                head_r <= '0'; brake_r <= '0'; bl_r <= '0'; br_r <= '0';
            else
                -- blink phase: starts ON as soon as a blinker is needed
                if clr = '1' then
                    phase <= '0';
                elsif tick = '1' then
                    phase <= not phase;
                end if;

                head_r  <= power and (dark or head_on);
                if power = '1' and move = CMD_STOP then
                    brake_r <= '1';
                else
                    brake_r <= '0';
                end if;
                bl_r <= want_l and not phase;
                br_r <= want_r and not phase;
            end if;
        end if;
    end process;

    headlight <= head_r;
    brake     <= brake_r;
    blink_l   <= bl_r;
    blink_r   <= br_r;

end architecture rtl;
