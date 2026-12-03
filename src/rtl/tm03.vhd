-- RH11 Massbus controller with a TM03 formatter and one TE16 drive (TU16
-- compatible), as used by the 2.11BSD/V7 "ht" and RSX/RT-11 "MM" drivers.
-- The register model follows SIMH pdp11_rh.c and pdp11_tu.c.
--
-- The SD slot holds a SIMH .tap image: each record is a 32 bit little
-- endian length, the data padded to an even length and the length again.
-- A length of 0 is a tape mark, ffffffff end of medium and fffffffe / fffeffff
-- are erase gaps. Records with bit 31 set are read but flag a CRC error.
--
-- Supported functions: nop, unload/rewind, drive clear, read-in preset,
-- erase, write tape mark, space forward/reverse, write and read forward.
-- Write check and read reverse are rejected with ILF. Writes go into the
-- existing image; the image does not grow.

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.sd_bus_pkg.all;

entity tm03 is
   port(
      base_addr : in std_logic_vector(17 downto 0);

      br : out std_logic;
      bg : in std_logic;
      ivec : in std_logic_vector(8 downto 0);
      int_vector : out std_logic_vector(8 downto 0);

      npr : out std_logic;
      npg : in std_logic;

      bus_addr_match : out std_logic;
      bus_addr : in std_logic_vector(17 downto 0);
      bus_dati : out std_logic_vector(15 downto 0);
      bus_dato : in std_logic_vector(15 downto 0);
      bus_control_dati : in std_logic;
      bus_control_dato : in std_logic;
      bus_control_datob : in std_logic;

      bus_master_addr : out std_logic_vector(17 downto 0);
      bus_master_dati : in std_logic_vector(15 downto 0);
      bus_master_dato : out std_logic_vector(15 downto 0);
      bus_master_control_dati : out std_logic;
      bus_master_control_dato : out std_logic;
      bus_master_nxm : in std_logic;

      sdcard_req : out sd_req_t;
      sdcard_rsp : in sd_rsp_t;
      sdcard_clk : in std_logic;
      sdcard_debug : out std_logic_vector(3 downto 0);

      have_tm : in integer range 0 to 1;
      reset : in std_logic;
      nclk : in std_logic;
      clk : in std_logic
   );
end tm03;

architecture implementation of tm03 is

-- function codes, CS1<5:1>
constant FNC_NOP    : unsigned(4 downto 0) := "00000";
constant FNC_UNLOAD : unsigned(4 downto 0) := "00001";
constant FNC_REWIND : unsigned(4 downto 0) := "00011";
constant FNC_FCLR   : unsigned(4 downto 0) := "00100";
constant FNC_RIP    : unsigned(4 downto 0) := "01000";
constant FNC_ERASE  : unsigned(4 downto 0) := "01010";
constant FNC_WREOF  : unsigned(4 downto 0) := "01011";
constant FNC_SPACEF : unsigned(4 downto 0) := "01100";
constant FNC_SPACER : unsigned(4 downto 0) := "01101";
constant FNC_WRITE  : unsigned(4 downto 0) := "11000";
constant FNC_READF  : unsigned(4 downto 0) := "11100";

-- error register bits
constant ER_ILF : integer := 0;
constant ER_RMR : integer := 2;
constant ER_VPE : integer := 6;
constant ER_CRC : integer := 7;
constant ER_FCE : integer := 9;
constant ER_NXF : integer := 11;
constant ER_OPI : integer := 13;
constant ER_UNS : integer := 14;

constant TC_RW : std_logic_vector(15 downto 0) := "0001011111111111";

constant TAP_TMK  : unsigned(31 downto 0) := x"00000000";
constant TAP_EOM  : unsigned(31 downto 0) := x"FFFFFFFF";
constant TAP_GAP  : unsigned(31 downto 0) := x"FFFFFFFE";
constant TAP_HGAP : unsigned(31 downto 0) := x"FFFEFFFF";

signal base_addr_match : std_logic;

-- bus register access, captured on nclk while the bus signals are stable
signal dato_d : std_logic := '0';
signal c_wr : std_logic := '0';
signal c_rd : std_logic := '0';
signal c_idx : unsigned(3 downto 0) := (others => '0');
signal c_lo : std_logic := '0';
signal c_hi : std_logic := '0';
signal c_data : std_logic_vector(15 downto 0) := (others => '0');

-- RH11
signal cs1_ie : std_logic := '0';
signal cs1_done : std_logic := '1';
signal cs1_tre : std_logic := '0';
signal iff : std_logic := '0';
signal bae : unsigned(1 downto 0) := (others => '0');
signal ba : unsigned(15 downto 0) := (others => '0');
signal wc : unsigned(15 downto 0) := (others => '0');
signal cs2_pe : std_logic := '0';
signal cs2_ned : std_logic := '0';
signal cs2_nem : std_logic := '0';
signal cs2_pge : std_logic := '0';
signal cs2_mxf : std_logic := '0';
signal cs2_pat : std_logic := '0';
signal cs2_bai : std_logic := '0';
signal cs2_unit : std_logic_vector(2 downto 0) := (others => '0');
signal cs2_err : std_logic;
signal tre : std_logic;
signal sc : std_logic;
signal wcleft : unsigned(16 downto 0);

