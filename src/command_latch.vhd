-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : command_latch.vhd
--
--  PURPOSE
--  -------
--  Remembers the command the user selected ("latching"): pressing F once
--  keeps the car going forward until another command arrives. This is why
--  the S command matters.
--
--  RULES (in this order)
--   1) enable = '0' (system OFF): the stored command is forced to STOP, and
--      events are ignored. When the system is switched on again, the car
--      therefore waits for a new command instead of driving off.   (task 1)
--   2) stop_evt: store STOP.                                        (task 2e)
--   3) dir_evt : if a DIFFERENT direction was received less than
--      CONFLICT_TICKS ago, this is a conflict -> store STOP.        (task 4)
--      Otherwise store the new direction.                           (task 8)
--
--  Note: the command stored here is only what the user WANTS. Whether the
--  car is ALLOWED to move is decided afterwards by safety_ctrl.
--
--  GENERIC
--    CONFLICT_TICKS : conflict window. Board 5,000,000 (100 ms).
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity command_latch is
    generic (
        CONFLICT_TICKS : positive := 5_000_000
    );
    port (
        clk      : in  std_logic;
        rst_n    : in  std_logic;
        enable   : in  std_logic;   -- system power ('0' = OFF)
        dir_evt  : in  std_logic;   -- 1-clock pulse: direction pressed
        dir_cmd  : in  cmd_t;       -- which direction
        stop_evt : in  std_logic;   -- 1-clock pulse: stop
        cmd      : out cmd_t        -- the stored (selected) command
    );
end entity command_latch;

architecture rtl of command_latch is
    signal cmd_r      : cmd_t := CMD_STOP;
    signal last_dir   : cmd_t := CMD_STOP;   -- last direction received
    signal win_active : std_logic := '0';    -- '1' while inside the conflict window
    signal win_cnt    : natural range 0 to CONFLICT_TICKS - 1 := 0;
begin

    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' or enable = '0' then
                -- Rule 1: reset or system OFF
                cmd_r      <= CMD_STOP;
                last_dir   <= CMD_STOP;
                win_active <= '0';
                win_cnt    <= 0;
            else
                -- run the conflict-window timer
                if win_active = '1' then
                    if win_cnt = CONFLICT_TICKS - 1 then
                        win_active <= '0';      -- window over
                        win_cnt    <= 0;
                    else
                        win_cnt <= win_cnt + 1;
                    end if;
                end if;

                if stop_evt = '1' then
                    -- Rule 2
                    cmd_r <= CMD_STOP;
                elsif dir_evt = '1' then
                    -- Rule 3
                    if win_active = '1' and dir_cmd /= last_dir then
                        cmd_r <= CMD_STOP;      -- two different directions too close: conflict
                    else
                        cmd_r <= dir_cmd;       -- accept the new direction
                    end if;
                    last_dir   <= dir_cmd;
                    win_active <= '1';          -- (re)start the window
                    win_cnt    <= 0;
                end if;
            end if;
        end if;
    end process;

    cmd <= cmd_r;

end architecture rtl;
