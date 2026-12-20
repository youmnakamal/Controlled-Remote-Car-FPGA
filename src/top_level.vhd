-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : top_level.vhd   (TOP-LEVEL ENTITY in Quartus)
--
--  PURPOSE
--  -------
--  Connects every module to each other and to the pins of the DE10-Lite.
--  It contains no "decisions" of its own, only wiring plus a few lines of
--  glue logic (reset, sensor polarity, the power AND).
--
--  SIGNAL FLOW
--    HT12D D0-D3, VT ->  rf_decoder  -> events -> command_latch -> cmd -+
--    4 IR sensors    ->  sync_debounce x4 -> obstacles ----------------- +-> safety_ctrl
--    SW0 + ON/OFF button  -> power --------------------------------------+     | move, blocked
--                                                                              v
--               motor_map (L298N) , sound_gen (buzzer) , police_lights (bar)
--               seg7_driver (HEX0-5) , car_lights , warning LED , board LEDs
--
--  BOARD CONTROLS
--    KEY0 : reset (press = everything back to the safe OFF state)
--    SW0  : master enable / hardware kill switch (must be 1 for the car to run)
--    SW1  : 1 = power no longer needs the remote's ON button (testing, or a
--           ready-made remote without ON/OFF buttons)
--    SW2  : 1 = police mode from the board (backup for the remote buttons)
--    SW3  : 1 = headlights forced on
--
--  BOARD LEDS
--    LEDR0..3 obstacle front / back / left / right   LEDR4 remote button held (VT)
--    LEDR5    system power ON                        LEDR6 police mode active
--    LEDR7    direction-change pause                 LEDR8 remote ON request stored
--    LEDR9    movement blocked (same as warning LED)
--
--  GENERICS: every timing value, with the real board values from car_pkg
--  as defaults. Quartus uses the defaults; tb_top_level passes small ones.
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity top_level is
    generic (
        G_SW_DEBOUNCE   : positive := SW_DEBOUNCE_TICKS;
        G_IR_FILTER     : positive := IR_FILTER_TICKS;
        G_RF_STABLE     : positive := RF_STABLE_TICKS;
        G_RF_ACTIVE_LOW : boolean  := true;
        G_CONFLICT      : positive := CONFLICT_TICKS;
        G_PAUSE         : positive := REVERSE_PAUSE_TICKS;
        G_BEEP_PHASE    : positive := BEEP_PHASE_TICKS;
        G_SIREN_PHASE   : positive := SIREN_PHASE_TICKS;
        G_BEEP_HALF     : positive := TONE_BEEP_HALF;
        G_LOW_HALF      : positive := TONE_LOW_HALF;
        G_HIGH_HALF     : positive := TONE_HIGH_HALF;
        G_LIGHT_SWAP    : positive := LIGHT_SWAP_TICKS;
        G_DISP_BLINK    : positive := DISP_BLINK_TICKS;
        G_BLINKER       : positive := BLINKER_TICKS;
        -- motor speed (PWM), real values from car_pkg; testbench uses 100
        G_SPEED_BASE    : natural  := SPEED_BASE_PCT;
        G_SPEED_LEFT    : natural  := SPEED_LEFT_TRIM;
        G_SPEED_LEFT_B  : natural  := SPEED_LEFT_TRIM_BWD;
        G_SPEED_RIGHT   : natural  := SPEED_RIGHT_TRIM;
        G_TURN_INNER    : natural  := TURN_INNER_PCT;
        G_PWM_STEP      : positive := PWM_STEP_TICKS
    );
    port (
        MAX10_CLK1_50 : in    std_logic;                      -- 50 MHz clock
        KEY           : in    std_logic_vector(1 downto 0);   -- push buttons (0 = pressed)
        SW            : in    std_logic_vector(9 downto 0);   -- slide switches
        LEDR          : out   std_logic_vector(9 downto 0);   -- red LEDs
        HEX0, HEX1, HEX2, HEX3, HEX4, HEX5 : out std_logic_vector(7 downto 0);
        GPIO          : inout std_logic_vector(35 downto 0)   -- 2x20 header
    );
end entity top_level;

