-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : sound_gen.vhd
--
--  PURPOSE
--  -------
--  Drives the PASSIVE buzzer. A passive buzzer makes a sound only when its
--  pin is switched on and off quickly; the switching rate is the pitch.
--  Two levels of timing are combined (task 13: patterns, not a constant
--  tone):
--    * TONE    : flip the pin every "half period" ticks -> a square wave
--                of the wanted frequency (half = 50 MHz / (2 * f)).
--    * PATTERN : a slower timer that switches the tone on/off (beep) or
--                changes its pitch (siren).
--
--  WHAT IS PLAYED (priority, task 11):
--    power = '0'          -> silence                         (priority 1)
--    blocked = '1'        -> WARNING BEEP: 1 kHz, 0.2 s on,
--                            0.2 s off, repeat               (priority 2)
--    police = '1'         -> SIREN: 600 Hz for 0.5 s, then
--                            1200 Hz for 0.5 s, repeat       (priority 3)
--    otherwise            -> silence
--  The warning beep wins over the siren because obstacle safety has a
--  higher priority than Police Mode.
--
--  Every time the sound type changes, both timers restart, so the beep
--  starts IMMEDIATELY with its "on" phase when an obstacle blocks the car.
--
--  GENERICS (board values in car_pkg; testbench uses small ones)
--    BEEP_PHASE  : length of beep on / off phase      (10,000,000 = 0.2 s)
--    SIREN_PHASE : length of each siren tone          (25,000,000 = 0.5 s)
--    BEEP_HALF   : half period of the 1 kHz tone      (25,000)
--    LOW_HALF    : half period of the 600 Hz tone     (41,666)
--    HIGH_HALF   : half period of the 1200 Hz tone    (20,833)
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity sound_gen is
    generic (
        BEEP_PHASE  : positive := 10_000_000;
        SIREN_PHASE : positive := 25_000_000;
        BEEP_HALF   : positive := 25_000;
        LOW_HALF    : positive := 41_666;
        HIGH_HALF   : positive := 20_833
    );
    port (
        clk     : in  std_logic;
        rst_n   : in  std_logic;
        power   : in  std_logic;   -- '1' = system ON
        blocked : in  std_logic;   -- '1' = movement blocked by an obstacle
        police  : in  std_logic;   -- '1' = police mode requested
        buzzer  : out std_logic    -- to the buzzer transistor
    );
end entity sound_gen;

architecture rtl of sound_gen is

    type mode_t is (M_SILENT, M_BEEP, M_SIREN);

    -- the largest of the two phase lengths / three half periods
    function max2 (a, b : positive) return positive is
    begin
        if a > b then return a; else return b; end if;
    end function;
    constant PHASE_MAX : positive := max2(BEEP_PHASE, SIREN_PHASE);
    constant HALF_MAX  : positive := max2(BEEP_HALF, max2(LOW_HALF, HIGH_HALF));

    signal mode      : mode_t := M_SILENT;   -- sound playing now
    signal pat_cnt   : natural range 0 to PHASE_MAX - 1 := 0;
    signal pat_phase : std_logic := '0';     -- beep: 0 = on, 1 = off | siren: 0 = low, 1 = high
    signal tone_cnt  : natural range 0 to HALF_MAX - 1 := 0;
    signal tone      : std_logic := '0';     -- the square wave
    signal buzz_r    : std_logic := '0';

begin

    process (clk)
        variable want       : mode_t;
        variable phase_len  : positive;
        variable half       : positive;
    begin
        if rising_edge(clk) then
            -- ---------- 1. which sound should play? (priority) ----------
            if power = '0' then
                want := M_SILENT;
            elsif blocked = '1' then
                want := M_BEEP;
            elsif police = '1' then
                want := M_SIREN;
            else
                want := M_SILENT;
            end if;

            if rst_n = '0' then
                mode      <= M_SILENT;
                pat_cnt   <= 0;
                pat_phase <= '0';
                tone_cnt  <= 0;
                tone      <= '0';
                buzz_r    <= '0';

            elsif want /= mode then
                -- ---------- 2. sound type changed: restart everything ----------
                mode      <= want;
                pat_cnt   <= 0;
                pat_phase <= '0';
                tone_cnt  <= 0;
                tone      <= '0';
                buzz_r    <= '0';

            else
                -- ---------- 3. pattern timer ----------
                if mode = M_BEEP then
                    phase_len := BEEP_PHASE;
                else
                    phase_len := SIREN_PHASE;
                end if;

                if mode = M_SILENT then
                    pat_cnt   <= 0;
                    pat_phase <= '0';
                elsif pat_cnt >= phase_len - 1 then
                    pat_cnt   <= 0;
                    pat_phase <= not pat_phase;   -- next phase
                else
                    pat_cnt <= pat_cnt + 1;
                end if;

                -- ---------- 4. tone generator ----------
                if mode = M_BEEP then
                    half := BEEP_HALF;            -- 1 kHz
                elsif pat_phase = '0' then
                    half := LOW_HALF;             -- siren low tone 600 Hz
                else
                    half := HIGH_HALF;            -- siren high tone 1200 Hz
                end if;

                if mode = M_SILENT then
                    tone_cnt <= 0;
                    tone     <= '0';
                elsif tone_cnt >= half - 1 then
                    tone_cnt <= 0;
                    tone     <= not tone;         -- flip every half period
                else
                    tone_cnt <= tone_cnt + 1;
                end if;

                -- ---------- 5. output ----------
                if mode = M_SIREN then
                    buzz_r <= tone;                       -- siren: always sounding
                elsif mode = M_BEEP and pat_phase = '0' then
                    buzz_r <= tone;                       -- beep: only in the "on" phase
                else
                    buzz_r <= '0';                        -- silence (transistor off)
                end if;
            end if;
        end if;
    end process;

    buzzer <= buzz_r;

end architecture rtl;