-- TM03 / TE16
signal fnc : unsigned(4 downto 0) := (others => '0');
signal go : std_logic := '0';
signal fc : unsigned(15 downto 0) := (others => '0');
signal er : std_logic_vector(15 downto 0) := (others => '0');
signal tc : std_logic_vector(15 downto 0) := (others => '0');
signal ata : std_logic := '0';
signal ssc : std_logic := '0';
signal tmk : std_logic := '0';
signal idb : std_logic := '0';
signal fs : std_logic_vector(15 downto 0);
signal drv_ok : std_logic;
signal slave_ok : std_logic;
signal pos : unsigned(31 downto 0) := (others => '0');
signal abort_req : std_logic := '0';
signal pos_uf : std_logic := '0';
signal span : unsigned(17 downto 0);

-- transfer engine
type state_t is (
   S_IDLE, S_START,
   S_RF_CLS, S_RF_DATA, S_RF_DMA, S_RF_DMA2, S_RF_END,
   S_WR_LOOP, S_WR_DATI, S_WR_NEXT, S_WR_TAIL, S_WR_HDR, S_WR_END,
   S_WE_END,
   S_SPF_LOOP, S_SPF_CLS, S_SPR_LOOP, S_SPR_RD, S_SPR_CLS, S_SPR_CHK, S_SP_END,
   S_FIN,
   S_R32, S_R32B, S_R32C, S_W32, S_W32B,
   S_GET0, S_GET1, S_GET2,
   S_PUT0, S_CPA, S_CPB, S_CPC, S_CPEND,
   S_LD0, S_LD1, S_LD2,
   S_FL0, S_FL1, S_FL2,
   S_BUS0, S_BUS1
);
signal st : state_t := S_IDLE;
signal ret_a : state_t := S_IDLE;           -- return from R32/W32
signal ret_g : state_t := S_IDLE;           -- return from GET/PUT/BUS
signal ret_io : state_t := S_IDLE;          -- return from LD/FL

signal ptr : unsigned(30 downto 0) := (others => '0');   -- word address in the image
signal w : std_logic_vector(15 downto 0) := (others => '0');
signal len32 : unsigned(31 downto 0) := (others => '0');
signal xcnt : unsigned(16 downto 0) := (others => '0');
signal nwr : unsigned(15 downto 0) := (others => '0');
signal exc : std_logic := '0';
signal crc_flag : std_logic := '0';
signal short_rec : std_logic := '0';
signal wr_err : std_logic := '0';
signal have_bus : std_logic := '0';

signal cache_valid : std_logic := '0';
signal cache_sec : unsigned(22 downto 0) := (others => '0');
signal dirty : std_logic := '0';
signal wsec : unsigned(22 downto 0) := (others => '0');
signal cp_cnt : unsigned(7 downto 0) := (others => '0');

signal sdcard_addr : std_logic_vector(23 downto 0) := (others => '0');
signal sdcard_idle : std_logic;
signal sdcard_read_start : std_logic := '0';
signal sdcard_read_ack : std_logic := '0';
signal sdcard_read_done : std_logic;
signal sdcard_write_start : std_logic := '0';
signal sdcard_write_ack : std_logic := '0';
signal sdcard_write_done : std_logic;
signal sdcard_error : std_logic;
signal sdcard_xfer_addr : integer range 0 to 255 := 0;
signal sdcard_xfer_out : std_logic_vector(15 downto 0);
signal sdcard_xfer_write : std_logic := '0';
signal sdcard_xfer_in : std_logic_vector(15 downto 0) := (others => '0');

function bool_sl(b : boolean) return std_logic is
begin
   if b then
      return '1';
   end if;
   return '0';
end function;

-- class 0 (good) or 8 (bad) data record of at most 65536 bytes
function rec_ok(l : unsigned(31 downto 0)) return boolean is
begin
   return l(30 downto 28) = "000" and l(27 downto 17) = 0 and (l(16) = '0' or l(15 downto 0) = 0);
end function;