architecture structural of top_level is

    signal clk         : std_logic;

    -- reset: synchronised KEY0 + automatic reset right after power-up
    signal rst_pipe    : std_logic_vector(3 downto 0) := (others => '0');
    signal rst_n       : std_logic;

    -- clean board switches
    signal sw0_c, sw1_c, sw2_c, sw3_c : std_logic;

    -- clean sensors (raw level: '0' = obstacle) and obstacle flags ('1' = obstacle)
    signal irf_c, irb_c, irl_c, irr_c : std_logic;
    signal obs_f, obs_b, obs_l, obs_r : std_logic;
    signal dark_c      : std_logic;

    -- remote
    signal dir_evt, stop_evt   : std_logic;
    signal dir_cmd             : cmd_t;
    signal power_req, police_req, vt_c : std_logic;
    signal rf_code             : rf_code_t;

    -- system
    signal power       : std_logic;   -- system ON
    signal police_on   : std_logic;   -- police requested (remote or SW2)
    signal police_act  : std_logic;   -- police active = police_on AND power
    signal cmd         : cmd_t;       -- selected command
    signal move        : cmd_t;       -- allowed movement
    signal blocked     : std_logic;
    signal pausing     : std_logic;

    -- outputs
    signal in1, in2, in3, in4 : std_logic;
    signal red, blue, buzz    : std_logic;
    signal head, brake, bl_l, bl_r : std_logic;
    signal gpio_out    : std_logic_vector(35 downto 0);

