--------------------------------------------------------------------------------
-- Company: University of Arkansas (NCREPT)
-- Engineer: Chris Farnell
-- 
-- Create Date: 21Apr2026
-- Design Name: PI_Buck
-- Module Name: PI_Buck - Behavioral
-- Project Name: Bus Interface Example
-- Target Devices: LCMXO2-7000HC-4FG484C (UCB v1.3a)
-- Tool versions: Lattice Diamond_x64 Build 3.10.2.115.1
--------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
--use IEEE.STD_LOGIC_UNSIGNED.ALL;
use ieee.numeric_std.all;

library work;
use work.Bus_Interface_Common.all;

entity PI_Buck is
    Port ( 
        clk     : in  STD_LOGIC;
        rst     : in  STD_LOGIC;
        Data    : INOUT std_logic_vector(15 downto 0);
        Addr    : OUT std_logic_vector(15 downto 0);
        Xrqst   : OUT std_logic;
        XDat    : IN  std_logic;
        YDat    : OUT std_logic;
        BusRqst : OUT std_logic;
        BusCtrl : IN  std_logic
    );
end PI_Buck;

architecture Behavioral of PI_Buck is

    type state_type is (S0, S1, S2, S3, S4, S5, S6, S7, S8, S9, S10, S11, S12, S13, S14, S15, S16, S17);
    signal CS_Bus, NS_Bus : state_type;

    component Std_Counter is
        generic ( Width : integer);
        port (
            INC, rst, clk : in std_logic;
            Count : out STD_LOGIC_VECTOR(Width-1 downto 0)
        );
    end component;

--declare Bus Interface
    component Bus_Int
    port (
        clk : IN std_logic;
		rst : IN std_logic;
        DataIn   : IN std_logic_vector(15 downto 0);
        DataOut  : OUT std_logic_vector(15 downto 0);
        AddrIn   : IN std_logic_vector(15 downto 0);
        WE : IN std_logic;
		RE  : IN std_logic;
        Busy     : OUT std_logic;
        Data     : INOUT std_logic_vector(15 downto 0);
        Addr     : OUT std_logic_vector(15 downto 0);
        Xrqst    : OUT std_logic;
        XDat     : IN std_logic;
        YDat     : OUT std_logic;
        BusRqst  : OUT std_logic;
        BusCtrl  : IN std_logic
    );
    end component;

--Constants
--Max Command Values
    constant Cmd_Max : std_logic_vector(15 downto 0):= X"0F00"; --Changed from "0F00" to "0500" 
    constant Cmd_Min : std_logic_vector(15 downto 0):= X"0000";
-- PI Shift Values
    constant P_Shift : integer:= 1;
    constant I_Shift : integer:= 1;

--Declare Signals for Bus Interface
    signal Bus_Intl_WE, Bus_Intl_RE, Bus_Intl_Busy: STD_LOGIC:= '0';
    signal Bus_Intl_DataIn, Bus_Intl_DataOut, Bus_Intl_AddrIn: STD_LOGIC_VECTOR(15 downto 0):= (others => '0');
    signal Bus_Cnt_rst, Bus_Cnt_INC: STD_LOGIC:= '0';
    signal Bus_Cnt_Out: STD_LOGIC_VECTOR(15 downto 0):= (others => '0');
	signal Delay_Cnt_rst, Delay_Cnt_INC: STD_LOGIC:= '0';
    signal Delay_Cnt_Out: STD_LOGIC_VECTOR(15 downto 0):= (others => '0');
--Signals for Registers
    signal Cmd_In, Cmd_In_reg_o: std_logic_vector(15 downto 0):= (others => '0');
    signal Mea_In, Mea_In_reg_o: std_logic_vector(15 downto 0):= (others => '0');
    signal Cmd_Out, Cmd_Temp: std_logic_vector(15 downto 0):= (others => '0');
    signal LD_Cmd_In, LD_Mea_In, LD_Cmd_Out: std_logic:='0';

--Signals for Internal PI Variables
    signal Err, Err_reg_o: signed(31 downto 0):= (others => '0');
	signal Err_S_Temp, Err_S_reg_o: std_logic:='0';
	signal Acc_S_Temp, Acc_S_reg_o: std_logic:='0';
	signal P_Temp, P_reg_o: signed(31 downto 0) := (others => '0');
	signal Acc_Temp, Acc_reg_o: signed(31 downto 0) := (others => '0');
	signal I_Temp, I_reg_o: signed(31 downto 0) := (others => '0');
	signal LD_Err, LD_Err_S, LD_P, LD_Acc, LD_Acc_S, LD_I: std_logic:= '0';
	
	signal Acc_Temp_17b, Acc_Temp_17b_reg_o : signed(31 downto 0) := (others => '0');
    signal LD_Acc_Temp_17b : std_logic := '0';

    signal Cmd_Temp_17b, Cmd_Temp_17b_reg_o : signed(31 downto 0) := (others => '0');
    signal LD_Cmd_Temp_17b : std_logic := '0';

    signal Cmd_Temp_s, Cmd_Out_s : std_logic := '0';
    signal LD_Cmd_Temp_s : std_logic := '0';



