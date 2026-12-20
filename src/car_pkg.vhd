-- =============================================================================
--  CSEN 605 - Digital System Design - Project I: Controlled Remote Car
--  File    : car_pkg.vhd
--  Part    : shared definitions (used by every other file)
--
--  PURPOSE
--  -------
--  This package is the "dictionary" of the whole project. Every other VHDL
--  file starts with:
--
--        library work;
--        use work.car_pkg.all;
--
--  and from then on it can use the names defined here (the command type,
--  the timing constants, the wireless-remote codes, the 7-segment codes,
--  the GPIO pin numbers). Keeping them in ONE place means:
--    * no two files can disagree about a number (e.g. the beep length),
--    * if we want to change a timing, we change it here once,
--    * the TA can read all the "magic numbers" in one file.
--
--  NOTE ON SIMULATION
--  ------------------
--  The constants below are the REAL values for the 50 MHz board. Every
--  module receives its timing as a GENERIC whose default value comes from
--  this package. A testbench can then override the generic with a tiny
--  value (e.g. 5 ticks instead of 500,000) so ModelSim finishes in seconds.
--  Quartus always uses the defaults, i.e. the real values.
--
--  Written in plain VHDL-93 so it compiles in ModelSim and in Quartus Lite.
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

package car_pkg is

    -- =========================================================================
    -- 1. CLOCK
    -- =========================================================================
    -- The DE10-Lite has a 50 MHz oscillator (MAX10_CLK1_50).
    -- One clock tick = 1 / 50,000,000 s = 20 ns.
    -- To wait T seconds we count T * 50,000,000 ticks.
    constant CLK_FREQ_HZ : natural := 50_000_000;

    -- =========================================================================
    -- 2. MOVEMENT COMMANDS
    -- =========================================================================
    -- An enumerated type: a signal of type cmd_t can hold exactly one of
    -- these five values. This makes the code readable (we write CMD_FWD, not
    -- "001") and the compiler stops us from assigning an invalid value.
    --
    -- The SAME type is used for:
    --   * the command the user selected   (output of command_latch)
    --   * the movement actually allowed   (output of safety_ctrl)
    type cmd_t is (
        CMD_STOP,   -- S : motors off
        CMD_FWD,    -- F : both wheels forward
        CMD_BWD,    -- B : both wheels backward
        CMD_LEFT,   -- L : pivot left  (left wheel stopped, right wheel forward)
        CMD_RIGHT   -- R : pivot right (left wheel forward, right wheel stopped)
    );

    -- =========================================================================
    -- 3. TIMING CONSTANTS (all in clock ticks of 20 ns)
    -- =========================================================================
    -- Formula used everywhere:  ticks = seconds * CLK_FREQ_HZ
    -- e.g. 10 ms = 0.010 * 50,000,000 = 500,000 ticks  ->  CLK_FREQ_HZ / 100

    -- ---- Input filtering ----------------------------------------------------
    -- Board switches (SW0, SW1): must be stable 10 ms before we accept them.
    constant SW_DEBOUNCE_TICKS  : natural := CLK_FREQ_HZ / 100;      -- 10 ms = 500,000
    -- IR sensors: must be stable 5 ms. Short enough to be "immediate" for a
    -- toy car, long enough to ignore the flicker KY-032 modules produce near
    -- their trigger distance.
    constant IR_FILTER_TICKS    : natural := CLK_FREQ_HZ / 200;      -- 5 ms  = 250,000
    -- Wireless remote (HT12D outputs D0-D3 + VT): the whole 5-bit word must
    -- be stable 20 ms before we read it. The HT12D itself needs several
    -- received words before it changes its outputs, so 20 ms costs nothing
    -- noticeable and guarantees we never read a half-changed code.
    constant RF_STABLE_TICKS    : natural := CLK_FREQ_HZ / 50;       -- 20 ms = 1,000,000

    -- ---- Command handling ---------------------------------------------------
    -- Two DIFFERENT direction commands arriving closer than this are treated
    -- as a conflict -> STOP (task 4).
    constant CONFLICT_TICKS     : natural := CLK_FREQ_HZ / 10;       -- 100 ms = 5,000,000
    -- When the car changes from one moving direction to another (e.g. F->B)
    -- the motors are first stopped for this long, to protect gears + L298N.
    constant REVERSE_PAUSE_TICKS: natural := CLK_FREQ_HZ / 10;       -- 100 ms = 5,000,000

    -- ---- Warning beep (task 6c, 13) ----------------------------------------
    -- Pattern: 1 kHz tone for 0.2 s, silence for 0.2 s, repeat.
    constant BEEP_PHASE_TICKS   : natural := CLK_FREQ_HZ / 5;        -- 0.2 s = 10,000,000
    constant BEEP_FREQ_HZ       : natural := 1_000;

    -- ---- Police siren (task 9b, 13) ----------------------------------------
    -- Pattern: 600 Hz for 0.5 s, then 1200 Hz for 0.5 s, repeat (hi-lo siren).
    constant SIREN_PHASE_TICKS  : natural := CLK_FREQ_HZ / 2;        -- 0.5 s = 25,000,000
    constant SIREN_LOW_HZ       : natural := 600;
    constant SIREN_HIGH_HZ      : natural := 1_200;

    -- ---- Tone generation ----------------------------------------------------
    -- A square wave of frequency f is made by flipping the buzzer pin every
    -- HALF period:   half_period_ticks = CLK_FREQ_HZ / (2 * f)
    constant TONE_BEEP_HALF     : natural := CLK_FREQ_HZ / (2 * BEEP_FREQ_HZ);   -- 25,000
    constant TONE_LOW_HALF      : natural := CLK_FREQ_HZ / (2 * SIREN_LOW_HZ);   -- 41,666
    constant TONE_HIGH_HALF     : natural := CLK_FREQ_HZ / (2 * SIREN_HIGH_HZ);  -- 20,833

    -- ---- Lights -------------------------------------------------------------
    -- Police light bar: red and blue swap every 0.25 s (task 9a).
    constant LIGHT_SWAP_TICKS   : natural := CLK_FREQ_HZ / 4;        -- 0.25 s = 12,500,000
    -- 7-segment: the command letter blinks with this half-period while the
    -- selected direction is blocked by an obstacle.
    constant DISP_BLINK_TICKS   : natural := CLK_FREQ_HZ / 4;        -- 0.25 s = 12,500,000
    -- Car turn blinkers (extra, Part 7): toggle every 0.3 s.
    constant BLINKER_TICKS      : natural := (CLK_FREQ_HZ / 10) * 3; -- 0.3 s = 15,000,000

    -- ---- Motor speed (PWM) ---------------------------------------------------
    -- The FPGA switches the active IN pin on and off very fast (PWM). The
    -- percentage of "on" time sets the wheel speed. 100 = full speed.
    -- TUNE THESE ON THE REAL CAR (change the number, recompile, test):
    constant SPEED_BASE_PCT     : natural := 75;   -- overall speed of the car (25 % slower than full)
    constant SPEED_LEFT_TRIM    : natural := 90;   -- left wheel forward (v10: 85 overcorrected -> right was faster; lower = slower)
    constant SPEED_LEFT_TRIM_BWD: natural := 90;   -- left wheel BACKWARD only (v12: 75 x 90 % = 67 % duty, same as forward)
    constant SPEED_RIGHT_TRIM   : natural := 100;  -- right wheel
    constant TURN_INNER_PCT     : natural := 45;   -- L / R: inner wheel slower but still turning (% of full)
    -- PWM frequency: 100 steps, one step every PWM_STEP_TICKS clocks
    -- 50,000,000 / (2000 * 100) = 250 Hz (slower PWM = more pull at low speed)
    constant PWM_STEP_TICKS     : natural := 2000;

    -- =========================================================================
    -- 4. WIRELESS REMOTE CODES (HT12E encoder in the remote -> HT12D on car)
    -- =========================================================================
    -- The HT12E sends 4 data bits. Each remote button pulls some of the 4
    -- data lines LOW through 1N4148 diodes (and pulls TE low so the HT12E
    -- transmits while the button is held). On the car the HT12D reproduces
    -- the 4 levels on D0-D3 and raises VT ("valid transmission").
    --
    -- Below, a code is written as the set of PRESSED lines, '1' = line
    -- pulled low by the button, in the order D3 D2 D1 D0. The rf_decoder
    -- inverts the HT12D outputs first (generic ACTIVE_LOW = true), so the
    -- constants read naturally: F = only line D0 pressed = "0001".
    --
    -- Choice of codes:
    --  * F, B, L, R use ONE line each. Pressing two direction buttons at the
    --    same time therefore gives a 2-line code, which is a CONFLICT -> STOP.
    --    (F+B together gives "0011" = the S code itself: also STOP.)
    --  * The other functions use 3-line codes, which two direction buttons
    --    can never produce.
    subtype rf_code_t is std_logic_vector(3 downto 0);
    constant RF_FWD        : rf_code_t := "0001";  -- F
    constant RF_BWD        : rf_code_t := "0010";  -- B
    constant RF_LEFT       : rf_code_t := "0100";  -- L
    constant RF_RIGHT      : rf_code_t := "1000";  -- R
    constant RF_STOP       : rf_code_t := "0011";  -- S
    constant RF_POWER_ON   : rf_code_t := "0111";  -- ON
    constant RF_POWER_OFF  : rf_code_t := "1011";  -- OFF
    constant RF_POLICE_ON  : rf_code_t := "1101";  -- POLICE ON
    constant RF_POLICE_OFF : rf_code_t := "1110";  -- POLICE OFF
    -- Every other code ("0000", "0101", "0110", "1001", "1010", "1100",
    -- "1111") is a conflict or unknown -> STOP (safe default).

    -- =========================================================================
    -- 5. SEVEN-SEGMENT CODES
    -- =========================================================================
    -- Each DE10-Lite display HEXn has 8 pins: bit 7 = decimal point (DP),
    -- bits 6..0 = segments g f e d c b a.  ACTIVE-LOW: '0' = segment lit.
    --
    --          a
    --        -----
    --     f |     | b
    --       |  g  |
    --        -----
    --     e |     | c
    --       |     |
    --        -----   . DP
    --          d
    --
    -- Bit order:      DP g f e d c b a
    subtype seg_t is std_logic_vector(7 downto 0);
    constant SEG_BLANK : seg_t := "11111111";  -- all off
    constant SEG_F     : seg_t := "10001110";  -- a e f g
    constant SEG_B     : seg_t := "10000011";  -- c d e f g      ("b")
    constant SEG_L     : seg_t := "11000111";  -- d e f
    constant SEG_R     : seg_t := "10101111";  -- e g            ("r")
    constant SEG_S     : seg_t := "10010010";  -- a c d f g
    constant SEG_O     : seg_t := "11000000";  -- a b c d e f
    constant SEG_P     : seg_t := "10001100";  -- a b e f g

    -- Returns the letter for a command: F b L r S
    function cmd_to_seg (c : cmd_t) return seg_t;

    -- TRUE for F, B, L, R  (i.e. any command that makes the motors turn)
    function is_moving (c : cmd_t) return boolean;

    -- =========================================================================
    -- 6. GPIO HEADER MAP (2x20 header "GPIO[35..0]" on the DE10-Lite)
    -- =========================================================================
    -- The top-level file uses these indices, so the wiring is documented in
    -- exactly one place. Header pin numbers are given in the comments.
    -- (Header pins 11 = 5 V, 12 = GND, 29 = 3.3 V, 30 = GND.)
    -- ---- inputs from the wireless receiver (HT12D, through 10k/20k dividers!) ----
    constant GP_RF_D0      : natural := 0;   -- header pin 1  <- HT12D D8  (data bit 0)
    constant GP_RF_D1      : natural := 1;   -- header pin 2  <- HT12D D9  (data bit 1)
    constant GP_RF_D2      : natural := 2;   -- header pin 3  <- HT12D D10 (data bit 2)
    constant GP_RF_D3      : natural := 3;   -- header pin 4  <- HT12D D11 (data bit 3)
    constant GP_RF_VT      : natural := 4;   -- header pin 5  <- HT12D VT  (1 = valid code received)
    -- ---- obstacle sensors (powered from 3.3 V) ----
    constant GP_IR_FRONT   : natural := 5;   -- header pin 6  <- KY-032 S   (0 = obstacle)
    constant GP_IR_BACK    : natural := 6;   -- header pin 7  <- KY-032 S   (0 = obstacle)
    constant GP_IR_LEFT    : natural := 7;   -- header pin 8  <- KY-032 S   (0 = obstacle)
    constant GP_IR_RIGHT   : natural := 8;   -- header pin 9  <- KY-032 S   (0 = obstacle)
    -- ---- motor driver ----
    constant GP_IN1        : natural := 9;   -- header pin 10 -> L298N IN1 (left motor)
    constant GP_IN2        : natural := 10;  -- header pin 13 -> L298N IN2 (left motor)
    constant GP_IN3        : natural := 11;  -- header pin 14 -> L298N IN3 (right motor)
    constant GP_IN4        : natural := 12;  -- header pin 15 -> L298N IN4 (right motor)
    -- ---- warning outputs ----
    constant GP_LIGHT_RED  : natural := 13;  -- header pin 16 -> 1k -> 2N2222 base (red bar)
    constant GP_LIGHT_BLUE : natural := 14;  -- header pin 17 -> 1k -> 2N2222 base (blue bar)
    constant GP_BUZZER     : natural := 15;  -- header pin 18 -> 1k -> 2N2222 base (buzzer)
    constant GP_LED_WARN   : natural := 16;  -- header pin 19 -> 220R -> warning LED
    -- ---- car lights (extra) ----
    constant GP_HEADLIGHT  : natural := 17;  -- header pin 20
    constant GP_BRAKE      : natural := 18;  -- header pin 21
    constant GP_BLINK_L    : natural := 19;  -- header pin 22
    constant GP_BLINK_R    : natural := 20;  -- header pin 23
    -- ---- bonus input ----
    constant GP_LDR_DARK   : natural := 21;  -- header pin 24 <- Arduino digital out (via divider!)

end package car_pkg;


package body car_pkg is

    -- -------------------------------------------------------------------------
    -- cmd_to_seg: which letter to show for each command
    -- -------------------------------------------------------------------------
    function cmd_to_seg (c : cmd_t) return seg_t is
    begin
        case c is
            when CMD_FWD   => return SEG_F;
            when CMD_BWD   => return SEG_B;
            when CMD_LEFT  => return SEG_L;
            when CMD_RIGHT => return SEG_R;
            when CMD_STOP  => return SEG_S;
        end case;
    end function cmd_to_seg;

    -- -------------------------------------------------------------------------
    -- is_moving: STOP is the only command that does not turn the motors
    -- -------------------------------------------------------------------------
    function is_moving (c : cmd_t) return boolean is
    begin
        return c /= CMD_STOP;
    end function is_moving;

end package body car_pkg;
