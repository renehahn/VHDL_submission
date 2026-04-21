library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity switch_debounce is
    generic (
        DEBOUNCE_CYCLES_G : positive := 50000
    );
    port (
        clk_i          : in  std_logic;
        rst_n_i        : in  std_logic;
        switch_raw_i   : in  std_logic;
        switch_clean_o : out std_logic
    );
end entity switch_debounce;

architecture rtl of switch_debounce is
    -- Two-stage synchronizer + debounced stable output state
    signal sync_ff1_s      : std_logic := '0';
    signal sync_ff2_s      : std_logic := '0';
    signal stable_state_s  : std_logic := '0';
    signal debounce_cnt_s  : natural range 0 to DEBOUNCE_CYCLES_G := 0;
begin
    switch_clean_o <= stable_state_s;

    process (clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_n_i = '0' then
                sync_ff1_s     <= '0';
                sync_ff2_s     <= '0';
                stable_state_s <= '0';
                debounce_cnt_s <= 0;
            else
                -- Bring asynchronous switch input into clk_i domain
                sync_ff1_s <= switch_raw_i;
                sync_ff2_s <= sync_ff1_s;

                -- Count only while sampled input differs from current output
                if sync_ff2_s = stable_state_s then
                    debounce_cnt_s <= 0;
                elsif debounce_cnt_s = DEBOUNCE_CYCLES_G - 1 then
                    stable_state_s <= sync_ff2_s;
                    debounce_cnt_s <= 0;
                else
                    debounce_cnt_s <= debounce_cnt_s + 1;
                end if;
            end if;
        end if;
    end process;
end architecture rtl;
