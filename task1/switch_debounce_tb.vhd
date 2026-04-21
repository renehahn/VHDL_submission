library ieee;
use ieee.std_logic_1164.all;

entity switch_debounce_tb is
end entity switch_debounce_tb;

architecture tb of switch_debounce_tb is
    constant CLK_PERIOD_C      : time := 10 ns;
    constant DEBOUNCE_CYCLES_C : positive := 5;
    constant SYNC_LATENCY_C    : natural := 2;

    signal clk_s          : std_logic := '0';
    signal rst_n_s        : std_logic := '0';
    signal switch_raw_s   : std_logic := '0';
    signal switch_clean_s : std_logic;
    signal switch_clean_d_s: std_logic := '0';
    signal toggle_count_s : natural := 0;

    procedure wait_clk_cycles(
        signal clk : in std_logic;
        constant cycles : in natural
    ) is
    begin
        for i in 1 to cycles loop
            wait until rising_edge(clk);
        end loop;
    end procedure;
begin
    -- Free-running simulation clock.
    clk_s <= not clk_s after CLK_PERIOD_C / 2;

    dut_i : entity work.switch_debounce(rtl)
        generic map (
            DEBOUNCE_CYCLES_G => DEBOUNCE_CYCLES_C
        )
        port map (
            clk_i          => clk_s,
            rst_n_i        => rst_n_s,
            switch_raw_i   => switch_raw_s,
            switch_clean_o => switch_clean_s
        );

    count_output_edges_p : process (clk_s)
    begin
        if rising_edge(clk_s) then
            if rst_n_s = '0' then
                switch_clean_d_s <= '0';
                toggle_count_s <= 0;
            else
                -- Count clean output transitions as a compact correctness metric.
                if switch_clean_s /= switch_clean_d_s then
                    toggle_count_s <= toggle_count_s + 1;
                end if;
                switch_clean_d_s <= switch_clean_s;
            end if;
        end if;
    end process;

    stim_p : process
    begin
        rst_n_s <= '0';
        switch_raw_s <= '0';
        wait_clk_cycles(clk_s, 4);
        rst_n_s <= '1';
        wait_clk_cycles(clk_s, 2);

        assert switch_clean_s = '0'
            report "Output must be low after reset"
            severity failure;

        -- Press with bounce: input chatters but output must stay low.
        switch_raw_s <= '1'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '0'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '1'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '0'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '1';

        -- Synchronizer plus registered counter update can delay the visible edge.
        wait_clk_cycles(clk_s, DEBOUNCE_CYCLES_C + SYNC_LATENCY_C);
        assert switch_clean_s = '0'
            report "Output changed too early during press debounce"
            severity failure;

        wait_clk_cycles(clk_s, 1);
        assert switch_clean_s = '1'
            report "Output did not go high after stable press"
            severity failure;

        wait_clk_cycles(clk_s, 3);

        -- Release with bounce: input chatters but output must stay high.
        switch_raw_s <= '0'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '1'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '0'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '1'; wait_clk_cycles(clk_s, 1);
        switch_raw_s <= '0';

        wait_clk_cycles(clk_s, DEBOUNCE_CYCLES_C + SYNC_LATENCY_C);
        assert switch_clean_s = '1'
            report "Output changed too early during release debounce"
            severity failure;

        wait_clk_cycles(clk_s, 1);
        assert switch_clean_s = '0'
            report "Output did not go low after stable release"
            severity failure;

        wait_clk_cycles(clk_s, 2);
        -- Exactly one press edge and one release edge must pass debounce.
        assert toggle_count_s = 2
            report "Debounced output must toggle exactly twice"
            severity failure;

        report "switch_debounce_tb passed" severity note;
        wait;
    end process;
end architecture tb;
