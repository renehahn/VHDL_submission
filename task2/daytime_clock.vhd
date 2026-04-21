library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.tlc_pkg.all;

entity daytime_clock is
  generic (
    CLK_HZ_G      : positive := CLK_HZ_C;
    INIT_HOUR_G   : natural range 0 to 23 := 0;
    INIT_MINUTE_G : natural range 0 to 59 := 0;
    INIT_SECOND_G : natural range 0 to 59 := 0
  );
  port (
    clk_i    : in  std_logic;
    rst_n_i  : in  std_logic;
    hour_o   : out unsigned(4 downto 0);
    minute_o : out unsigned(5 downto 0);
    second_o : out unsigned(5 downto 0)
  );
end entity;

architecture rtl of daytime_clock is
  -- cycle_count_s generates a 1-second enable from clk_i.
  signal cycle_count_s : natural range 0 to CLK_HZ_G - 1 := 0;
  signal hour_s        : natural range 0 to 23 := INIT_HOUR_G;
  signal minute_s      : natural range 0 to 59 := INIT_MINUTE_G;
  signal second_s      : natural range 0 to 59 := INIT_SECOND_G;
begin
  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        cycle_count_s <= 0;
        hour_s        <= INIT_HOUR_G;
        minute_s      <= INIT_MINUTE_G;
        second_s      <= INIT_SECOND_G;
      elsif cycle_count_s = CLK_HZ_G - 1 then
        cycle_count_s <= 0;

        -- Cascaded rollover: seconds -> minutes -> hours.
        if second_s = 59 then
          second_s <= 0;

          if minute_s = 59 then
            minute_s <= 0;

            if hour_s = 23 then
              hour_s <= 0;
            else
              hour_s <= hour_s + 1;
            end if;
          else
            minute_s <= minute_s + 1;
          end if;
        else
          second_s <= second_s + 1;
        end if;
      else
        cycle_count_s <= cycle_count_s + 1;
      end if;
    end if;
  end process;

  hour_o   <= to_unsigned(hour_s, hour_o'length);
  minute_o <= to_unsigned(minute_s, minute_o'length);
  second_o <= to_unsigned(second_s, second_o'length);
end architecture;
