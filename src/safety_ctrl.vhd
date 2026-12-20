-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : safety_ctrl.vhd
--
--  PURPOSE
--  -------
--  The "brain": a finite state machine (FSM) that decides what the motors
--  are ALLOWED to do. Inputs: system power, the command the user selected
--  and the 4 obstacle sensors. Outputs: the allowed movement, a "blocked"
--  flag (drives the warning LED and the warning beep) and a "pausing" flag.
--
--  PRIORITY RULE (task 11), checked again EVERY clock cycle (20 ns):
--    1. power = '0'                               -> ST_OFF      (stop)
--    2. selected direction has an obstacle        -> ST_BLOCKED  (stop + warn)
--    3. selected command is S                     -> ST_STOP     (stop)
--    4. direction safe but the motors were turning
--       another way less than PAUSE_TICKS ago     -> ST_PAUSE    (stop briefly)
--    5. otherwise                                 -> ST_FWD / ST_BWD /
--                                                    ST_LEFT / ST_RIGHT
--  Police Mode is NOT an input of this module at all, so it can never
--  override obstacle protection (task 10).
--
--  Only the sensor of the SELECTED direction is checked (task 7): an
--  obstacle in front blocks F, but B, L and R still work if they are clear.
--  Because the check runs every cycle, a new command is always checked
--  against the sensors before the motors receive it (task 8), and the car
--  stops the moment an obstacle appears (task 6a, 6d). When the obstacle is
--  removed, the car continues with the selected command by itself.
--
--  DIRECTION-CHANGE PAUSE
--  Changing straight from one moving direction to another (e.g. F -> B)
--  first stops the motors for PAUSE_TICKS (100 ms), which protects the
--  gears and the L298N from a sudden reversal. Re-selecting the same
--  direction, or starting after the car has already been stopped long
--  enough, never pauses.
--
--  GENERIC
--    PAUSE_TICKS : board 5,000,000 (100 ms).
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity safety_ctrl is
    generic (
        PAUSE_TICKS : positive := 5_000_000
    );
    port (
        clk       : in  std_logic;
        rst_n     : in  std_logic;
        power     : in  std_logic;   -- '1' = system ON
        cmd       : in  cmd_t;       -- command selected by the user
        obs_front : in  std_logic;   -- '1' = obstacle in front
        obs_back  : in  std_logic;   -- '1' = obstacle behind
        obs_left  : in  std_logic;   -- '1' = obstacle on the left
        obs_right : in  std_logic;   -- '1' = obstacle on the right
        move      : out cmd_t;       -- movement the motors may perform
        blocked   : out std_logic;   -- '1' = selected direction blocked
        pausing   : out std_logic    -- '1' = direction-change pause
    );
end entity safety_ctrl;

architecture rtl of safety_ctrl is

    -- The 8 states of the machine
    type state_t is (ST_OFF, ST_STOP, ST_FWD, ST_BWD, ST_LEFT, ST_RIGHT,
                     ST_PAUSE, ST_BLOCKED);
    signal state    : state_t := ST_OFF;

    -- Direction the motors were turning the last time they turned
    signal last_dir : cmd_t := CMD_STOP;
    -- How long the motors have been standing still (saturates at PAUSE_TICKS)
    signal still_cnt : natural range 0 to PAUSE_TICKS := PAUSE_TICKS;

    -- ---------------------------------------------------------------------
    -- Helper functions (pure combinational logic)
    -- ---------------------------------------------------------------------
    -- Is the given direction blocked by its own sensor?
    function dir_is_blocked (c : cmd_t; f, b, l, r : std_logic) return boolean is
    begin
        case c is
            when CMD_FWD   => return f = '1';   -- front sensor blocks F
            when CMD_BWD   => return b = '1';   -- back  sensor blocks B
            when CMD_LEFT  => return l = '1';   -- left  sensor blocks L
            when CMD_RIGHT => return r = '1';   -- right sensor blocks R
            when CMD_STOP  => return false;     -- stopping is always allowed
        end case;
    end function;

    -- The moving state that belongs to a direction
    function state_of (c : cmd_t) return state_t is
    begin
        case c is
            when CMD_FWD   => return ST_FWD;
            when CMD_BWD   => return ST_BWD;
            when CMD_LEFT  => return ST_LEFT;
            when CMD_RIGHT => return ST_RIGHT;
            when CMD_STOP  => return ST_STOP;
        end case;
    end function;

    -- The direction the motors turn in a given state (STOP if none)
    function dir_of (s : state_t) return cmd_t is
    begin
        case s is
            when ST_FWD   => return CMD_FWD;
            when ST_BWD   => return CMD_BWD;
            when ST_LEFT  => return CMD_LEFT;
            when ST_RIGHT => return CMD_RIGHT;
            when others   => return CMD_STOP;
        end case;
    end function;

begin

    fsm_proc : process (clk)
        variable cur_dir : cmd_t;   -- direction of the CURRENT state
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                state     <= ST_OFF;
                last_dir  <= CMD_STOP;
                still_cnt <= PAUSE_TICKS;      -- "stopped long enough"
            else
                cur_dir := dir_of(state);

                -- -------- bookkeeping for the pause rule --------
                if cur_dir /= CMD_STOP then
                    last_dir  <= cur_dir;      -- motors are turning this way
                    still_cnt <= 0;
                elsif still_cnt < PAUSE_TICKS then
                    still_cnt <= still_cnt + 1;
                end if;

                -- -------- next state, in priority order --------
                if power = '0' then
                    state <= ST_OFF;                                      -- 1
                elsif dir_is_blocked(cmd, obs_front, obs_back, obs_left, obs_right) then
                    state <= ST_BLOCKED;                                  -- 2
                elsif cmd = CMD_STOP then
                    state <= ST_STOP;                                     -- 3
                elsif cur_dir /= CMD_STOP then
                    -- motors are turning right now
                    if cur_dir = cmd then
                        state <= state;                                   -- 5 (keep going)
                    else
                        state <= ST_PAUSE;                                -- 4 (stop first)
                    end if;
                else
                    -- motors are standing still right now
                    if last_dir = cmd or last_dir = CMD_STOP or still_cnt >= PAUSE_TICKS then
                        state <= state_of(cmd);                           -- 5 (go)
                    else
                        state <= ST_PAUSE;                                -- 4 (wait)
                    end if;
                end if;
            end if;
        end if;
    end process fsm_proc;

    -- Outputs depend only on the state register (Moore machine: no glitches)
    move    <= dir_of(state);
    blocked <= '1' when state = ST_BLOCKED else '0';
    pausing <= '1' when state = ST_PAUSE   else '0';

end architecture rtl;
