#
# user core constraints
#
# put your clock groups in here as well as any net assignments
#

set_clock_groups -asynchronous \
 -group { bridge_spiclk } \
 -group { clk_74a } \
 -group { clk_74b } \
 -group { ic|mp1|mf_pllbase_inst|altera_pll_i|*[0].*|divclk \
          ic|mp1|mf_pllbase_inst|altera_pll_i|*[1].*|divclk \
          ic|mp1|mf_pllbase_inst|altera_pll_i|*[2].*|divclk \
          ic|mp1|mf_pllbase_inst|altera_pll_i|*[3].*|divclk } \
 -group { ic|mp1|mf_pllbase_inst|altera_pll_i|*[4].*|divclk } \
 -group { ic|audio_mixer|audio_pll|mf_audio_pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk \
          ic|audio_mixer|audio_pll|mf_audio_pll_inst|altera_pll_i|general[1].gpll~PLL_OUTPUT_COUNTER|divclk }

derive_clock_uncertainty

# The TV Signal decoder writes its line buffer every 42.95 MHz cycle. That
# M10K's clock can arrive about 0.37 ns after the clock of a register placed
# next to it, which left the write path within 0.02 ns of a hold violation.
# The fitter adds routing delay until these paths have 0.5 ns to spare. It can
# miss its target by some hundredths of a nanosecond, so timing sign-off
# requires 0.2 ns, which is still 0.2 ns more than the device needs.
set linebuf_margin 0.200
if {$::quartus(nameofexecutable) eq "quartus_fit"} { set linebuf_margin 0.500 }
set_min_delay $linebuf_margin -from [get_registers {*|tv_signal:tv_signal|composite_decoder:decoder|*}] \
                    -to   [get_keepers   {*|tv_signal:tv_signal|composite_decoder:decoder|dpram:linebuf|*}]

set_multicycle_path -from {ic|nes|sdram|*} -to [get_clocks {ic|mp1|mf_pllbase_inst|altera_pll_i|*[1].*|divclk}] -start -setup 2
set_multicycle_path -from {ic|nes|sdram|*} -to [get_clocks {ic|mp1|mf_pllbase_inst|altera_pll_i|*[1].*|divclk}] -start -hold 1

set_multicycle_path -from [get_clocks {ic|mp1|mf_pllbase_inst|altera_pll_i|*[1].*|divclk}] -to {ic|nes|sdram|*} -setup 2
set_multicycle_path -from [get_clocks {ic|mp1|mf_pllbase_inst|altera_pll_i|*[1].*|divclk}] -to {ic|nes|sdram|*} -hold 1

set_false_path -from {ic|nes|mapper_flags*}
#set_false_path -from {ic|nes|downloading*}
