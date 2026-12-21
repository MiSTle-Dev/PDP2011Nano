create_clock -name clk_in -period 20.000 -waveform {0.000 10.000} [get_ports {clk_in}]

# PLL primitive: VCO = 50 MHz * (20 + 1/8) = 1006.25 MHz (IDIV 1, MDIV 20 + frac 1/8);
# output dividers = 4, 8, 10, 20, 40 (CLKOUT0..CLKOUT4). CLKOUT0 (pixel x10) is unused by the top level.
create_generated_clock -name clk_hdmi_x5 -source [get_ports {clk_in}] -multiply_by 161 -divide_by 64 [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT1}]
create_generated_clock -name clk_100 -source [get_ports {clk_in}] -multiply_by 161 -divide_by 80 [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name clk_50 -source [get_ports {clk_in}] -multiply_by 161 -divide_by 160 [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT3}]
create_generated_clock -name clk_pixel -source [get_ports {clk_in}] -multiply_by 161 -divide_by 320 [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT4}]
create_generated_clock -name clk_cpu -source [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT2}] -divide_by 14 [get_pins {pdp11_inst/sdram0/cpuclk_s1/Q}]
# A c6 MMU wait stretches the high phase and moves both the falling and next
# rising CPU-clock edges by one clk_100 period.
create_generated_clock -name clk_cpu_wait -source [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT2}] -edges {1 17 31} -add [get_pins {pdp11_inst/sdram0/cpuclk_s1/Q}]

# ODDR D0=0, D1=1 forwards an inverted c0 to SDRAM.
create_generated_clock -name clk_sdram -source [get_pins {pll_inst/u_pll/PLL_inst/CLKOUT2}] -divide_by 1 -invert [get_ports {O_sdram_clk}]

# MMU lookup to SDRAM controller: two clk_100 cycles.
# The lookup (mmu.vhd) reads the PAR, PDR and Unibus map block RAMs and takes
# its tags on clk_100 (edge E), adds the address on edge E+1, and only after
# that says mmu_ready (the tag and epoch compare). top.vhd registers mmu_ready
# once more, so the SDRAM controller, which waits in state c6 until it sees it,
# cannot act on a result before edge E+3: what was registered at E is then three
# clk_100 cycles old and what was registered at E+1 two. The later states that
# use the address (c8, c13) follow c6, and the lookup's inputs (CPU, MMU
# registers, bus masters) change only on a CPU clock edge, made in states c1 and
# c8. Only paths from the lookup's own registers into the controller are relaxed;
# the compare into the ready register and every CPU-clock path are analysed as
# before. This rests on reading the source; no timing simulation was done.
set_multicycle_path -setup -end 2 -from [get_pins {pdp11_inst/pdp11/mmu0/pdr_low_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_pins {pdp11_inst/pdp11/mmu0/pdr_low_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_pins {pdp11_inst/pdp11/mmu0/pdr_high_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_pins {pdp11_inst/pdp11/mmu0/pdr_high_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_pins {pdp11_inst/pdp11/mmu0/ubm_low_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_pins {pdp11_inst/pdp11/mmu0/ubm_low_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_pins {pdp11_inst/pdp11/mmu0/ubm_mid_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_pins {pdp11_inst/pdp11/mmu0/ubm_mid_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_pins {pdp11_inst/pdp11/mmu0/ubm_high_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_pins {pdp11_inst/pdp11/mmu0/ubm_high_ram/ram_ram_0_0_s/DOB[*]}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/addr_p18*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/addr_p18*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/addr_p22*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/addr_p22*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/ppr_tag*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/ppr_tag*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/ubm_tag*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/ubm_tag*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/lookup_epoch*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/lookup_epoch*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/lookup_started*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/lookup_started*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/address_tag*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/address_tag*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/address_offset*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/address_offset*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/address_epoch*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/address_epoch*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -setup -end 2 -from [get_regs {pdp11_inst/pdp11/mmu0/address_started*}] -to [get_regs {pdp11_inst/sdram0/*}]
set_multicycle_path -hold -end 1 -from [get_regs {pdp11_inst/pdp11/mmu0/address_started*}] -to [get_regs {pdp11_inst/sdram0/*}]

# External SPI mode 1, up to 24 MHz on either connector. Propagate both
# alternatives through the selected-clock mux; neither is related to the PLL.
create_clock -name clk_spi_onboard -period 41.666667 -waveform {0.000000 20.833333} [get_ports {spi_sclk}]
create_clock -name clk_spi_companion -period 41.666667 -waveform {0.000000 20.833333} [get_ports {pmod_companion_clk}]
create_clock -name spi_io_clk -period 41.666667 -waveform {0.000000 20.833333} [get_nets {spi_io_clk}]
set_clock_groups -asynchronous -group [get_clocks {clk_pixel}] -group [get_clocks {clk_spi_onboard clk_spi_companion spi_io_clk}]

report_timing -setup -from_clock [get_clocks {clk_pixel}] -to_clock [get_clocks {clk_pixel}] -max_paths 100 -max_common_paths 1
report_timing -setup -from_clock [all_clocks] -to_clock [all_clocks] -max_paths 100 -max_common_paths 1
report_timing -hold -from_clock [all_clocks] -to_clock [all_clocks] -max_paths 100 -max_common_paths 1
