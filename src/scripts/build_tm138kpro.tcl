set board "tang_mega138kpro"
set config "pdp2011nano"
source scripts/update_xml.tcl

set_device GW5AST-LV138FPG676AC1/I0 -device_version B

add_file rtl/sd_bus_pkg.vhd
add_file rtl/sd_sector_port.vhd
add_file gowin_dpb/sector_dpram.v
add_file hdmi/audio_clock_regeneration_packet.sv
add_file hdmi/audio_info_frame.sv
add_file hdmi/audio_sample_packet.sv
add_file hdmi/auxiliary_video_information_info_frame.sv
add_file hdmi/hdmi.sv
add_file hdmi/packet_assembler.sv
add_file hdmi/packet_picker.sv
add_file hdmi/serializer.sv
add_file hdmi/source_product_description_info_frame.sv
add_file hdmi/tmds_channel.sv
add_file misc/hid.v
add_file misc/mcu_spi.v
add_file misc/osd_u8g2.v
add_file misc/sd_card.v
add_file misc/sd_rw.v
add_file misc/sdcmd_ctrl.v
add_file misc/sysctrl.v
add_file misc/video.v
add_file misc/video_analyzer.v
add_file misc/ws2812.v
add_file tang/tm138kpro/pll_init.v
add_file vt52/async_reset.v
add_file vt52/char_buffer.v
add_file vt52/char_rom.v
add_file vt52/command_handler.v
add_file vt52/cursor.v
add_file vt52/cursor_blinker.v
add_file vt52/keyboard.v
add_file vt52/keymap_rom.v
add_file vt52/simple_register.v
add_file vt52/sync_signal.v
add_file vt52/uart.v
add_file vt52/uart_rx.v
add_file vt52/uart_tx.v
add_file vt52/video_generator.v
add_file vt52/vt52.v
add_file rtl/cpu.vhd
add_file rtl/cpuregs.vhd
add_file rtl/cr.vhd
add_file rtl/csdr.vhd
add_file rtl/dr11c.vhd
add_file rtl/fpuregs.vhd
add_file rtl/ibv11.vhd
add_file rtl/ibv11_ah.vhd
add_file rtl/ibv11_c.vhd
add_file rtl/ibv11_e2.vhd
add_file rtl/ibv11_sh.vhd
add_file rtl/kl11.vhd
add_file rtl/kw11l.vhd
add_file rtl/m9312h-minc.vhd
add_file rtl/m9312h-odt.vhd
add_file rtl/m9312h-pdp2011.vhd
add_file rtl/m9312l-minc.vhd
add_file rtl/m9312l-odt.vhd
add_file rtl/m9312l-pdp2011.vhd
add_file rtl/mncaa.vhd
add_file rtl/mncad.vhd
add_file rtl/mncdi.vhd
add_file rtl/mncdo.vhd
add_file rtl/mnckw.vhd
add_file rtl/paneldb.vhd
add_file rtl/paneldriver.vhd
add_file rtl/panelos.vhd
add_file rtl/pdp2011.vhd
add_file rtl/ps2.vhd
add_file rtl/rh11.vhd
add_file rtl/tm03.vhd
add_file rtl/rk11.vhd
add_file rtl/rl11.vhd
add_file rtl/tc11.vhd
add_file rtl/unibus.vhd
add_file rtl/vga.vhd
add_file rtl/vgacr.vhd
add_file rtl/vgafont.vhd
add_file rtl/vt.vhd
add_file rtl/vtbr.vhd
add_file rtl/xu.vhd
add_file rtl/xu28m.vhd
add_file rtl/xubf.vhd
add_file rtl/xubg.vhd
add_file rtl/xubl.vhd
add_file rtl/xubm.vhd
add_file rtl/xubr.vhd
add_file rtl/xubs.vhd
add_file rtl/xubw.vhd
add_file tang/tm138kpro/gowin_pll_138k.vhd
add_file tang/tm138kpro/gowin_pll_138k_mod.vhd
add_file tang/tm138kpro/mmu.vhd
add_file tang/tm138kpro/pdp11nano.vhd
add_file tang/tm138kpro/sdram.vhd
add_file tang/tm138kpro/top.vhd
add_file tang/tm138kpro/pdp11nano.cst
add_file tang/tm138kpro/pdp11nano.sdc

set_option -synthesis_tool gowinsynthesis
set_option -opt_goal timing
set_option -output_base_name pdp11_138kpro
set_option -verilog_std sysv2017
set_option -vhdl_std vhd2008
set_option -top_module pdp11nano
set_option -use_mspi_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -use_done_as_gpio 1
set_option -use_cpu_as_gpio 1
set_option -use_i2c_as_gpio 0
set_option -use_ready_as_gpio 1
set_option -use_jtag_as_gpio 1
set_option -use_mode_as_gpio 0
set_option -rw_check_on_ram 0
set_option -user_code 00000001
set_option -bit_security 1
set_option -bit_compress 1
set_option -ireg_in_iob 1
set_option -oreg_in_iob 1
set_option -ioreg_in_iob 1
#set_option -enable_dsrm 1
#set_option -place_option 3
#set_option -route_option 2
set_option -bit_incl_bsram_init 1
set_option -vccx 1.8
#set_option -replicate_resources 1
set_option -gen_text_timing_rpt 1
#set_option -map_option 1

run all