begin

   -- always an RH11 (no BAE/CS3): DMA is 18-bit Unibus, also on the 11/70
   base_addr_match <= '1' when base_addr(17 downto 5) = bus_addr(17 downto 5) and have_tm = 1
                               and bus_addr(4 downto 2) /= "111" else '0';
   bus_addr_match <= base_addr_match;

   int_vector <= ivec;

   cs2_err <= cs2_pe or cs2_ned or cs2_nem or cs2_pge or cs2_mxf;
   tre <= cs1_tre or cs2_err;
   sc <= ata or tre;
   br <= '1' when have_tm = 1 and (iff = '1' or (sc = '1' and cs1_done = '1' and cs1_ie = '1')) else '0';

   wcleft <= ('1' & x"0000") - ('0' & wc);

   -- record length in len32 rounded up to even, plus both length words
   span <= ('0' & len32(16 downto 0)) + ("00000000000000100" & len32(0));

   drv_ok <= '1' when cs2_unit = "000" else '0';
   slave_ok <= '1' when tc(2 downto 0) = "000" else '0';

   fs <= ata
      & bool_sl(er /= x"0000")                                       -- ERR
      & bool_sl(go = '1' and fnc(4 downto 1) = "0110")               -- PIP
      & slave_ok                                                     -- MOL
      & "000"                                                        -- WRL, EOT, 0
      & '1'                                                          -- FPR
      & (not go)                                                     -- DRY
      & ssc
      & bool_sl(slave_ok = '1' and tc(10 downto 8) = "100")          -- PE
      & '0'
      & idb
      & tmk
      & bool_sl(slave_ok = '1' and pos = 0)                          -- BOT
      & '0';

   sd1: entity work.sd_sector_port port map(
      sd_req => sdcard_req,
      sd_rsp => sdcard_rsp,
      sdcard_debug => sdcard_debug,
      sdcard_addr => sdcard_addr,
      sdcard_idle => sdcard_idle,
      sdcard_read_start => sdcard_read_start,
      sdcard_read_ack => sdcard_read_ack,
      sdcard_read_done => sdcard_read_done,
      sdcard_write_start => sdcard_write_start,
      sdcard_write_ack => sdcard_write_ack,
      sdcard_write_done => sdcard_write_done,
      sdcard_error => sdcard_error,
      sdcard_xfer_addr => sdcard_xfer_addr,
      sdcard_xfer_out => sdcard_xfer_out,
      sdcard_xfer_write => sdcard_xfer_write,
      sdcard_xfer_in => sdcard_xfer_in,
      enable => have_tm,
      controller_clk => clk,
      sd_clk => sdcard_clk,
      reset => reset
   );

   process(all)
   begin
      bus_dati <= (others => '0');
      if base_addr_match = '1' and bus_control_dati = '1' then
         case bus_addr(4 downto 1) is
            when "0000" =>                                              -- CS1
               bus_dati <= sc & tre & "00" & drv_ok & '0' & std_logic_vector(bae) & cs1_done & cs1_ie & "000000";
               if drv_ok = '1' then
                  bus_dati(5 downto 1) <= std_logic_vector(fnc);
                  bus_dati(0) <= go;
               end if;
            when "0001" =>                                              -- WC
               bus_dati <= std_logic_vector(wc);
            when "0010" =>                                              -- BA
               bus_dati <= std_logic_vector(ba);
            when "0100" =>                                              -- CS2
               bus_dati <= "00" & cs2_pe & cs2_ned & cs2_nem & cs2_pge & cs2_mxf & '0'
                           & "110" & cs2_pat & cs2_bai & cs2_unit;
            when others =>
               if drv_ok = '1' then
                  case bus_addr(4 downto 1) is
                     when "0011" => bus_dati <= std_logic_vector(fc);   -- FC
                     when "0101" => bus_dati <= fs;                     -- FS
                     when "0110" => bus_dati <= er;                     -- ER
                     when "0111" => bus_dati <= "000000000000000" & ata;-- AS
                     when "1011" =>                                     -- DT: TM03 + TE16
                        if slave_ok = '1' then
                           bus_dati <= x"C429";
                        else
                           bus_dati <= x"C028";
                        end if;
                     when "1100" =>                                     -- SN
                        if slave_ok = '1' then
                           bus_dati <= x"0021";
                        end if;
                     when "1101" => bus_dati <= tc;                     -- TC
                     when others => null;                               -- CC, DB, MR
                  end case;
               end if;
         end case;
      end if;
   end process;

   process(nclk)
   begin
      if rising_edge(nclk) then
         dato_d <= base_addr_match and bus_control_dato;
         c_wr <= base_addr_match and bus_control_dato and not dato_d;
         c_rd <= base_addr_match and bus_control_dati;
         c_idx <= unsigned(bus_addr(4 downto 1));
         c_lo <= not bus_control_datob or not bus_addr(0);
         c_hi <= not bus_control_datob or bus_addr(0);
         c_data <= bus_dato;
      end if;
   end process;

   process(clk)
      variable v_data : std_logic_vector(15 downto 0);
      variable v_fnc : unsigned(4 downto 0);
      variable v_bus : unsigned(17 downto 0);
      variable v_sum : unsigned(16 downto 0);
      variable v_drvreg : boolean;
      variable v_start : boolean;
      variable v_xfer : boolean;
      -- shared adders: pos <= pos + v_pd, ptr <= (pos/2 or ptr) + v_pk
      variable v_pos_op : boolean;
      variable v_pd : signed(18 downto 0);
      variable v_pres : unsigned(32 downto 0);
      variable v_ptr_op : boolean;
      variable v_ptr_pos : boolean;
      variable v_pk : signed(2 downto 0);
      variable v_pbase : unsigned(30 downto 0);
      variable v_dma : boolean;
   begin
      if rising_edge(clk) then
         if reset = '1' or have_tm = 0 then
            st <= S_IDLE;
            npr <= '0';
            have_bus <= '0';
            bus_master_control_dati <= '0';
            bus_master_control_dato <= '0';
            sdcard_read_start <= '0';
            sdcard_read_ack <= '0';
            sdcard_write_start <= '0';
            sdcard_write_ack <= '0';
            sdcard_xfer_write <= '0';
            cache_valid <= '0';
            dirty <= '0';
            abort_req <= '0';
            wr_err <= '0';

            cs1_ie <= '0';
            cs1_done <= '1';
            cs1_tre <= '0';
            iff <= '0';
            bae <= "00";
            ba <= (others => '0');
            cs2_pe <= '0';
            cs2_ned <= '0';
            cs2_nem <= '0';
            cs2_pge <= '0';
            cs2_mxf <= '0';
            cs2_pat <= '0';
            cs2_bai <= '0';
            cs2_unit <= "000";

            fnc <= FNC_NOP;
            go <= '0';
            fc <= (others => '0');
            er <= (others => '0');
            tc(14) <= '0';
            ata <= '0';
            ssc <= '0';
            tmk <= '0';
            idb <= '0';
            if have_tm = 0 then
               pos <= (others => '0');
               tc <= (others => '0');
            end if;
         else
            bus_master_control_dati <= '0';
            bus_master_control_dato <= '0';
            sdcard_xfer_write <= '0';

            v_xfer := fnc = FNC_WRITE or fnc = FNC_READF;
            v_pos_op := false;
            v_pd := (others => '0');
            v_ptr_op := false;
            v_ptr_pos := false;
            v_pk := (others => '0');
            v_dma := false;

            -- a controller clear while busy stops the engine at the next safe point
            if abort_req = '1' and st /= S_LD1 and st /= S_LD2 and st /= S_FL1 and st /= S_FL2 then
               st <= S_IDLE;
               npr <= '0';
               have_bus <= '0';
               dirty <= '0';
               go <= '0';
               abort_req <= '0';
            else

            case st is

               when S_IDLE =>
                  npr <= '0';
                  have_bus <= '0';

               when S_START =>
                  exc <= '0';
                  crc_flag <= '0';
                  short_rec <= '0';
                  wr_err <= '0';
                  case fnc is
                     when FNC_READF =>
                        fc <= (others => '0');
                        if pos = 0 and tc(10 downto 8) = "100" then
                           idb <= '1';
                        end if;
                        v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(0, 3);
                        ret_a <= S_RF_CLS;
                        st <= S_R32;
                     when FNC_WRITE =>
                        v_sum := ('1' & x"0000") - ('0' & fc);    -- frames to write
                        if ('0' & v_sum(16 downto 1)) < wcleft then
                           xcnt <= '0' & v_sum(16 downto 1);
                        else
                           xcnt <= wcleft;
                        end if;
                        nwr <= (others => '0');
                        v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(2, 3);
                        st <= S_WR_LOOP;
                     when FNC_WREOF =>
                        v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(0, 3);
                        len32 <= TAP_TMK;
                        ret_a <= S_WE_END;
                        st <= S_W32;
                     when FNC_SPACEF =>
                        st <= S_SPF_LOOP;
                     when FNC_SPACER =>
                        st <= S_SPR_LOOP;
                     when others =>
                        st <= S_FIN;
                  end case;

