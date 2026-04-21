library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tlc_pkg.all;

entity tlc_top_tb is
end entity;

architecture tb of tlc_top_tb is
  constant CLK_HZ_C           : positive := 2;
  constant GREEN_DURATION_S_C : positive := 3;
  constant ALL_RED_DURATION_S_C : natural := 1;
  constant CLK_PERIOD_C       : time := 20 ns;
  constant PH_A2_GREEN_FLASH_CODE_C : unsigned(3 downto 0) :=
    to_unsigned(tlc_phase_t'pos(PH_A2_GREEN_FLASH), 4);

  signal clk_s   : std_logic := '0';
  signal rst_n_s : std_logic := '0';

  signal a2_red_s    : std_logic;
  signal a2_yellow_s : std_logic;
  signal a2_green_s  : std_logic;
  signal a3_red_s    : std_logic;
  signal a3_yellow_s : std_logic;
  signal a3_green_s  : std_logic;

  signal f2_red_s    : std_logic;
  signal f2_green_s  : std_logic;
  signal f3_red_s    : std_logic;
  signal f3_green_s  : std_logic;
  signal f4_red_s    : std_logic;
  signal f4_green_s  : std_logic;
  signal f5_red_s    : std_logic;
  signal f5_green_s  : std_logic;
  signal phase_dbg_s : unsigned(3 downto 0);
begin
  -- Fast simulation clock to keep regression runtime short
  clk_s <= not clk_s after CLK_PERIOD_C / 2;

  dut : entity work.tlc_top(rtl)
    generic map (
      CLK_HZ_G             => CLK_HZ_C,
      GREEN_DURATION_S_G   => GREEN_DURATION_S_C,
      ALL_RED_DURATION_S_G => ALL_RED_DURATION_S_C,
      NIGHT_START_H_G      => 23,
      NIGHT_START_M_G      => 59,
      NIGHT_END_H_G        => 0,
      NIGHT_END_M_G        => 0,
      INIT_HOUR_G          => 23,
      INIT_MINUTE_G        => 58,
      INIT_SECOND_G        => 30
    )
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      a2_red_o    => a2_red_s,
      a2_yellow_o => a2_yellow_s,
      a2_green_o  => a2_green_s,
      a3_red_o    => a3_red_s,
      a3_yellow_o => a3_yellow_s,
      a3_green_o  => a3_green_s,
      f2_red_o    => f2_red_s,
      f2_green_o  => f2_green_s,
      f3_red_o    => f3_red_s,
      f3_green_o  => f3_green_s,
      f4_red_o    => f4_red_s,
      f4_green_o  => f4_green_s,
      f5_red_o    => f5_red_s,
      f5_green_o  => f5_green_s,
      phase_dbg_o => phase_dbg_s
    );

  safety_checks_p : process (clk_s)
  begin
    if rising_edge(clk_s) then
      if rst_n_s = '1' then
        -- Never allow simultaneous green for both vehicle directions
        assert not (a2_green_s = '1' and a3_green_s = '1')
          report "Safety violation: A2 and A3 green at the same time"
          severity failure;

        assert f2_red_s = f3_red_s and f2_green_s = f3_green_s
          report "F2 and F3 must remain identical"
          severity failure;

        assert f4_red_s = f5_red_s and f4_green_s = f5_green_s
          report "F4 and F5 must remain identical"
          severity failure;
      end if;
    end if;
  end process;

  stim_p : process
    procedure wait_clk_cycles(cycles : natural) is
    begin
      for i in 1 to cycles loop
        wait until rising_edge(clk_s);
      end loop;
      -- Allow delta-cycle updates before evaluating assertions
      wait for 1 ps;
    end procedure;

    variable high_count_v   : natural := 0;
    variable entered_night_v: boolean := false;
    variable left_night_v   : boolean := false;
    variable seen_a2_green_v: boolean := false;
    variable seen_a2_yellow_v: boolean := false;
    variable seen_flash_phase_v: boolean := false;
    variable prev_yellow_v  : std_logic;
    variable prev_green_v   : std_logic;
    variable toggle_count_v : natural := 0;
  begin
    -- 1) Start-up and first directional cycle checks
    rst_n_s <= '0';
    wait_clk_cycles(3);
    rst_n_s <= '1';

    -- ALL_RED (1 s) -> A2 red+yellow (2 s) -> A2 green (3 s)
    wait_clk_cycles(2);
    assert a2_red_s = '1' and a2_yellow_s = '1' and a2_green_s = '0'
      report "Expected A2 red+yellow phase"
      severity failure;

    wait_clk_cycles(4);
    assert a2_green_s = '1' and a2_red_s = '0' and a2_yellow_s = '0'
      report "Expected A2 solid green phase"
      severity failure;
    assert f2_green_s = '1' and f2_red_s = '0'
      report "Pedestrian F2/F3 must follow A2 green"
      severity failure;

    -- 2) Flashing-green termination pattern checks
    -- Wait until the A2 flashing phase is active
    seen_flash_phase_v := false;
    for i in 1 to 12 loop
      wait until rising_edge(clk_s);
      wait for 1 ps;
      if phase_dbg_s = PH_A2_GREEN_FLASH_CODE_C then
        seen_flash_phase_v := true;
        exit;
      end if;
    end loop;
    assert seen_flash_phase_v
      report "A2 flashing phase was not reached in expected time"
      severity failure;

    -- During 4 s flash at 2 Hz clock: 8 half-second samples, alternating level
    high_count_v := 0;
    toggle_count_v := 0;
    prev_green_v := a2_green_s;
    if prev_green_v = '1' then
      high_count_v := 1;
    end if;

    for i in 2 to 8 loop
      wait until rising_edge(clk_s);
      wait for 1 ps;
      if a2_green_s = '1' then
        high_count_v := high_count_v + 1;
      end if;
      if a2_green_s /= prev_green_v then
        toggle_count_v := toggle_count_v + 1;
      end if;
      prev_green_v := a2_green_s;
    end loop;
    assert high_count_v = 4
      report "A2 flashing green must produce 4 ON samples across 8 half-second samples"
      severity failure;
    assert toggle_count_v = 7
      report "A2 flashing green must alternate regularly"
      severity failure;

    seen_a2_yellow_v := false;
    for i in 1 to 3 loop
      wait until rising_edge(clk_s);
      wait for 1 ps;
      if a2_yellow_s = '1' and a2_green_s = '0' then
        seen_a2_yellow_v := true;
        exit;
      end if;
    end loop;
    assert seen_a2_yellow_v
      report "Expected A2 yellow phase after flashing"
      severity failure;

    -- 3) Cross-direction transfer to A3 via all-red interlock
    wait_clk_cycles(4);
    assert a2_red_s = '1' and a3_red_s = '1' and a2_green_s = '0' and a3_green_s = '0'
      report "Expected all-red transition phase"
      severity failure;

    wait_clk_cycles(2);
    assert a3_red_s = '1' and a3_yellow_s = '1' and a3_green_s = '0'
      report "Expected A3 red+yellow phase"
      severity failure;

    -- 4) Night mode entry/exit behavior checks
    -- Wait until night mode (23:59) is reached
    for i in 1 to 120 loop
      wait until rising_edge(clk_s);
      wait for 1 ps;
      if a2_red_s = '0' and a2_green_s = '0' and a3_red_s = '0' and a3_green_s = '0' and
         f2_red_s = '0' and f2_green_s = '0' and f4_red_s = '0' and f4_green_s = '0' then
        entered_night_v := true;
        exit;
      end if;
    end loop;

    assert entered_night_v
      report "Night mode was not entered in expected time"
      severity failure;

    prev_yellow_v := a2_yellow_s;
    wait_clk_cycles(2);
    assert a2_yellow_s /= prev_yellow_v
      report "Night mode yellow must blink"
      severity failure;

    -- Night mode lasts until 00:00, then controller returns to daytime sequence
    wait_clk_cycles(130);
    for i in 1 to 12 loop
      wait until rising_edge(clk_s);
      wait for 1 ps;
      if f2_red_s = '1' or f4_red_s = '1' then
        left_night_v := true;
        exit;
      end if;
    end loop;

    assert left_night_v
      report "Controller did not leave night mode"
      severity failure;

    for i in 1 to 24 loop
      wait until rising_edge(clk_s);
      wait for 1 ps;
      if a2_green_s = '1' then
        seen_a2_green_v := true;
        exit;
      end if;
    end loop;

    assert seen_a2_green_v
      report "Daytime sequence did not resume correctly after night mode"
      severity failure;

    report "tlc_top_tb passed" severity note;
    wait;
  end process;
end architecture;
