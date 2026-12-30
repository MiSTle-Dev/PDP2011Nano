-- Interface between the disk controllers (RK11, RL11, RH11, TC11) and the
-- sd_card.v request interface. Each controller owns one slot of sd_card.v.
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package sd_bus_pkg is

   -- controller -> sd_card.v (per slot)
   type sd_req_t is record
      rstart : std_logic;                             -- read request, held until granted
      wstart : std_logic;                             -- write request, held until granted
      sector : std_logic_vector(31 downto 0);         -- sector number for the request
      wbyte  : std_logic_vector(7 downto 0);          -- byte valid after one sd_clk at outaddr
   end record;

   type sd_req_array_t is array (0 to 3) of sd_req_t;

   type sd_filtered_req_t is record
      rstart : std_logic_vector(7 downto 0);
      wstart : std_logic_vector(7 downto 0);
      sector : std_logic_vector(31 downto 0);
   end record;

   function sd_update_mounted(
      previous : std_logic_vector(7 downto 0);
      changed : std_logic_vector(7 downto 0);
      image_size : std_logic_vector(31 downto 0)
   ) return std_logic_vector;

   function sd_filter_requests(
      requests : sd_req_array_t;
      mounted : std_logic_vector(7 downto 0)
   ) return sd_filtered_req_t;

   -- sd_card.v -> controller (broadcast, the grant/done/outen fields are per slot)
   type sd_rsp_t is record
      grant   : std_logic;                            -- request has been accepted by sd_card.v
      done    : std_logic;                            -- transfer for this slot has finished
      wr_err  : std_logic;                            -- write failed (valid with done)
      outen   : std_logic;                            -- read byte valid for this slot
      outaddr : std_logic_vector(8 downto 0);         -- byte offset within the sector
      outbyte : std_logic_vector(7 downto 0);         -- read byte
      ready   : std_logic;                            -- SD card initialized
   end record;

   constant SD_REQ_IDLE : sd_req_t := (
      rstart => '0', wstart => '0', sector => (others => '0'), wbyte => (others => '0'));

   constant SD_RSP_IDLE : sd_rsp_t := (
      grant => '0', done => '0', wr_err => '0', outen => '0',
      outaddr => (others => '0'), outbyte => (others => '0'), ready => '0');

end package sd_bus_pkg;

package body sd_bus_pkg is
   function sd_update_mounted(
      previous : std_logic_vector(7 downto 0);
      changed : std_logic_vector(7 downto 0);
      image_size : std_logic_vector(31 downto 0)
   ) return std_logic_vector is
      variable result : std_logic_vector(7 downto 0) := previous;
   begin
      for i in result'range loop
         if changed(i) = '1' then
            if image_size /= x"00000000" then
               result(i) := '1';
            else
               result(i) := '0';
            end if;
         end if;
      end loop;
      return result;
   end function;

   function sd_filter_requests(
      requests : sd_req_array_t;
      mounted : std_logic_vector(7 downto 0)
   ) return sd_filtered_req_t is
      variable result : sd_filtered_req_t := (
         rstart => (others => '0'), wstart => (others => '0'), sector => (others => '0'));
   begin
      -- sd_card gives the lowest numbered requesting slot priority.
      for i in requests'reverse_range loop
         if mounted(i) = '1' then
            result.rstart(i) := requests(i).rstart;
            result.wstart(i) := requests(i).wstart;
            if requests(i).rstart = '1' or requests(i).wstart = '1' then
               result.sector := requests(i).sector;
            end if;
         end if;
      end loop;
      return result;
   end function;
end package body sd_bus_pkg;
