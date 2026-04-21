library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package tlc_pkg is
  -- Centralized default clock frequency for task2.
  constant CLK_HZ_C : positive := 100;

  constant RED_YELLOW_DURATION_S_C : positive := 2;
  constant GREEN_FLASH_DURATION_S_C : positive := 4;
  constant YELLOW_DURATION_S_C : positive := 2;

  -- Daytime phase sequence used by tlc_core FSM.
  type tlc_phase_t is (
    PH_ALL_RED_TO_A2,
    PH_A2_RED_YELLOW,
    PH_A2_GREEN_SOLID,
    PH_A2_GREEN_FLASH,
    PH_A2_YELLOW,
    PH_ALL_RED_TO_A3,
    PH_A3_RED_YELLOW,
    PH_A3_GREEN_SOLID,
    PH_A3_GREEN_FLASH,
    PH_A3_YELLOW
  );

  function max_nat(a : natural; b : natural) return natural;
  function counter_width(max_value : natural) return positive;
  -- Converts clock frequency to half-second ticks used by flash logic.
  function half_second_cycles(clk_hz : positive) return positive;

  function in_night_window(
    hour_now     : natural;
    minute_now   : natural;
    start_hour   : natural;
    start_minute : natural;
    end_hour     : natural;
    end_minute   : natural
  ) return boolean;
end package;

package body tlc_pkg is
  function max_nat(a : natural; b : natural) return natural is
  begin
    if a >= b then
      return a;
    end if;
    return b;
  end function;

  function counter_width(max_value : natural) return positive is
    variable width_v : positive := 1;
    variable limit_v : natural := 2;
  begin
    while limit_v <= max_value loop
      width_v := width_v + 1;
      limit_v := limit_v * 2;
    end loop;
    return width_v;
  end function;

  function half_second_cycles(clk_hz : positive) return positive is
  begin
    if clk_hz < 2 then
      -- Keep simulation valid even for tiny clock values.
      return 1;
    end if;
    return clk_hz / 2;
  end function;

  function in_night_window(
    hour_now     : natural;
    minute_now   : natural;
    start_hour   : natural;
    start_minute : natural;
    end_hour     : natural;
    end_minute   : natural
  ) return boolean is
    variable now_total_v   : natural;
    variable start_total_v : natural;
    variable end_total_v   : natural;
  begin
    now_total_v   := (hour_now * 60) + minute_now;
    start_total_v := (start_hour * 60) + start_minute;
    end_total_v   := (end_hour * 60) + end_minute;

    -- Inclusive start, exclusive end semantics with midnight wrap support.
    if start_total_v < end_total_v then
      return (now_total_v >= start_total_v) and (now_total_v < end_total_v);
    elsif start_total_v > end_total_v then
      return (now_total_v >= start_total_v) or (now_total_v < end_total_v);
    else
      return true;
    end if;
  end function;
end package body;