begin
 --Instantiate Bus_Cnt
    Bus_Cnt: Std_Counter
        generic map ( Width => 16 )
        port map (
            INC => Bus_Cnt_INC,
            rst => Bus_Cnt_rst,
            clk => clk,
            Count => Bus_Cnt_Out
        );

--Instantiate Delay_Cnt

	Delay_Cnt: Std_Counter
        generic map ( Width => 16)
        port map (
            INC => Delay_Cnt_INC,
            rst => Delay_Cnt_rst,
            clk => clk,
            Count => Delay_Cnt_Out
        );

    Bus_Int1: Bus_Int PORT MAP(
        clk => clk, rst => rst,
        DataIn => Bus_Intl_DataIn,
        DataOut => Bus_Intl_DataOut,
        AddrIn => Bus_Intl_AddrIn,
        WE => Bus_Intl_WE,
        RE => Bus_Intl_RE,
        Busy => Bus_Intl_Busy,
        Data => Data,
        Addr => Addr,
        Xrqst => Xrqst,
        XDat => XDat,
        YDat => YDat,
        BusRqst => BusRqst,
        BusCtrl => BusCtrl
    );


----Registers
Reg_Proc: process
begin
    wait until clk'event and clk = '1';
    if (rst = '0') then
        Cmd_In_reg_o        <= (others => '0');
        Mea_In_reg_o        <= (others => '0');
        Cmd_Out             <= (others => '0');
        Cmd_Out_s           <= '0';
        Err_reg_o           <= (others => '0');
        P_reg_o             <= (others => '0');
        Acc_reg_o           <= (others => '0');
        I_reg_o             <= (others => '0');
        Err_S_reg_o         <= '0';
        Acc_S_reg_o         <= '0';
        Acc_Temp_17b_reg_o  <= (others => '0');
        Cmd_Temp_17b_reg_o  <= (others => '0');

    else
        if (LD_Cmd_In = '1') then Cmd_In_reg_o <= Bus_Intl_DataOut; end if;
        if (LD_Mea_In = '1') then Mea_In_reg_o <= Bus_Intl_DataOut; end if;
        if (LD_Cmd_Out = '1') then Cmd_Out <= Cmd_Temp; end if;
        if (LD_Cmd_Temp_s = '1') then Cmd_Out_s <= Cmd_Temp_s; end if;
        if (LD_Err = '1') then Err_reg_o <= Err; end if;
        if (LD_P = '1') then P_reg_o <= P_Temp; end if;
        if (LD_Acc = '1') then Acc_reg_o <= Acc_Temp; end if;
        if (LD_I = '1') then I_reg_o <= I_Temp; end if;
        if (LD_Err_S = '1') then Err_S_reg_o <= Err_S_Temp; end if;
        if (LD_Acc_S = '1') then Acc_S_reg_o <= Acc_S_Temp; end if;
        if (LD_Acc_Temp_17b = '1') then Acc_Temp_17b_reg_o <= Acc_Temp_17b; end if;
        if (LD_Cmd_Temp_17b = '1') then Cmd_Temp_17b_reg_o <= Cmd_Temp_17b; end if;
    end if;
end process;

----End Registers