-- read forward

               when S_RF_CLS =>
                  if len32 = TAP_TMK then
                     v_pos_op := true; v_pd := to_signed(4, 19);
                     tmk <= '1';
                     er(ER_FCE) <= '1';
                     ata <= '1';
                     exc <= '1';
                     st <= S_FIN;
                  elsif len32 = TAP_EOM then
                     er(ER_OPI) <= '1';
                     ata <= '1';
                     exc <= '1';
                     st <= S_FIN;
                  elsif len32 = TAP_GAP then
                     v_pos_op := true; v_pd := to_signed(4, 19);
                     v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(2, 3);
                     st <= S_R32;
                  elsif len32 = TAP_HGAP then
                     v_pos_op := true; v_pd := to_signed(2, 19);
                     v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(1, 3);
                     st <= S_R32;
                  elsif rec_ok(len32) then
                     crc_flag <= len32(31);
                     -- SIMH transfers whole words only
                     if ("00" & len32(16 downto 1)) < wcleft then
                        xcnt <= '0' & len32(16 downto 1);
                     else
                        xcnt <= wcleft;
                     end if;
                     if (wcleft & '0') > ('0' & len32(16 downto 0)) then
                        short_rec <= '1';
                     end if;
                     v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(2, 3);
                     st <= S_RF_DATA;
                  else
                     er(ER_VPE) <= '1';
                     ata <= '1';
                     exc <= '1';
                     st <= S_FIN;
                  end if;

               when S_RF_DATA =>
                  if xcnt = 0 then
                     st <= S_RF_END;
                  else
                     ret_g <= S_RF_DMA;
                     st <= S_GET0;
                  end if;

               when S_RF_DMA =>
                  if have_bus = '0' then
                     ret_g <= S_RF_DMA;
                     st <= S_BUS0;
                  else
                     bus_master_addr <= std_logic_vector(bae & ba);
                     bus_master_dato <= w;
                     bus_master_control_dato <= '1';
                     st <= S_RF_DMA2;
                  end if;

               when S_RF_DMA2 =>
                  if bus_master_nxm = '1' then
                     cs2_nem <= '1';
                     st <= S_RF_END;
                  else
                     v_dma := true;
                     v_ptr_op := true; v_pk := to_signed(1, 3);
                     xcnt <= xcnt - 1;
                     st <= S_RF_DATA;
                  end if;

               when S_RF_END =>
                  npr <= '0';
                  have_bus <= '0';
                  fc <= len32(15 downto 0);
                  v_pos_op := true; v_pd := signed('0' & span);
                  if crc_flag = '1' then
                     er(ER_CRC) <= '1';
                     ata <= '1';
                     exc <= '1';
                  end if;
                  if short_rec = '1' then
                     er(ER_FCE) <= '1';
                     ata <= '1';
                  end if;
                  st <= S_FIN;