begin

    clk <= MAX10_CLK1_50;

    -- =========================================================================
    -- RESET: KEY0 is already debounced on the board; we synchronise it.
    -- rst_pipe starts at "0000" after configuration, so the design is held
    -- in reset for the first 4 clocks even if nobody presses KEY0.
    -- =========================================================================
    process (clk)
    begin
        if rising_edge(clk) then
            rst_pipe <= rst_pipe(2 downto 0) & KEY(0);
        end if;
    end process;
    rst_n <= '1' when rst_pipe = "1111" else '0';

    -- =========================================================================
    -- INPUT CLEANING
    -- =========================================================================
    u_sw0 : entity work.sync_debounce generic map (G_SW_DEBOUNCE, '0')
        port map (clk, rst_n, SW(0), sw0_c);
    u_sw1 : entity work.sync_debounce generic map (G_SW_DEBOUNCE, '0')
        port map (clk, rst_n, SW(1), sw1_c);
    u_sw2 : entity work.sync_debounce generic map (G_SW_DEBOUNCE, '0')
        port map (clk, rst_n, SW(2), sw2_c);
    u_sw3 : entity work.sync_debounce generic map (G_SW_DEBOUNCE, '0')
        port map (clk, rst_n, SW(3), sw3_c);

    -- IR sensors: idle level is '1' (no obstacle), so INIT_VALUE = '1'
    u_irf : entity work.sync_debounce generic map (G_IR_FILTER, '1')
        port map (clk, rst_n, GPIO(GP_IR_FRONT), irf_c);
    u_irb : entity work.sync_debounce generic map (G_IR_FILTER, '1')
        port map (clk, rst_n, GPIO(GP_IR_BACK), irb_c);
    u_irl : entity work.sync_debounce generic map (G_IR_FILTER, '1')
        port map (clk, rst_n, GPIO(GP_IR_LEFT), irl_c);
    u_irr : entity work.sync_debounce generic map (G_IR_FILTER, '1')
        port map (clk, rst_n, GPIO(GP_IR_RIGHT), irr_c);

    -- KY-032 output is '0' when it sees an obstacle -> invert
    obs_f <= not irf_c;
    obs_b <= not irb_c;
    obs_l <= not irl_c;
    obs_r <= not irr_c;

    -- Arduino "dark" signal (bonus analog sensor). An unconnected input
    -- pin floats and reads random values, so when no Arduino is used,
    -- connect header pin 24 to GND (headlights then follow SW3 only).
    u_dark : entity work.sync_debounce generic map (G_SW_DEBOUNCE, '0')
        port map (clk, rst_n, GPIO(GP_LDR_DARK), dark_c);

    -- =========================================================================
    -- WIRELESS REMOTE -> COMMAND
    -- =========================================================================
    u_rf : entity work.rf_decoder
        generic map (STABLE_TICKS => G_RF_STABLE, ACTIVE_LOW => G_RF_ACTIVE_LOW)
        port map (
            clk        => clk,
            rst_n      => rst_n,
            rf_d(0)    => GPIO(GP_RF_D0),
            rf_d(1)    => GPIO(GP_RF_D1),
            rf_d(2)    => GPIO(GP_RF_D2),
            rf_d(3)    => GPIO(GP_RF_D3),
            rf_vt      => GPIO(GP_RF_VT),
            dir_evt    => dir_evt,
            dir_cmd    => dir_cmd,
            stop_evt   => stop_evt,
            power_req  => power_req,
            police_req => police_req,
            vt_clean   => vt_c,
            code_clean => rf_code
        );

    -- System power (task 1): kill switch SW0 AND (remote ON, or SW1 bypass)
    power <= sw0_c and (power_req or sw1_c);

    -- Police: from the remote or from SW2; only active while the system is ON
    police_on  <= police_req or sw2_c;
    police_act <= police_on and power;

    u_latch : entity work.command_latch
        generic map (CONFLICT_TICKS => G_CONFLICT)
        port map (
            clk      => clk,
            rst_n    => rst_n,
            enable   => power,
            dir_evt  => dir_evt,
            dir_cmd  => dir_cmd,
            stop_evt => stop_evt,
            cmd      => cmd
        );

    -- =========================================================================
    -- SAFETY STATE MACHINE
    -- =========================================================================
    u_safety : entity work.safety_ctrl
        generic map (PAUSE_TICKS => G_PAUSE)
        port map (
            clk       => clk,
            rst_n     => rst_n,
            power     => power,
            cmd       => cmd,
            obs_front => obs_f,
            obs_back  => obs_b,
            obs_left  => obs_l,
            obs_right => obs_r,
            move      => move,
            blocked   => blocked,
            pausing   => pausing
        );

    -- =========================================================================
    -- OUTPUTS
    -- =========================================================================
    u_motor : entity work.motor_map
        generic map (BASE_PCT => G_SPEED_BASE, LEFT_TRIM => G_SPEED_LEFT, LEFT_TRIM_BWD => G_SPEED_LEFT_B,
                     RIGHT_TRIM => G_SPEED_RIGHT, TURN_PCT => G_TURN_INNER,
                     STEP_TICKS => G_PWM_STEP)
        port map (clk => clk, rst_n => rst_n, move => move,
                  in1 => in1, in2 => in2, in3 => in3, in4 => in4);

    u_police : entity work.police_lights
        generic map (SWAP_TICKS => G_LIGHT_SWAP)
        port map (clk => clk, rst_n => rst_n, enable => police_act,
                  red => red, blue => blue);

    u_sound : entity work.sound_gen
        generic map (BEEP_PHASE => G_BEEP_PHASE, SIREN_PHASE => G_SIREN_PHASE,
                     BEEP_HALF => G_BEEP_HALF, LOW_HALF => G_LOW_HALF,
                     HIGH_HALF => G_HIGH_HALF)
        port map (clk => clk, rst_n => rst_n, power => power,
                  blocked => blocked, police => police_on, buzzer => buzz);

    u_seg : entity work.seg7_driver
        generic map (BLINK_TICKS => G_DISP_BLINK)
        port map (clk => clk, rst_n => rst_n, power => power,
                  police => police_act, cmd => cmd, blocked => blocked,
                  hex0 => HEX0, hex1 => HEX1, hex2 => HEX2,
                  hex3 => HEX3, hex4 => HEX4, hex5 => HEX5);

    u_lights : entity work.car_lights
        generic map (BLINKER_TICKS => G_BLINKER)
        port map (clk => clk, rst_n => rst_n, power => power, move => move,
                  blocked => blocked, dark => dark_c, head_on => sw3_c,
                  headlight => head, brake => brake,
                  blink_l => bl_l, blink_r => bl_r);

    -- =========================================================================
    -- GPIO HEADER: drive the output pins, leave every other pin as input ('Z')
    -- =========================================================================
    process (in1, in2, in3, in4, red, blue, buzz, blocked, head, brake, bl_l, bl_r)
    begin
        gpio_out <= (others => 'Z');           -- inputs and unused pins
        gpio_out(GP_IN1)        <= in1;
        gpio_out(GP_IN2)        <= in2;
        gpio_out(GP_IN3)        <= in3;
        gpio_out(GP_IN4)        <= in4;
        gpio_out(GP_LIGHT_RED)  <= red;
        gpio_out(GP_LIGHT_BLUE) <= blue;
        gpio_out(GP_BUZZER)     <= buzz;
        gpio_out(GP_LED_WARN)   <= blocked;    -- warning LED (task 6b)
        gpio_out(GP_HEADLIGHT)  <= head;
        gpio_out(GP_BRAKE)      <= brake;
        gpio_out(GP_BLINK_L)    <= bl_l;
        gpio_out(GP_BLINK_R)    <= bl_r;
    end process;
    GPIO <= gpio_out;

    -- =========================================================================
    -- BOARD LEDS (debug view)
    -- =========================================================================
    LEDR(0) <= obs_f;
    LEDR(1) <= obs_b;
    LEDR(2) <= obs_l;
    LEDR(3) <= obs_r;
    LEDR(4) <= vt_c;
    LEDR(5) <= power;
    LEDR(6) <= police_act;
    LEDR(7) <= pausing;
    LEDR(8) <= power_req;
    LEDR(9) <= blocked;

end architecture structural;
