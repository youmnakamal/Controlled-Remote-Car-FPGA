-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : tb_sound_gen.vhd   (self-checking testbench)
--
--  Small generics: BEEP_PHASE 40, SIREN_PHASE 60, BEEP_HALF 4,
--  LOW_HALF 6, HIGH_HALF 3 (clock cycles). Checks:
--   T1  power on, nothing requested -> silence
--   T2  blocked -> beep: tone with half period 4 during the first 40
--       clocks, silence during the next 40, then tone again        (C21, C38)
--   T3  police -> siren: half period 6 (low) for 60 clocks, then
--       half period 3 (high), never silent                          (C31, C38)
--   T4  blocked + police -> the BEEP plays, not the siren           (C33)
--   T5  power off with blocked + police -> silence                  (C7)
--  Run:  vsim work.tb_sound_gen ; add wave -r /* ; run -all
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity tb_sound_gen is
end entity tb_sound_gen;

architecture sim of tb_sound_gen is
    constant BP : positive := 40;
    constant SP : positive := 60;
    constant BH : positive := 4;
    constant LH : positive := 6;
    constant HH : positive := 3;
    signal clk     : std_logic := '0';
    signal done    : std_logic := '0';
    signal rst_n   : std_logic := '0';
    signal power   : std_logic := '0';
    signal blocked : std_logic := '0';
    signal police  : std_logic := '0';
    signal buzzer  : std_logic;
begin

    clk <= not clk after 10 ns when done = '0' else '0';

    dut : entity work.sound_gen
        generic map (BEEP_PHASE => BP, SIREN_PHASE => SP, BEEP_HALF => BH,
                     LOW_HALF => LH, HIGH_HALF => HH)
        port map (clk => clk, rst_n => rst_n, power => power,
                  blocked => blocked, police => police, buzzer => buzzer);

    stim : process
        variable errors : natural := 0;
        variable edges  : natural;
        variable runlen, minrun, maxrun : natural;
        variable prev   : std_logic;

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
                report "FAIL: " & msg severity error;
                errors := errors + 1;
            end if;
        end procedure;

        -- watch the buzzer for "len" clocks: count level changes and the
        -- shortest / longest time between two changes (ignoring the first
        -- and last partial runs)
        procedure observe (len : natural) is
            variable first : boolean := true;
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
                    first  := false;
                    runlen := 0;
                end if;
                prev := buzzer;
            end loop;
        end procedure;

    begin
        rst_n <= '0'; tick(2); rst_n <= '1';

        -- T1
        power <= '1';
        observe(100);
        check(edges = 0 and buzzer = '0', "T1 must be silent");

        -- T2: beep
        blocked <= '1'; tick(2);
        observe(BP - 4);                                   -- inside the ON phase
        check(edges >= 6, "T2 beep ON phase must contain a tone");
        check(minrun = BH and maxrun = BH,
              "T2 beep half period must be " & integer'image(BH) & ", got "
              & integer'image(minrun) & ".." & integer'image(maxrun));
        tick(6);                                           -- move into the OFF phase
        observe(BP - 8);
        check(edges = 0 and buzzer = '0', "T2 beep OFF phase must be silent");
        tick(6);
        observe(BP - 8);
        check(edges >= 6, "T2 beep must repeat (second ON phase)");

        -- T3: siren
        blocked <= '0'; police <= '1'; tick(2);
        observe(SP - 4);
        check(minrun = LH and maxrun = LH, "T3 low tone half period must be "
              & integer'image(LH) & ", got " & integer'image(minrun) & ".." & integer'image(maxrun));
        tick(6);
        observe(SP - 8);
        check(minrun = HH and maxrun = HH, "T3 high tone half period must be "
              & integer'image(HH) & ", got " & integer'image(minrun) & ".." & integer'image(maxrun));

        -- T4: blocked + police -> beep wins
        blocked <= '1'; tick(2);
        observe(BP - 4);
        check(minrun = BH and maxrun = BH, "T4 blocked + police must play the BEEP");

        -- T5: power off
        power <= '0'; tick(2);
        observe(100);
        check(edges = 0 and buzzer = '0', "T5 power off must be silent");

        if errors = 0 then
            report "tb_sound_gen: ALL CHECKS PASSED" severity note;
        else
            report "tb_sound_gen: " & integer'image(errors) & " CHECK(S) FAILED" severity error;
        end if;
        done <= '1';
        wait;
    end process;

end architecture sim;