-- write

               when S_WR_LOOP =>
                  if xcnt = 0 then
                     st <= S_WR_TAIL;
                  elsif have_bus = '0' then
                     ret_g <= S_WR_LOOP;
                     st <= S_BUS0;
                  else
                     bus_master_addr <= std_logic_vector(bae & ba);
                     bus_master_control_dati <= '1';
                     st <= S_WR_DATI;
                  end if;

               when S_WR_DATI =>
                  if bus_master_nxm = '1' then
                     cs2_nem <= '1';
                     st <= S_WR_TAIL;
                  else
                     w <= bus_master_dati;
                     v_dma := true;
                     xcnt <= xcnt - 1;
                     nwr <= nwr + 1;
                     ret_g <= S_WR_NEXT;
                     st <= S_PUT0;
                  end if;

               when S_WR_NEXT =>
                  v_ptr_op := true; v_pk := to_signed(1, 3);
                  st <= S_WR_LOOP;

               when S_WR_TAIL =>
                  npr <= '0';
                  have_bus <= '0';
                  if nwr = 0 then
                     st <= S_FIN;
                  else
                     len32 <= resize(nwr & '0', 32);
                     ret_a <= S_WR_HDR;
                     st <= S_W32;                       -- trailer, ptr is past the data
                  end if;

               when S_WR_HDR =>
                  v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(0, 3);
                  ret_a <= S_WR_END;
                  st <= S_W32;

               when S_WR_END =>
                  v_pos_op := true; v_pd := signed('0' & span);
                  fc <= fc + len32(15 downto 0);
                  if fc + len32(15 downto 0) = 0 then
                     tc(14) <= '0';
                  end if;
                  st <= S_FIN;

               when S_WE_END =>
                  v_pos_op := true; v_pd := to_signed(4, 19);
                  st <= S_FIN;

-- space forward / reverse

               when S_SPF_LOOP =>
                  fc <= fc + 1;
                  v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(0, 3);
                  ret_a <= S_SPF_CLS;
                  st <= S_R32;

               when S_SPF_CLS =>
                  if len32 = TAP_TMK then
                     v_pos_op := true; v_pd := to_signed(4, 19);
                     tmk <= '1';
                     st <= S_SP_END;
                  elsif len32 = TAP_EOM then
                     er(ER_OPI) <= '1';
                     ata <= '1';
                     st <= S_SP_END;
                  elsif len32 = TAP_GAP then
                     v_pos_op := true; v_pd := to_signed(4, 19);
                     v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(2, 3);
                     st <= S_R32;
                  elsif len32 = TAP_HGAP then
                     v_pos_op := true; v_pd := to_signed(2, 19);
                     v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(1, 3);
                     st <= S_R32;
                  elsif rec_ok(len32) then
                     v_pos_op := true; v_pd := signed('0' & span);
                     if len32(31) = '1' then
                        er(ER_CRC) <= '1';
                        ata <= '1';
                        st <= S_SP_END;
                     elsif fc /= 0 then
                        st <= S_SPF_LOOP;
                     else
                        st <= S_SP_END;
                     end if;
                  else
                     er(ER_VPE) <= '1';
                     ata <= '1';
                     st <= S_SP_END;
                  end if;

               when S_SPR_LOOP =>
                  fc <= fc + 1;
                  st <= S_SPR_RD;

               when S_SPR_RD =>
                  if pos = 0 then
                     st <= S_SP_END;                    -- reverse into BOT
                  else
                     v_ptr_op := true; v_ptr_pos := true; v_pk := to_signed(-2, 3);
                     ret_a <= S_SPR_CLS;
                     st <= S_R32;
                  end if;

               when S_SPR_CLS =>
                  if len32 = TAP_TMK then
                     v_pos_op := true; v_pd := to_signed(-4, 19);
                     tmk <= '1';
                     st <= S_SP_END;
                  elsif len32 = TAP_EOM then
                     er(ER_OPI) <= '1';
                     ata <= '1';
                     st <= S_SP_END;
                  elsif len32 = TAP_GAP then
                     v_pos_op := true; v_pd := to_signed(-4, 19);
                     st <= S_SPR_RD;
                  elsif len32 = TAP_HGAP then
                     v_pos_op := true; v_pd := to_signed(-2, 19);
                     st <= S_SPR_RD;
                  elsif rec_ok(len32) then
                     v_pos_op := true; v_pd := -signed('0' & span);
                     st <= S_SPR_CHK;
                  else
                     er(ER_VPE) <= '1';
                     ata <= '1';
                     st <= S_SP_END;
                  end if;

               when S_SPR_CHK =>
                  if pos_uf = '1' then
                     er(ER_VPE) <= '1';
                     ata <= '1';
                     st <= S_SP_END;
                  elsif len32(31) = '1' then
                     er(ER_CRC) <= '1';
                     ata <= '1';
                     st <= S_SP_END;
                  elsif fc /= 0 then
                     st <= S_SPR_LOOP;
                  else
                     st <= S_SP_END;
                  end if;

               when S_SP_END =>
                  if fc /= 0 then
                     er(ER_FCE) <= '1';
                  else
                     tc(14) <= '0';
                  end if;
                  st <= S_FIN;

