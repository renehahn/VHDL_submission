library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tlc_pkg.all;

entity tlc_top is
  generic (
    CLK_HZ_G             : positive := CLK_HZ_C;
    GREEN_DURATION_S_G   : positive := 30;
    ALL_RED_DURATION_S_G : natural := 1;
    NIGHT_START_H_G      : natural range 0 to 23 := 22;
    NIGHT_START_M_G      : natural range 0 to 59 := 0;
    NIGHT_END_H_G        : natural range 0 to 23 := 5;
    NIGHT_END_M_G        : natural range 0 to 59 := 0;
    INIT_HOUR_G          : natural range 0 to 23 := 0;
    INIT_MINUTE_G        : natural range 0 to 59 := 0;
    INIT_SECOND_G        : natural range 0 to 59 := 0
  );
  port (
    clk_i   : in  std_logic;
    rst_n_i : in  std_logic;

    -- A2: vertical vehicle group
    a2_red_o    : out std_logic;
    a2_yellow_o : out std_logic;
    a2_green_o  : out std_logic;

    -- A3: horizontal vehicle group
    a3_red_o    : out std_logic;
    a3_yellow_o : out std_logic;
    a3_green_o  : out std_logic;

    -- F2/F3: pedestrian crossings parallel to A2
    f2_red_o    : out std_logic;
    f2_green_o  : out std_logic;
    f3_red_o    : out std_logic;
    f3_green_o  : out std_logic;

    -- F4/F5: pedestrian crossings parallel to A3
    f4_red_o    : out std_logic;
    f4_green_o  : out std_logic;
    f5_red_o    : out std_logic;
    f5_green_o  : out std_logic;

    -- Debug phase index for GTKWave state translation
    phase_dbg_o : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of tlc_top is
  -- Time-of-day bus from daytime_clock to tlc_core
  signal hour_s   : unsigned(4 downto 0) := (others => '0');
  signal minute_s : unsigned(5 downto 0) := (others => '0');
  -- Kept for observability and possible future time-based extensions, but not currently used by tlc_core
  signal second_s : unsigned(5 downto 0) := (others => '0');

  signal ped_a2_red_s   : std_logic;
  signal ped_a2_green_s : std_logic;
  signal ped_a3_red_s   : std_logic;
  signal ped_a3_green_s : std_logic;
begin
  -- Dedicated time generator used only for night-mode activation logic
  u_clock : entity work.daytime_clock(rtl)
    generic map (
      CLK_HZ_G      => CLK_HZ_G,
      INIT_HOUR_G   => INIT_HOUR_G,
      INIT_MINUTE_G => INIT_MINUTE_G,
      INIT_SECOND_G => INIT_SECOND_G
    )
    port map (
      clk_i    => clk_i,
      rst_n_i  => rst_n_i,
      hour_o   => hour_s,
      minute_o => minute_s,
      second_o => second_s
    );

  -- Main traffic controller core with configurable phase durations
  u_core : entity work.tlc_core(rtl)
    generic map (
      CLK_HZ_G             => CLK_HZ_G,
      GREEN_DURATION_S_G   => GREEN_DURATION_S_G,
      ALL_RED_DURATION_S_G => ALL_RED_DURATION_S_G,
      NIGHT_START_H_G      => NIGHT_START_H_G,
      NIGHT_START_M_G      => NIGHT_START_M_G,
      NIGHT_END_H_G        => NIGHT_END_H_G,
      NIGHT_END_M_G        => NIGHT_END_M_G
    )
    port map (
      clk_i           => clk_i,
      rst_n_i         => rst_n_i,
      hour_i          => hour_s,
      minute_i        => minute_s,
      a2_red_o        => a2_red_o,
      a2_yellow_o     => a2_yellow_o,
      a2_green_o      => a2_green_o,
      a3_red_o        => a3_red_o,
      a3_yellow_o     => a3_yellow_o,
      a3_green_o      => a3_green_o,
      ped_a2_red_o    => ped_a2_red_s,
      ped_a2_green_o  => ped_a2_green_s,
      ped_a3_red_o    => ped_a3_red_s,
      ped_a3_green_o  => ped_a3_green_s,
      phase_dbg_o     => phase_dbg_o
    );

  -- Each pedestrian pair shares the same directional signal group
  f2_red_o   <= ped_a2_red_s;
  f2_green_o <= ped_a2_green_s;
  f3_red_o   <= ped_a2_red_s;
  f3_green_o <= ped_a2_green_s;

  f4_red_o   <= ped_a3_red_s;
  f4_green_o <= ped_a3_green_s;
  f5_red_o   <= ped_a3_red_s;
  f5_green_o <= ped_a3_green_s;
end architecture;