----Next State Logic for Bus Interface
NSL_Bus: process(
    CS_Bus,
    Bus_Cnt_Out,
    Bus_Intl_Busy,
    Delay_Cnt_Out,
    Cmd_In_reg_o,
    Mea_In_reg_o,
    Err_reg_o,
    Err_S_reg_o,
    Acc_S_reg_o,
    Acc_Temp_17b_reg_o,
    Cmd_Temp_17b_reg_o,
    Acc_reg_o,
    P_reg_o,
    I_reg_o
)
begin

    ----Default States to remove latches
    NS_Bus           <= S0;
    Bus_Intl_AddrIn  <= (others => '0');
    Bus_Intl_RE      <= '0';
    Bus_Intl_DataIn  <= (others => '0');
    Bus_Intl_WE      <= '0';
    Bus_Cnt_rst      <= '1';
    Bus_Cnt_INC      <= '0';
    Delay_Cnt_INC    <= '0';
    Delay_Cnt_rst    <= '1';

    --PI Ctrl Specific
    LD_Cmd_In <= '0';
    LD_Mea_In <= '0';
    LD_Cmd_Out <= '0';
    LD_Err <= '0';
    LD_P <= '0';
    LD_Acc <= '0';
    LD_I <= '0';
    Cmd_Temp <= (others => '0');
    Err <= (others => '0');
    Err_S_Temp <= '0';
    Acc_S_Temp <= '0';
    LD_Err_S <= '0';
    LD_Acc_S <= '0';
    Acc_Temp_17b <= (others => '0');
    LD_Acc_Temp_17b <= '0';
    Cmd_Temp_17b <= (others => '0');
    LD_Cmd_Temp_17b <= '0';
    Acc_Temp <= (others => '0');
    P_Temp <= (others => '0');
    I_Temp <= (others => '0');
    Cmd_Temp_s <= '0';
    LD_Cmd_Temp_s <= '0';

    
    case CS_Bus is

        when S0 =>
            Bus_Cnt_rst <= '0';        -- Reset Bus Counter
            Delay_Cnt_rst <= '0';      -- Reset Delay Counter
            NS_Bus <= S1;

        when S1 =>
            --Initial Delay count for sync (2048 +40)
            --if (Delay_Cnt_Out < X"0800") then
			  if (Delay_Cnt_Out < X"0800") then
                NS_Bus <= S1;
            else
                NS_Bus <= S2;
            end if;
            Delay_Cnt_INC <= '1';

        when S2 =>
            --Wait (2^12-34) clk cycles for 1x per fs (4062)x1
            if (Bus_Cnt_Out < X"0FDE") then
                NS_Bus <= S2;
            else
                NS_Bus <= S3;
            end if;
            Bus_Cnt_INC <= '1';

        --Read Command Data from Bus
        when S3 =>
            if (Bus_Intl_Busy = '1') then
                NS_Bus <= S3;
            else
                NS_Bus <= S4;
            end if;
            Bus_Cnt_rst <= '0';    -- Reset Bus Counter

        when S4 =>
            Bus_Intl_AddrIn <= Addr_ADC1;
            Bus_Intl_RE <= '1';
            NS_Bus <= S5;
            --Read Data from ADC1 Register (V_Buck); Load M

        when S5 =>
            if (Bus_Intl_Busy = '1') then
                 NS_Bus <= S5;
            else
                 LD_Mea_In <= '1';
                 NS_Bus <= S6;
            end if;

    when S6 =>
        Bus_Intl_AddrIn <= Addr_Buck_SP;   -- Read Data from Buck Setpoint; Command Data
        Bus_Intl_RE <= '1';
        NS_Bus <= S7;

    when S7 =>
        if (Bus_Intl_Busy = '1') then
            NS_Bus <= S7;
        else
            LD_Cmd_In <= '1';
            NS_Bus <= S8;
        end if;

   
------ PI Calculations
    

    when S8 => -- Calculate Error and store for later use
        Err <= resize((signed(Cmd_In_reg_o) - signed(Mea_In_reg_o)), 32);
        LD_Err <= '1';
        NS_Bus <= S9;

    when S9 => -- Implement Ki and Kp with shifts
        -- Divide by 256 for the Integral Term
        I_Temp <= shift_right(Err_reg_o, 14);

        -- Divide by 16 for the Proportional Term
        -- P_Temp <= shift_right(Err_reg_0, 1);
        --P_Temp <= Err_reg_o; Making this change to see if it works
		P_Temp <= shift_right(Err_reg_o, 10);  -- Kp = 1/1024

        LD_I <= '1';
        LD_P <= '1';
        NS_Bus <= S10;

    when S10 => -- Accumulator / Integrator
        Acc_Temp_17b <= Acc_reg_o + I_reg_o;
        LD_Acc_Temp_17b <= '1';
        NS_Bus <= S11;

    when S11 => -- Translate Accumulator to 16 bit (saturation)
        if (Acc_Temp_17b_reg_o > 65535) then
            Acc_Temp <= X"0000FFFF";
        elsif (Acc_Temp_17b_reg_o < 0) then
            Acc_Temp <= X"00000000";
        else
            Acc_Temp <= Acc_Temp_17b_reg_o;
        end if;

        LD_Acc <= '1';
        NS_Bus <= S12;

    when S12 =>
        Cmd_Temp_17b <= Acc_reg_o + P_reg_o;
        LD_Cmd_Temp_17b <= '1';
        NS_Bus <= S13;

    when S13 =>
        if (Cmd_Temp_17b_reg_o > signed(Cmd_Max)) then
            Cmd_Temp <= Cmd_Max(15 downto 0);
        elsif (Cmd_Temp_17b_reg_o < signed(Cmd_Min)) then
            Cmd_Temp <= (others => '0');
        else
            Cmd_Temp <= std_logic_vector(Cmd_Temp_17b_reg_o(15 downto 0));
        end if;

        LD_Cmd_Out <= '1';
        NS_Bus <= S14;


    -- Write Command to Bus for Buck Converter

    when S14 => -- Wait until Bus Interface is available
        if (Bus_Intl_Busy = '1') then
            NS_Bus <= S14;
        else
            NS_Bus <= S15;
        end if;

    when S15 =>
        Bus_Intl_AddrIn <= Addr_Buck_DC; --Write Data to PWM DC
        Bus_Intl_DataIn <= Cmd_Out; --Set Data to write to Bus
        Bus_Intl_WE <= '1';
        NS_Bus <= S16;

    when S16 =>
        if (Bus_Intl_Busy = '1') then
            NS_Bus <= S16;
        else
            NS_Bus <= S2;
        end if;

    when others =>
        NS_Bus <= S0;

end case;
end process;

--State Sync
sync_States: process
begin
     wait until clk'event and clk = '1';
	 if (rst = '0') then 
	     CS_Bus <= S0;
	 else 
	     CS_Bus <= NS_Bus;
	 end if;
end process;
--End State Sync

end Behavioral;