-- completion; write back a modified sector first

               when S_FIN =>
                  npr <= '0';
                  have_bus <= '0';
                  if dirty = '1' then
                     ret_io <= S_FIN;
                     st <= S_FL0;
                  else
                     go <= '0';
                     st <= S_IDLE;
                     if wr_err = '1' then
                        er(ER_VPE) <= '1';
                     end if;
                     if v_xfer then
                        if cs1_done = '0' and cs1_ie = '1' then
                           iff <= '1';
                        end if;
                        cs1_done <= '1';
                        if exc = '1' or wr_err = '1' then
                           cs1_tre <= '1';
                        end if;
                        if wr_err = '1' then
                           ata <= '1';
                        end if;
                     else
                        ata <= '1';
                     end if;
                     wr_err <= '0';
                  end if;

-- 32 bit read / write at ptr

               when S_R32 =>
                  ret_g <= S_R32B;
                  st <= S_GET0;

               when S_R32B =>
                  len32(15 downto 0) <= unsigned(w);
                  v_ptr_op := true; v_pk := to_signed(1, 3);
                  ret_g <= S_R32C;
                  st <= S_GET0;

               when S_R32C =>
                  len32(31 downto 16) <= unsigned(w);
                  st <= ret_a;

               when S_W32 =>
                  w <= std_logic_vector(len32(15 downto 0));
                  ret_g <= S_W32B;
                  st <= S_PUT0;

               when S_W32B =>
                  v_ptr_op := true; v_pk := to_signed(1, 3);
                  w <= std_logic_vector(len32(31 downto 16));
                  ret_g <= ret_a;
                  st <= S_PUT0;

-- word read through the sector cache

               when S_GET0 =>
                  if cache_valid = '1' and cache_sec = ptr(30 downto 8) then
                     sdcard_xfer_addr <= to_integer(ptr(7 downto 0));
                     st <= S_GET1;
                  else
                     npr <= '0';
                     have_bus <= '0';
                     ret_io <= S_GET0;
                     if dirty = '1' then
                        st <= S_FL0;
                     else
                        st <= S_LD0;
                     end if;
                  end if;

               when S_GET1 =>
                  st <= S_GET2;

               when S_GET2 =>
                  w <= sdcard_xfer_out;
                  st <= ret_g;

-- word write: the sector is copied into the write buffer and kept dirty

               when S_PUT0 =>
                  if dirty = '1' and wsec = ptr(30 downto 8) then
                     sdcard_xfer_addr <= to_integer(ptr(7 downto 0));
                     sdcard_xfer_in <= w;
                     sdcard_xfer_write <= '1';
                     st <= ret_g;
                  elsif dirty = '1' then
                     npr <= '0';
                     have_bus <= '0';
                     ret_io <= S_PUT0;
                     st <= S_FL0;
                  elsif cache_valid = '1' and cache_sec = ptr(30 downto 8) then
                     cp_cnt <= (others => '0');
                     st <= S_CPA;
                  else
                     npr <= '0';
                     have_bus <= '0';
                     ret_io <= S_PUT0;
                     st <= S_LD0;
                  end if;

               when S_CPA =>
                  sdcard_xfer_addr <= to_integer(cp_cnt);
                  st <= S_CPB;

               when S_CPB =>
                  st <= S_CPC;

               when S_CPC =>
                  sdcard_xfer_in <= sdcard_xfer_out;
                  sdcard_xfer_write <= '1';
                  cp_cnt <= cp_cnt + 1;
                  if cp_cnt = 255 then
                     st <= S_CPEND;
                  else
                     st <= S_CPA;
                  end if;

               when S_CPEND =>
                  wsec <= ptr(30 downto 8);
                  dirty <= '1';
                  cache_valid <= '0';
                  st <= S_PUT0;

