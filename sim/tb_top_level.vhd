-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_top_level.vhd   (FULL-SYSTEM self-checking testbench)
--
--  This is the simulation to record for the "ModelSim video" (task 15).
--  It plays a complete story on the real top-level entity, through the
--  real board pins: the testbench acts as the board switches, the HT12D
--  receiver (remote buttons) and the 4 IR sensors, and it checks the
--  motor pins, the light bar, the buzzer, the warning LED and the
--  7-segment displays. Each step prints "STEP n: ..." in the transcript.
--
--  All timings are shrunk (generics) so the whole story takes ~70 us of
--  simulated time instead of minutes.
--
--  Run:  do compile_all.do
--        do wave_top.do        (opens the waveform with named groups)
--        run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity tb_top_level is
end entity tb_top_level;

architecture sim of tb_top_level is

    -- shrunk timings (clock cycles)
    constant T_DEB    : positive := 4;     -- switch / IR / RF filters
    constant T_CONF   : positive := 200;   -- conflict window
    constant T_PAUSE  : positive := 20;    -- direction-change pause
    constant T_BEEP   : positive := 60;    -- beep on/off phase
    constant T_SIREN  : positive := 100;   -- siren tone length
    constant H_BEEP   : positive := 4;     -- beep tone half period
    constant H_LOW    : positive := 7;     -- siren low tone half period
    constant H_HIGH   : positive := 3;     -- siren high tone half period
    constant T_LIGHT  : positive := 25;    -- light bar swap
    constant T_BLINK  : positive := 25;    -- display blink / blinkers

    signal clk   : std_logic := '0';
    signal done  : std_logic := '0';
    signal KEY   : std_logic_vector(1 downto 0) := "11";
    signal SW    : std_logic_vector(9 downto 0) := (others => '0');
    signal LEDR  : std_logic_vector(9 downto 0);
    signal HEX0, HEX1, HEX2, HEX3, HEX4, HEX5 : std_logic_vector(7 downto 0);
    signal GPIO  : std_logic_vector(35 downto 0) := (others => 'Z');

    -- readable names for the waveform window
    signal motors    : std_logic_vector(3 downto 0);   -- IN1 IN2 IN3 IN4
    signal light_red, light_blue, buzzer, warn_led : std_logic;
    signal step_no   : natural := 0;

begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.top_level
        generic map (
            G_SW_DEBOUNCE => T_DEB,  G_IR_FILTER  => T_DEB,  G_RF_STABLE => T_DEB,
            G_RF_ACTIVE_LOW => true, G_CONFLICT   => T_CONF, G_PAUSE     => T_PAUSE,
            G_BEEP_PHASE  => T_BEEP, G_SIREN_PHASE => T_SIREN,
            G_BEEP_HALF   => H_BEEP, G_LOW_HALF   => H_LOW,  G_HIGH_HALF => H_HIGH,
            G_LIGHT_SWAP  => T_LIGHT, G_DISP_BLINK => T_BLINK, G_BLINKER  => T_BLINK,
            G_SPEED_BASE => 100, G_SPEED_LEFT => 100, G_SPEED_LEFT_B => 100, G_SPEED_RIGHT => 100,
            G_TURN_INNER => 0, G_PWM_STEP => 1)
        port map (
            MAX10_CLK1_50 => clk, KEY => KEY, SW => SW, LEDR => LEDR,
            HEX0 => HEX0, HEX1 => HEX1, HEX2 => HEX2,
            HEX3 => HEX3, HEX4 => HEX4, HEX5 => HEX5,
            GPIO => GPIO);

    motors     <= GPIO(GP_IN1) & GPIO(GP_IN2) & GPIO(GP_IN3) & GPIO(GP_IN4);
    light_red  <= GPIO(GP_LIGHT_RED);
    light_blue <= GPIO(GP_LIGHT_BLUE);
    buzzer     <= GPIO(GP_BUZZER);
    warn_led   <= GPIO(GP_LED_WARN);

    story : process
        variable errors : natural := 0;
        variable edges, minrun, maxrun, runlen : natural;
        variable n_red, n_blue, n_hex_on, n_hex_off : natural;

        procedure tick (count : natural) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;
        end procedure;

        procedure check (cond : boolean; msg : string) is
        begin
            if not cond then
                report "FAIL (step " & integer'image(step_no) & "): " & msg severity error;
                errors := errors + 1;
            end if;
        end procedure;

        procedure step (n : natural; msg : string) is
        begin
            step_no <= n;
            report "STEP " & integer'image(n) & ": " & msg severity note;
        end procedure;

        -- the testbench as the HT12D: hold a remote button, then release it
        procedure press (code : rf_code_t) is
        begin
            GPIO(GP_RF_D0) <= not code(0);   -- HT12D outputs: pressed line = '0'
            GPIO(GP_RF_D1) <= not code(1);
            GPIO(GP_RF_D2) <= not code(2);
            GPIO(GP_RF_D3) <= not code(3);
            GPIO(GP_RF_VT) <= '1';
            tick(4 * T_DEB);
            GPIO(GP_RF_VT) <= '0';
            tick(3 * T_DEB);
        end procedure;

        -- wait until the motors show "pattern" (fail after "limit" clocks)
        procedure expect_motors (pattern : std_logic_vector(3 downto 0);
                                 limit : natural; msg : string) is
            variable k : natural := 0;
        begin
            while motors /= pattern and k < limit loop
                tick(1);
                k := k + 1;
            end loop;
            check(motors = pattern, msg);
        end procedure;

        -- watch the buzzer: number of edges and shortest / longest run
        procedure observe_buzzer (len : natural) is
            variable first : boolean := true;
            variable prev  : std_logic;
        begin
            edges := 0; runlen := 0; minrun := 1000; maxrun := 0;
            prev := buzzer;
            for k in 1 to len loop
                tick(1);
                runlen := runlen + 1;
                if buzzer /= prev then
                    edges := edges + 1;
                    if not first then
                        if runlen < minrun then minrun := runlen; end if;
                        if runlen > maxrun then maxrun := runlen; end if;
                    end if;
                    first := false;
                    runlen := 0;
                end if;
                prev := buzzer;
            end loop;
        end procedure;

        -- watch the light bar and HEX0 for "len" clocks
        procedure observe_lights (len : natural; letter : seg_t) is
        begin
            n_red := 0; n_blue := 0; n_hex_on := 0; n_hex_off := 0;
            for k in 1 to len loop
                tick(1);
                check(not (light_red = '1' and light_blue = '1'), "red and blue on together");
                if light_red  = '1' then n_red  := n_red  + 1; end if;
                if light_blue = '1' then n_blue := n_blue + 1; end if;
                if HEX0 = letter then n_hex_on := n_hex_on + 1; end if;
                if HEX0 = SEG_BLANK then n_hex_off := n_hex_off + 1; end if;
            end loop;
        end procedure;

        procedure expect_status_off is
        begin
            check(HEX5 = SEG_O and HEX4 = SEG_F and HEX3 = SEG_F, "display must show OFF");
            check(HEX0 = SEG_BLANK, "HEX0 must be blank while OFF");
        end procedure;

    begin
        -- idle levels of the outside world
        GPIO(GP_RF_D0) <= '1'; GPIO(GP_RF_D1) <= '1';
        GPIO(GP_RF_D2) <= '1'; GPIO(GP_RF_D3) <= '1';
        GPIO(GP_RF_VT) <= '0';
        GPIO(GP_IR_FRONT) <= '1'; GPIO(GP_IR_BACK)  <= '1';   -- '1' = no obstacle
        GPIO(GP_IR_LEFT)  <= '1'; GPIO(GP_IR_RIGHT) <= '1';
        GPIO(GP_LDR_DARK) <= '0';

        -- ------------------------------------------------------------------
        step(1, "reset with KEY0: car must be OFF");                      -- C1
        KEY(0) <= '0'; tick(10); KEY(0) <= '1'; tick(10);
        check(motors = "0000", "motors must be off after reset");
        expect_status_off;
        check(light_red = '0' and light_blue = '0' and buzzer = '0', "no lights/sound after reset");

        -- ------------------------------------------------------------------
        step(2, "remote ON while kill switch SW0 = 0: must stay OFF");    -- C2
        press(RF_POWER_ON);
        tick(10);
        check(LEDR(8) = '1', "LEDR8 must show the stored ON request");
        check(LEDR(5) = '0', "system must stay OFF while SW0 = 0");
        expect_status_off;

        -- ------------------------------------------------------------------
        step(3, "SW0 = 1: system ON, display shows S");                   -- C3
        SW(0) <= '1'; tick(3 * T_DEB);
        check(LEDR(5) = '1', "system must be ON");
        check(HEX0 = SEG_S and HEX5 = SEG_BLANK, "display must show S");
        check(motors = "0000", "car must wait for a command");

        -- ------------------------------------------------------------------
        step(4, "F: forward, latched");                                   -- C9, C10
        press(RF_FWD);
        expect_motors("1010", 10, "F must drive forward (1010)");
        check(HEX0 = SEG_F, "display must show F");
        tick(100);
        check(motors = "1010", "F must stay latched after release");
        check(GPIO(GP_BRAKE) = '0', "brake light off while driving");

        -- ------------------------------------------------------------------
        step(5, "B: 100 ms pause, then backward");                        -- C12
        tick(T_CONF);
        press(RF_BWD);
        check(motors = "0000", "F -> B must pause first");
        expect_motors("0101", 2 * T_PAUSE, "B must drive backward (0101) after the pause");
        check(HEX0 = SEG_B, "display must show b");

        -- ------------------------------------------------------------------
        step(6, "L and R: turn, blinkers flash");                         -- C9
        tick(T_CONF);
        press(RF_LEFT);
        expect_motors("0010", 2 * T_PAUSE, "L must pivot left (0010)");
        check(HEX0 = SEG_L, "display must show L");
        tick(2);
        check(GPIO(GP_BLINK_L) = '1' and GPIO(GP_BLINK_R) = '0', "left blinker on while turning left");
        tick(T_CONF);
        press(RF_RIGHT);
        expect_motors("1000", 2 * T_PAUSE, "R must pivot right (1000)");
        check(HEX0 = SEG_R, "display must show r");

        -- ------------------------------------------------------------------
        step(7, "S: stop, brake lights on");                              -- C11
        press(RF_STOP);
        expect_motors("0000", 10, "S must stop the motors");
        check(HEX0 = SEG_S, "display must show S");
        tick(3);
        check(GPIO(GP_BRAKE) = '1', "brake light on when stopped");

        -- ------------------------------------------------------------------
        step(8, "F, then obstacle in front: stop + warning LED + beep + blink");  -- C21, C24
        tick(T_CONF);
        press(RF_FWD);
        expect_motors("1010", 2 * T_PAUSE, "F must drive forward");
        GPIO(GP_IR_FRONT) <= '0';                                -- hand in front
        expect_motors("0000", 3 * T_DEB, "front obstacle must stop the car");
        tick(2);
        check(warn_led = '1' and LEDR(9) = '1', "warning LED must be on");
        observe_buzzer(T_BEEP - 8);
        check(edges > 4 and minrun = H_BEEP and maxrun = H_BEEP, "warning beep must play (1 kHz tone)");
        observe_lights(4 * T_BLINK, SEG_F);
        check(n_hex_on > T_BLINK and n_hex_off > T_BLINK, "HEX0 'F' must blink while blocked");

        -- ------------------------------------------------------------------
        step(9, "B with the front still blocked: allowed (safe direction)"); -- C22
        tick(T_CONF);
        press(RF_BWD);
        expect_motors("0101", 2 * T_PAUSE, "B must work while the front is blocked");
        check(warn_led = '0', "no warning when moving away from the obstacle");

        -- ------------------------------------------------------------------
        step(10, "Police ON: red/blue alternate, siren, POL on display");  -- C31, C32
        press(RF_POLICE_ON);
        tick(5);
        check(HEX5 = SEG_P and HEX4 = SEG_O and HEX3 = SEG_L, "display must show POL");
        check(HEX0 = SEG_B, "HEX0 must still show the command");
        check(LEDR(6) = '1', "LEDR6 must show police mode");
        check(motors = "0101", "police mode must not change the movement");
        observe_lights(6 * T_LIGHT, SEG_B);
        check(n_red > 2 * T_LIGHT and n_blue > 2 * T_LIGHT, "red and blue must alternate");
        observe_buzzer(T_SIREN - 10);
        check(edges > 4 and (minrun = H_LOW or minrun = H_HIGH), "siren must play");

        -- ------------------------------------------------------------------
        step(11, "Police ON + F into the obstacle: STILL blocked, beep replaces siren"); -- C29, C33
        tick(T_CONF);
        press(RF_FWD);
        tick(3);
        check(motors = "0000", "police mode must NOT override the obstacle");
        check(warn_led = '1', "warning LED must be on");
        observe_buzzer(T_BEEP - 8);
        check(minrun = H_BEEP and maxrun = H_BEEP, "the warning beep must play, not the siren");
        observe_lights(4 * T_LIGHT, SEG_F);
        check(n_red > T_LIGHT and n_blue > T_LIGHT, "light bar keeps flashing while blocked");

        -- ------------------------------------------------------------------
        step(12, "obstacle removed: car continues forward by itself");     -- C25
        GPIO(GP_IR_FRONT) <= '1';
        expect_motors("1010", 3 * T_DEB + 2 * T_PAUSE, "car must continue forward");
        check(warn_led = '0', "warning must stop");

        -- ------------------------------------------------------------------
        step(13, "L + R pressed together: conflict -> STOP");              -- C17
        tick(T_CONF);
        press("1100");
        expect_motors("0000", 10, "two buttons together must stop the car");
        check(HEX0 = SEG_S, "display must show S");

        -- ------------------------------------------------------------------
        step(14, "F then B in quick succession: conflict -> STOP");        -- C15
        tick(T_CONF);
        press(RF_FWD);
        press(RF_BWD);                    -- arrives well inside the 200-clock window
        tick(T_PAUSE + 5);
        check(motors = "0000", "quick F then B must be treated as a conflict");
        check(HEX0 = SEG_S, "display must show S");

        -- ------------------------------------------------------------------
        step(15, "Police OFF");                                            -- C34
        press(RF_POLICE_OFF);
        tick(5);
        check(HEX5 = SEG_BLANK and LEDR(6) = '0', "POL must disappear");
        check(light_red = '0' and light_blue = '0', "light bar must be off");
        observe_buzzer(50);
        check(edges = 0, "siren must stop");

        -- ------------------------------------------------------------------
        step(16, "remote OFF while driving: stop, OFF on display; ON again: car waits"); -- C4, C6
        tick(T_CONF);
        press(RF_FWD);
        expect_motors("1010", 2 * T_PAUSE, "F must drive");
        press(RF_POWER_OFF);
        expect_motors("0000", 5, "remote OFF must stop the car");
        expect_status_off;
        press(RF_POWER_ON);
        tick(5);
        check(HEX0 = SEG_S and motors = "0000", "after ON the car must wait (S)");

        -- ------------------------------------------------------------------
        step(17, "kill switch SW0 off while driving, police requested: everything off"); -- C5, C7
        tick(T_CONF);
        press(RF_FWD);
        press(RF_POLICE_ON);
        expect_motors("1010", 2 * T_PAUSE, "F must drive");
        SW(0) <= '0';
        expect_motors("0000", 3 * T_DEB, "SW0 off must stop the car");
        expect_status_off;
        observe_buzzer(50);
        check(edges = 0 and light_red = '0' and light_blue = '0', "OFF silences police mode");
        SW(0) <= '1'; tick(3 * T_DEB);
        check(motors = "0000" and HEX0 = SEG_S, "after SW0 on again the car must wait");
        check(HEX5 = SEG_P, "police mode resumes when power returns");
        press(RF_POLICE_OFF);

        -- ------------------------------------------------------------------
        step(18, "board switches: SW2 police backup, SW3 headlights, SW1 power bypass"); -- C36
        SW(2) <= '1'; tick(3 * T_DEB);
        check(HEX5 = SEG_P, "SW2 must turn police mode on");
        SW(2) <= '0'; tick(3 * T_DEB);
        check(HEX5 = SEG_BLANK, "SW2 off must end police mode");
        SW(3) <= '1'; tick(3 * T_DEB);
        check(GPIO(GP_HEADLIGHT) = '1', "SW3 must force the headlights on");
        SW(3) <= '0'; GPIO(GP_LDR_DARK) <= '1'; tick(3 * T_DEB);
        check(GPIO(GP_HEADLIGHT) = '1', "dark signal must turn the headlights on");
        GPIO(GP_LDR_DARK) <= '0';
        press(RF_POWER_OFF); tick(3);
        check(LEDR(5) = '0', "remote OFF -> system OFF");
        SW(1) <= '1'; tick(3 * T_DEB);
        check(LEDR(5) = '1', "SW1 = 1 must power the system without the remote ON");
        SW(1) <= '0'; tick(3 * T_DEB);

        -- ------------------------------------------------------------------
        step(19, "KEY0 reset while driving: back to the safe OFF state");
        press(RF_POWER_ON);
        tick(T_CONF);
        press(RF_LEFT);
        expect_motors("0010", 2 * T_PAUSE, "L must drive");
        KEY(0) <= '0'; tick(6);
        check(motors = "0000", "reset must stop the motors");
        KEY(0) <= '1'; tick(10);
        expect_status_off;

        -- ------------------------------------------------------------------
        if errors = 0 then
            report "tb_top_level: ALL CHECKS PASSED (19 steps)" severity note;
        else
            report "tb_top_level: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
