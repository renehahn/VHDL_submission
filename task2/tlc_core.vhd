library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tlc_pkg.all;

entity tlc_core is
  generic (
    CLK_HZ_G          : positive := CLK_HZ_C;
    GREEN_DURATION_S_G: positive := 30;
    ALL_RED_DURATION_S_G : natural := 1;
    NIGHT_START_H_G   : natural range 0 to 23 := 22;
    NIGHT_START_M_G   : natural range 0 to 59 := 0;
    NIGHT_END_H_G     : natural range 0 to 23 := 5;
    NIGHT_END_M_G     : natural range 0 to 59 := 0
  );
  port (
    clk_i      : in  std_logic;
    rst_n_i    : in  std_logic;
    hour_i     : in  unsigned(4 downto 0);
    minute_i   : in  unsigned(5 downto 0);

    a2_red_o    : out std_logic;
    a2_yellow_o : out std_logic;
    a2_green_o  : out std_logic;

    a3_red_o    : out std_logic;
    a3_yellow_o : out std_logic;
    a3_green_o  : out std_logic;

    ped_a2_red_o   : out std_logic;
    ped_a2_green_o : out std_logic;
    ped_a3_red_o   : out std_logic;
    ped_a3_green_o : out std_logic;

    -- Debug output for waveform translation
    phase_dbg_o    : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of tlc_core is
  -- Phase durations expressed in clock cycles for cycle-accurate timing
  constant RED_YELLOW_CYCLES_C : natural := RED_YELLOW_DURATION_S_C * CLK_HZ_G;
  constant GREEN_SOLID_CYCLES_C: natural := GREEN_DURATION_S_G * CLK_HZ_G;
  constant YELLOW_CYCLES_C     : natural := YELLOW_DURATION_S_C * CLK_HZ_G;
  constant ALL_RED_CYCLES_C    : natural := ALL_RED_DURATION_S_G * CLK_HZ_G;
  constant HALF_SECOND_CYCLES_C: positive := half_second_cycles(CLK_HZ_G);

  constant MAX_TIMER_CYCLES_C  : natural := max_nat(
    max_nat(RED_YELLOW_CYCLES_C, GREEN_SOLID_CYCLES_C),
    max_nat(YELLOW_CYCLES_C, ALL_RED_CYCLES_C)
  );

  signal phase_s            : tlc_phase_t := PH_ALL_RED_TO_A2;
  signal timer_s            : natural range 0 to MAX_TIMER_CYCLES_C := 0;
  signal half_sec_counter_s : natural range 0 to HALF_SECOND_CYCLES_C - 1 := 0;
  signal flash_step_s       : natural range 0 to 7 := 0;
  signal night_blink_s      : std_logic := '1';

  -- next_* signals
  signal phase_n_s            : tlc_phase_t;
  signal timer_n_s            : natural range 0 to MAX_TIMER_CYCLES_C;
  signal half_sec_counter_n_s : natural range 0 to HALF_SECOND_CYCLES_C - 1;
  signal flash_step_n_s       : natural range 0 to 7;
  signal night_blink_n_s      : std_logic;

  signal night_mode_s   : std_logic;
  -- Delayed night_mode sample used for enter/exit edge detection
  signal night_mode_d_s : std_logic := '0';
  signal night_mode_d_n_s : std_logic;
begin
  -- Combinational night-window evaluation from wall-clock input
  process (all)
  begin
    if rst_n_i = '0' then
      night_mode_s <= '0';
    elsif in_night_window(
      to_integer(hour_i),
      to_integer(minute_i),
      NIGHT_START_H_G,
      NIGHT_START_M_G,
      NIGHT_END_H_G,
      NIGHT_END_M_G
    ) then
      night_mode_s <= '1';
    else
      night_mode_s <= '0';
    end if;
  end process;

  -- Combinational next-state/next-counter logic
  process (all)
  begin
    phase_n_s            <= phase_s;
    timer_n_s            <= timer_s;
    half_sec_counter_n_s <= half_sec_counter_s;
    flash_step_n_s       <= flash_step_s;
    night_blink_n_s      <= night_blink_s;
    night_mode_d_n_s     <= night_mode_s;

    if night_mode_s = '1' then
      -- In night mode only yellow blink timing is advanced
      if night_mode_d_s = '0' then
        half_sec_counter_n_s <= 0;
        night_blink_n_s      <= '1';
      elsif half_sec_counter_s = HALF_SECOND_CYCLES_C - 1 then
        half_sec_counter_n_s <= 0;
        night_blink_n_s      <= not night_blink_s;
      else
        half_sec_counter_n_s <= half_sec_counter_s + 1;
      end if;
    else
      if night_mode_d_s = '1' then
        -- Restart daytime sequence after leaving night mode
        phase_n_s            <= PH_ALL_RED_TO_A2;
        timer_n_s            <= 0;
        half_sec_counter_n_s <= 0;
        flash_step_n_s       <= 0;
        night_blink_n_s      <= '1';
      else
        case phase_s is
          when PH_ALL_RED_TO_A2 =>
              -- ALL_RED_CYCLES_C = 0 means no interlock delay is inserted
            if ALL_RED_CYCLES_C = 0 then
              phase_n_s <= PH_A2_RED_YELLOW;
              timer_n_s <= 0;
            elsif timer_s = ALL_RED_CYCLES_C - 1 then
              phase_n_s <= PH_A2_RED_YELLOW;
              timer_n_s <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_A2_RED_YELLOW =>
            if timer_s = RED_YELLOW_CYCLES_C - 1 then
              phase_n_s <= PH_A2_GREEN_SOLID;
              timer_n_s <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_A2_GREEN_SOLID =>
            if timer_s = GREEN_SOLID_CYCLES_C - 1 then
              phase_n_s            <= PH_A2_GREEN_FLASH;
              timer_n_s            <= 0;
              half_sec_counter_n_s <= 0;
              flash_step_n_s       <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_A2_GREEN_FLASH =>
            -- 4-second termination flash: 8 half-second steps
            if half_sec_counter_s = HALF_SECOND_CYCLES_C - 1 then
              half_sec_counter_n_s <= 0;

              if flash_step_s = 7 then
                phase_n_s      <= PH_A2_YELLOW;
                timer_n_s      <= 0;
                flash_step_n_s <= 0;
              else
                flash_step_n_s <= flash_step_s + 1;
              end if;
            else
              half_sec_counter_n_s <= half_sec_counter_s + 1;
            end if;

          when PH_A2_YELLOW =>
            if timer_s = YELLOW_CYCLES_C - 1 then
              phase_n_s <= PH_ALL_RED_TO_A3;
              timer_n_s <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_ALL_RED_TO_A3 =>
            if ALL_RED_CYCLES_C = 0 then
              phase_n_s <= PH_A3_RED_YELLOW;
              timer_n_s <= 0;
            elsif timer_s = ALL_RED_CYCLES_C - 1 then
              phase_n_s <= PH_A3_RED_YELLOW;
              timer_n_s <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_A3_RED_YELLOW =>
            if timer_s = RED_YELLOW_CYCLES_C - 1 then
              phase_n_s <= PH_A3_GREEN_SOLID;
              timer_n_s <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_A3_GREEN_SOLID =>
            if timer_s = GREEN_SOLID_CYCLES_C - 1 then
              phase_n_s            <= PH_A3_GREEN_FLASH;
              timer_n_s            <= 0;
              half_sec_counter_n_s <= 0;
              flash_step_n_s       <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;

          when PH_A3_GREEN_FLASH =>
            if half_sec_counter_s = HALF_SECOND_CYCLES_C - 1 then
              half_sec_counter_n_s <= 0;

              if flash_step_s = 7 then
                phase_n_s      <= PH_A3_YELLOW;
                timer_n_s      <= 0;
                flash_step_n_s <= 0;
              else
                flash_step_n_s <= flash_step_s + 1;
              end if;
            else
              half_sec_counter_n_s <= half_sec_counter_s + 1;
            end if;

          when PH_A3_YELLOW =>
            if timer_s = YELLOW_CYCLES_C - 1 then
              phase_n_s <= PH_ALL_RED_TO_A2;
              timer_n_s <= 0;
            else
              timer_n_s <= timer_s + 1;
            end if;
        end case;
      end if;
    end if;
  end process;

  -- Register process: commits all next_* values on clk edge
  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        phase_s            <= PH_ALL_RED_TO_A2;
        timer_s            <= 0;
        half_sec_counter_s <= 0;
        flash_step_s       <= 0;
        night_blink_s      <= '1';
        night_mode_d_s     <= '0';
      else
        phase_s            <= phase_n_s;
        timer_s            <= timer_n_s;
        half_sec_counter_s <= half_sec_counter_n_s;
        flash_step_s       <= flash_step_n_s;
        night_blink_s      <= night_blink_n_s;
        night_mode_d_s     <= night_mode_d_n_s;
      end if;
    end if;
  end process;

  -- Output decode process from registered state/counters
  process (all)
    variable flash_on_v : std_logic;
  begin
    -- Safe defaults.
    a2_red_o        <= '1';
    a2_yellow_o     <= '0';
    a2_green_o      <= '0';
    a3_red_o        <= '1';
    a3_yellow_o     <= '0';
    a3_green_o      <= '0';
    ped_a2_red_o    <= '1';
    ped_a2_green_o  <= '0';
    ped_a3_red_o    <= '1';
    ped_a3_green_o  <= '0';

    if night_mode_s = '1' then
      a2_red_o        <= '0';
      a2_green_o      <= '0';
      a2_yellow_o     <= night_blink_s;
      a3_red_o        <= '0';
      a3_green_o      <= '0';
      a3_yellow_o     <= night_blink_s;
      ped_a2_red_o    <= '0';
      ped_a2_green_o  <= '0';
      ped_a3_red_o    <= '0';
      ped_a3_green_o  <= '0';
    else
      if (flash_step_s rem 2) = 0 then
        flash_on_v := '1';
      else
        flash_on_v := '0';
      end if;

      case phase_s is
        when PH_ALL_RED_TO_A2 | PH_ALL_RED_TO_A3 =>
          null;

        when PH_A2_RED_YELLOW =>
          a2_yellow_o <= '1';

        when PH_A2_GREEN_SOLID =>
          a2_red_o       <= '0';
          a2_green_o     <= '1';
          ped_a2_red_o   <= '0';
          ped_a2_green_o <= '1';

        when PH_A2_GREEN_FLASH =>
          a2_red_o       <= '0';
          a2_green_o     <= flash_on_v;
          ped_a2_red_o   <= not flash_on_v;
          ped_a2_green_o <= flash_on_v;

        when PH_A2_YELLOW =>
          a2_red_o    <= '0';
          a2_yellow_o <= '1';

        when PH_A3_RED_YELLOW =>
          a3_yellow_o <= '1';

        when PH_A3_GREEN_SOLID =>
          a3_red_o       <= '0';
          a3_green_o     <= '1';
          ped_a3_red_o   <= '0';
          ped_a3_green_o <= '1';

        when PH_A3_GREEN_FLASH =>
          a3_red_o       <= '0';
          a3_green_o     <= flash_on_v;
          ped_a3_red_o   <= not flash_on_v;
          ped_a3_green_o <= flash_on_v;

        when PH_A3_YELLOW =>
          a3_red_o    <= '0';
          a3_yellow_o <= '1';
      end case;
    end if;
  end process;

  phase_dbg_o <= to_unsigned(tlc_phase_t'pos(phase_s), phase_dbg_o'length);
end architecture;