-- sector load / flush

               when S_LD0 =>
                  if sdcard_idle = '1' and sdcard_read_done = '0' then
                     sdcard_addr <= '0' & std_logic_vector(ptr(30 downto 8));   -- ptr is stable during the load
                     sdcard_read_start <= '1';
                     st <= S_LD1;
                  end if;

               when S_LD1 =>
                  if sdcard_read_done = '1' then
                     sdcard_read_start <= '0';
                     sdcard_read_ack <= '1';
                     st <= S_LD2;
                  end if;

               when S_LD2 =>
                  if sdcard_read_done = '0' then
                     sdcard_read_ack <= '0';
                     cache_valid <= '1';
                     cache_sec <= ptr(30 downto 8);
                     st <= ret_io;
                  end if;

               when S_FL0 =>
                  if sdcard_idle = '1' and sdcard_write_done = '0' then
                     sdcard_addr <= '0' & std_logic_vector(wsec);
                     sdcard_write_start <= '1';
                     st <= S_FL1;
                  end if;

               when S_FL1 =>
                  if sdcard_write_done = '1' then
                     sdcard_write_start <= '0';
                     sdcard_write_ack <= '1';
                     if sdcard_error = '1' then
                        wr_err <= '1';
                     end if;
                     st <= S_FL2;
                  end if;

               when S_FL2 =>
                  if sdcard_write_done = '0' then
                     sdcard_write_ack <= '0';
                     dirty <= '0';
                     st <= ret_io;
                  end if;

-- unibus NPR

               when S_BUS0 =>
                  if npg = '0' then
                     npr <= '1';
                     st <= S_BUS1;
                  end if;

               when S_BUS1 =>
                  if npg = '1' then
                     have_bus <= '1';
                     st <= ret_g;
                  end if;

               when others =>
                  st <= S_IDLE;
            end case;
            end if;

            if v_pos_op then
               v_pres := ('0' & pos) + unsigned(resize(v_pd, 33));
               pos_uf <= v_pres(32);
               if v_pres(32) = '0' then
                  pos <= v_pres(31 downto 0);
               end if;
            end if;
            if v_ptr_op then
               if v_ptr_pos then
                  v_pbase := pos(31 downto 1);
               else
                  v_pbase := ptr;
               end if;
               ptr <= v_pbase + unsigned(resize(v_pk, 31));
            end if;
            if v_dma then
               if cs2_bai = '0' then
                  v_bus := (bae & ba) + 2;
                  bae <= v_bus(17 downto 16);
                  ba <= v_bus(15 downto 0);
               end if;
               wc <= wc + 1;
            end if;

            if bg = '1' then
               iff <= '0';
               cs1_ie <= '0';
            end if;

            if c_rd = '1' and drv_ok = '0' then
               case c_idx is
                  when "0000" | "0011" | "0101" | "0110" | "0111" | "1000" | "1010" | "1011" | "1100" | "1101" =>
                     cs2_ned <= '1';
                  when others =>
                     null;
               end case;
            end if;

