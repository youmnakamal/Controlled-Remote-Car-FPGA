-- =============================================================================
--  CSEN 605 - Project I: Controlled Remote Car
--  File    : rf_decoder.vhd
--
--  PURPOSE
--  -------
--  Reads the wireless remote. In the car, the 433 MHz receiver feeds an
--  HT12D decoder chip, which gives the FPGA:
--     D0..D3 : the 4 data bits of the last valid code (kept / latched)
--     VT     : '1' while a valid transmission is being received
--               (i.e. while a remote button is held down)
--  This module turns those 5 wires into clean one-clock EVENTS:
--     dir_evt  + dir_cmd : "the user pressed F / B / L / R"
--     stop_evt           : "the user pressed S", or a conflict, or an
--                          unknown code  -> the car must stop
--  and two remembered REQUESTS:
--     power_req  : set by the ON button,     cleared by the OFF button
--     police_req : set by POLICE ON button,  cleared by POLICE OFF button
--
--  HOW IT WORKS
--  ------------
--  1) The 5 inputs go through a 2-flip-flop synchroniser (see sync_debounce
--     for why).
--  2) The HT12D outputs are active-low (a pressed line reads '0'), so with
--     ACTIVE_LOW = true they are inverted: '1' now means "pressed line".
--  3) WORD FILTER: the 5-bit word {VT, code} must stay exactly the same for
--     STABLE_TICKS cycles before it is accepted. So we can never read a
--     code while its bits are still changing.
--  4) EVENT: every time a NEW word is accepted and its VT bit is '1', the
--     code is decoded once. Holding a button = one event (the word does not
--     change). Pressing a second button while holding the first changes the
--     code -> a new event (e.g. F then F+B -> "0011" = STOP).
--     Releasing all buttons (VT -> '0') produces no event: the command
--     stays latched, as required.
--
--  GENERICS
--    STABLE_TICKS : word-stability time. Board 1,000,000 (20 ms).
--    ACTIVE_LOW   : true for the HT12E/HT12D remote (buttons pull lines
--                   low). Set false for a ready-made 433 MHz kit whose
--                   receiver outputs go HIGH when a button is pressed.
-- =============================================================================

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.car_pkg.all;

entity rf_decoder is
    generic (
        STABLE_TICKS : positive := 1_000_000;
        ACTIVE_LOW   : boolean  := true
    );
    port (
        clk        : in  std_logic;
        rst_n      : in  std_logic;
        rf_d       : in  std_logic_vector(3 downto 0);  -- raw HT12D D3..D0
        rf_vt      : in  std_logic;                     -- raw HT12D VT
        dir_evt    : out std_logic;                     -- 1-clock pulse: a direction was pressed
        dir_cmd    : out cmd_t;                         -- which direction (valid with dir_evt)
        stop_evt   : out std_logic;                     -- 1-clock pulse: S / conflict / unknown
        power_req  : out std_logic;                     -- '1' after ON, '0' after OFF
        police_req : out std_logic;                     -- '1' after POLICE ON, '0' after POLICE OFF
        vt_clean   : out std_logic;                     -- filtered VT (for a board LED)
        code_clean : out rf_code_t                      -- last accepted code (for debugging)
    );
end entity rf_decoder;

architecture rtl of rf_decoder is

    -- word = VT (bit 4) & pressed-lines code (bits 3..0)
    signal s1, s2      : std_logic_vector(4 downto 0) := (others => '0');  -- synchroniser
    signal cand        : std_logic_vector(4 downto 0) := (others => '0');  -- word being timed
    signal cnt         : natural range 0 to STABLE_TICKS - 1 := 0;
    signal accepted    : std_logic_vector(4 downto 0) := (others => '0');  -- last accepted word
    signal new_press   : std_logic := '0';   -- a new word with VT = '1' was accepted

    signal dir_evt_r   : std_logic := '0';
    signal dir_cmd_r   : cmd_t     := CMD_STOP;
    signal stop_evt_r  : std_logic := '0';
    signal power_r     : std_logic := '0';
    signal police_r    : std_logic := '0';

begin

    -- -------------------------------------------------------------------------
    -- Stage 1-3: synchronise, fix polarity, word-stability filter
    -- -------------------------------------------------------------------------
    filter_proc : process (clk)
        variable raw : std_logic_vector(4 downto 0);
    begin
        if rising_edge(clk) then
            -- build the raw word with the right polarity
            raw(4) := rf_vt;
            if ACTIVE_LOW then
                raw(3 downto 0) := not rf_d;   -- '0' on the wire = pressed
            else
                raw(3 downto 0) := rf_d;       -- '1' on the wire = pressed
            end if;

            if rst_n = '0' then
                s1        <= (others => '0');
                s2        <= (others => '0');
                cand      <= (others => '0');
                cnt       <= 0;
                accepted  <= (others => '0');
                new_press <= '0';
            else
                s1 <= raw;          -- synchroniser flip-flop 1
                s2 <= s1;           -- synchroniser flip-flop 2
                new_press <= '0';   -- default: no event this cycle

                if s2 /= cand then
                    -- the word changed: start timing the new word
                    cand <= s2;
                    cnt  <= 0;
                elsif cnt = STABLE_TICKS - 1 then
                    -- the word has been stable long enough
                    if cand /= accepted then
                        accepted <= cand;
                        if cand(4) = '1' then      -- VT = 1: a button is held
                            new_press <= '1';
                        end if;
                    end if;
                else
                    cnt <= cnt + 1;
                end if;
            end if;
        end if;
    end process filter_proc;

    -- -------------------------------------------------------------------------
    -- Stage 4: decode an accepted code into events / requests
    -- -------------------------------------------------------------------------
    decode_proc : process (clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                dir_evt_r  <= '0';
                dir_cmd_r  <= CMD_STOP;
                stop_evt_r <= '0';
                power_r    <= '0';     -- after reset the car is OFF
                police_r   <= '0';
            else
                dir_evt_r  <= '0';     -- events last exactly one clock
                stop_evt_r <= '0';

                if new_press = '1' then
                    case accepted(3 downto 0) is
                        when RF_FWD        => dir_evt_r <= '1'; dir_cmd_r <= CMD_FWD;
                        when RF_BWD        => dir_evt_r <= '1'; dir_cmd_r <= CMD_BWD;
                        when RF_LEFT       => dir_evt_r <= '1'; dir_cmd_r <= CMD_LEFT;
                        when RF_RIGHT      => dir_evt_r <= '1'; dir_cmd_r <= CMD_RIGHT;
                        when RF_STOP       => stop_evt_r <= '1';
                        when RF_POWER_ON   => power_r  <= '1';
                        when RF_POWER_OFF  => power_r  <= '0';
                        when RF_POLICE_ON  => police_r <= '1';
                        when RF_POLICE_OFF => police_r <= '0';
                        -- two direction buttons together, or an unknown
                        -- code: conflict -> STOP (task 4)
                        when others        => stop_evt_r <= '1';
                    end case;
                end if;
            end if;
        end if;
    end process decode_proc;

    dir_evt    <= dir_evt_r;
    dir_cmd    <= dir_cmd_r;
    stop_evt   <= stop_evt_r;
    power_req  <= power_r;
    police_req <= police_r;
    vt_clean   <= accepted(4);
    code_clean <= accepted(3 downto 0);

end architecture rtl;
