-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : motor_map.vhd   (v7: with speed control / PWM)
--
--  PURPOSE
--  -------
--  Converts the allowed movement into the 4 control pins of the L298N.
--     IN1 IN2 : left motor      IN1 = forward, IN2 = backward
--     IN3 IN4 : right motor     IN3 = forward, IN4 = backward
--  (as wired on our car, with IN1<->IN3 and IN2<->IN4 swapped at the L298N)
--
--  SPEED (PWM): the active pin is not held at '1' all the time. It is
--  switched on for DUTY% of every PWM period (250 Hz) and off for the rest.
--  The motor only "sees" the average, so it turns slower. ENA/ENB jumpers
--  stay ON - no hardware change is needed.
--
--     move    left wheel                  right wheel
--     FWD     forward, LEFT duty          forward, RIGHT duty
--     BWD     backward, LEFT duty         backward, RIGHT duty
--     LEFT    forward, INNER (very slow)  forward, RIGHT duty   (turn left)
--     RIGHT   forward, LEFT duty          forward, INNER (very slow)  (turn right)
--     STOP    off                         off
--
--     LEFT duty  = BASE_PCT * LEFT_TRIM  / 100
--     RIGHT duty = BASE_PCT * RIGHT_TRIM / 100
--     INNER duty = TURN_PCT * that wheel's TRIM / 100
--
--  With BASE/TRIM = 100 and TURN = 0 the pins are exactly the old table
--  (F = 1010, B = 0101, L = 0010 pivot, R = 1000 pivot) -> old testbenches.
--  Never 1-1 on one motor: forward and backward pins are never on together.
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity motor_map is
    generic (
        BASE_PCT   : natural  := 100;   -- overall speed
        LEFT_TRIM  : natural  := 100;   -- left wheel correction (forward, L, R)
        LEFT_TRIM_BWD : natural := 100; -- left wheel correction when going backward (v9)
        RIGHT_TRIM : natural  := 100;   -- right wheel correction
        TURN_PCT   : natural  := 0;     -- inner wheel during L / R (0 = pivot)
        STEP_TICKS : positive := 1      -- clocks per PWM step (100 steps per period)
    );
    port (
        clk   : in  std_logic;
        rst_n : in  std_logic;
        move  : in  cmd_t;       -- allowed movement from safety_ctrl
        in1   : out std_logic;   -- L298N IN1  (left forward)
        in2   : out std_logic;   -- L298N IN2  (left backward)
        in3   : out std_logic;   -- L298N IN3  (right forward)
        in4   : out std_logic    -- L298N IN4  (right backward)
    );
end entity motor_map;

architecture rtl of motor_map is
    constant DUTY_L     : natural := (BASE_PCT * LEFT_TRIM)  / 100;
    constant DUTY_R     : natural := (BASE_PCT * RIGHT_TRIM) / 100;
    constant DUTY_L_B   : natural := (BASE_PCT * LEFT_TRIM_BWD) / 100;   -- left wheel, backward
    constant DUTY_L_IN  : natural := (TURN_PCT * LEFT_TRIM)  / 100;
    constant DUTY_R_IN  : natural := (TURN_PCT * RIGHT_TRIM) / 100;

    signal step_cnt : natural range 0 to STEP_TICKS - 1 := 0;
    signal pwm_cnt  : natural range 0 to 99 := 0;        -- position inside the period
    signal pins     : std_logic_vector(3 downto 0) := "0000";   -- IN1 IN2 IN3 IN4

    -- '1' while the PWM counter is below the duty value
    function on_for (duty : natural; cnt : natural) return std_logic is
    begin
        if cnt < duty then return '1'; else return '0'; end if;
    end function;
begin

    -- PWM counter: 0..99, one step every STEP_TICKS clocks
    process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                step_cnt <= 0;
                pwm_cnt  <= 0;
            elsif step_cnt = STEP_TICKS - 1 then
                step_cnt <= 0;
                if pwm_cnt = 99 then pwm_cnt <= 0; else pwm_cnt <= pwm_cnt + 1; end if;
            else
                step_cnt <= step_cnt + 1;
            end if;
        end if;
    end process;

    -- registered outputs (no glitches on the pins)
    process (clk)
        variable l, r : std_logic;
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                pins <= "0000";
            else
                case move is
                    when CMD_FWD =>
                        pins <= on_for(DUTY_L, pwm_cnt) & '0' & on_for(DUTY_R, pwm_cnt) & '0';
                    when CMD_BWD =>
                        pins <= '0' & on_for(DUTY_L_B, pwm_cnt) & '0' & on_for(DUTY_R, pwm_cnt);
                    when CMD_LEFT =>   -- left wheel slow, right wheel normal
                        pins <= on_for(DUTY_L_IN, pwm_cnt) & '0' & on_for(DUTY_R, pwm_cnt) & '0';
                    when CMD_RIGHT =>  -- left wheel normal, right wheel slow
                        pins <= on_for(DUTY_L, pwm_cnt) & '0' & on_for(DUTY_R_IN, pwm_cnt) & '0';
                    when CMD_STOP =>
                        pins <= "0000";
                end case;
            end if;
        end if;
    end process;

    in1 <= pins(3);
    in2 <= pins(2);
    in3 <= pins(1);
    in4 <= pins(0);

end architecture rtl;