-- register writes

            if c_wr = '1' then
               v_data := c_data;
               if c_lo = '0' then
                  v_data(7 downto 0) := (others => '0');
               end if;
               if c_hi = '0' then
                  v_data(15 downto 8) := (others => '0');
               end if;
               v_fnc := unsigned(v_data(5 downto 1));
               v_drvreg := false;

               case c_idx is
                  when "0000" =>                                       -- CS1
                     if c_hi = '1' then
                        if v_data(14) = '1' then
                           cs1_tre <= '0';
                           cs2_pe <= '0';
                           cs2_ned <= '0';
                           cs2_nem <= '0';
                           cs2_pge <= '0';
                           cs2_mxf <= '0';
                        end if;
                        if cs1_done = '1' then
                           bae <= unsigned(v_data(9 downto 8));
                        end if;
                     end if;
                     if c_lo = '1' then
                        if v_data(7) = '1' and v_data(6) = '1' then
                           iff <= '1';
                        end if;
                        cs1_ie <= v_data(6);
                        if v_data(0) = '1' and v_fnc(4) = '1' and v_fnc(3 downto 2) /= "00" and cs1_done = '0' then
                           cs2_pge <= '1';
                        elsif drv_ok = '0' then
                           cs2_ned <= '1';
                        elsif go = '1' then
                           er(ER_RMR) <= '1';
                           ata <= '1';
                        else
                           fnc <= v_fnc;
                           if v_data(0) = '1' then
                              if v_fnc /= FNC_FCLR and er /= x"0000" then
                                 er(ER_ILF) <= '1';
                                 ata <= '1';
                              else
                                 ata <= '0';
                                 tc(13) <= '0';
                                 v_start := false;
                                 case v_fnc is
                                    when FNC_NOP =>
                                       null;
                                    when FNC_UNLOAD | FNC_REWIND =>
                                       if slave_ok = '0' then
                                          er(ER_UNS) <= '1';
                                       else
                                          pos <= (others => '0');
                                          ssc <= '1';
                                       end if;
                                       tmk <= '0';
                                       ata <= '1';
                                    when FNC_FCLR =>
                                       er <= (others => '0');
                                       tc(14) <= '0';
                                       ssc <= '0';
                                       idb <= '0';
                                    when FNC_RIP =>
                                       tc <= "0000001111000000";
                                       pos <= (others => '0');
                                       tmk <= '0';
                                    when FNC_ERASE =>
                                       if slave_ok = '0' then
                                          er(ER_UNS) <= '1';
                                       end if;
                                       ata <= '1';
                                    when FNC_WREOF | FNC_READF =>
                                       if slave_ok = '0' then
                                          er(ER_UNS) <= '1';
                                          ata <= '1';
                                       else
                                          v_start := true;
                                       end if;
                                    when FNC_SPACEF =>
                                       if slave_ok = '0' then
                                          er(ER_UNS) <= '1';
                                          ata <= '1';
                                       elsif tc(14) = '0' then
                                          er(ER_NXF) <= '1';
                                          ata <= '1';
                                       else
                                          v_start := true;
                                       end if;
                                    when FNC_SPACER =>
                                       if slave_ok = '0' then
                                          er(ER_UNS) <= '1';
                                          ata <= '1';
                                       elsif pos = 0 or tc(14) = '0' then
                                          er(ER_NXF) <= '1';
                                          ata <= '1';
                                       else
                                          v_start := true;
                                       end if;
                                    when FNC_WRITE =>
                                       if tc(14) = '0' then
                                          er(ER_NXF) <= '1';
                                          ata <= '1';
                                       elsif slave_ok = '0' then
                                          er(ER_UNS) <= '1';
                                          ata <= '1';
                                       else
                                          v_start := true;
                                       end if;
                                    when others =>
                                       er(ER_ILF) <= '1';
                                       ata <= '1';
                                 end case;
                                 if v_start then
                                    go <= '1';
                                    tmk <= '0';
                                    idb <= '0';
                                    st <= S_START;
                                    if v_fnc(4) = '1' then
                                       cs1_done <= '0';
                                       cs1_tre <= '0';
                                       cs2_pe <= '0';
                                       cs2_ned <= '0';
                                       cs2_nem <= '0';
                                       cs2_pge <= '0';
                                       cs2_mxf <= '0';
                                    end if;
                                 end if;
                              end if;
                           end if;
                        end if;
                     end if;

                  when "0001" =>                                       -- WC
                     if c_lo = '1' then wc(7 downto 0) <= unsigned(v_data(7 downto 0)); end if;
                     if c_hi = '1' then wc(15 downto 8) <= unsigned(v_data(15 downto 8)); end if;

                  when "0010" =>                                       -- BA
                     if c_lo = '1' then ba(7 downto 1) <= unsigned(v_data(7 downto 1)); end if;
                     if c_hi = '1' then ba(15 downto 8) <= unsigned(v_data(15 downto 8)); end if;

                  when "0100" =>                                       -- CS2
                     if c_lo = '1' and v_data(5) = '1' then
                        -- controller clear, also resets the formatter; the tape position is kept
                        cs1_done <= '1';
                        cs1_ie <= '0';
                        cs1_tre <= '0';
                        iff <= '0';
                        ba <= (others => '0');
                        bae <= "00";
                        cs2_pe <= '0';
                        cs2_ned <= '0';
                        cs2_nem <= '0';
                        cs2_pge <= '0';
                        cs2_mxf <= '0';
                        cs2_pat <= '0';
                        cs2_bai <= '0';
                        cs2_unit <= "000";
                        fnc <= FNC_NOP;
                        fc <= (others => '0');
                        er <= (others => '0');
                        tc(14) <= '0';
                        ata <= '0';
                        ssc <= '0';
                        tmk <= '0';
                        idb <= '0';
                        if go = '1' then
                           abort_req <= '1';
                        end if;
                     else
                        if c_hi = '1' then
                           cs2_pe <= v_data(13);
                           cs2_mxf <= v_data(9);
                        end if;
                        if c_lo = '1' then
                           cs2_pat <= v_data(4);
                           cs2_bai <= v_data(3);
                           cs2_unit <= v_data(2 downto 0);
                        end if;
                     end if;

                  when others =>
                     v_drvreg := true;
               end case;

               -- drive registers
               if v_drvreg then
                  if drv_ok = '0' then
                     if c_idx /= "1001" then
                        cs2_ned <= '1';
                     end if;
                  else
                     case c_idx is
                        when "0111" =>                                 -- AS
                           if v_data(0) = '1' then
                              ata <= '0';
                           end if;
                        when "0011" =>                                 -- FC
                           if go = '1' then
                              er(ER_RMR) <= '1';
                              ata <= '1';
                           else
                              if c_lo = '1' then fc(7 downto 0) <= unsigned(v_data(7 downto 0)); end if;
                              if c_hi = '1' then fc(15 downto 8) <= unsigned(v_data(15 downto 8)); end if;
                              tc(14) <= '1';
                           end if;
                        when "1101" =>                                 -- TC
                           if go = '1' then
                              er(ER_RMR) <= '1';
                              ata <= '1';
                           else
                              for i in 0 to 15 loop
                                 if TC_RW(i) = '1' and ((i < 8 and c_lo = '1') or (i >= 8 and c_hi = '1')) then
                                    tc(i) <= v_data(i);
                                 end if;
                              end loop;
                              tc(13) <= '1';
                           end if;
                        when "0101" | "0110" | "1000" | "1011" | "1100" => -- FS, ER, CC, DT, SN
                           if go = '1' then
                              er(ER_RMR) <= '1';
                              ata <= '1';
                           end if;
                        when others =>                                 -- DB, MR
                           null;
                     end case;
                  end if;
               end if;
            end if;
         end if;
      end if;
   end process;

end implementation;
