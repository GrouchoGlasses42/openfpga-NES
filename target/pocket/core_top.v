//
// User core top-level
//
// Instantiated by the real top-level: apf_top
//

`default_nettype none

module core_top (

    //
    // physical connections
    //

    ///////////////////////////////////////////////////
    // clock inputs 74.25mhz. not phase aligned, so treat these domains as asynchronous

    input wire clk_74a,  // mainclk1
    input wire clk_74b,  // mainclk1

    ///////////////////////////////////////////////////
    // cartridge interface
    // switches between 3.3v and 5v mechanically
    // output enable for multibit translators controlled by pic32

    // GBA AD[15:8]
    inout  wire [7:0] cart_tran_bank2,
    output wire       cart_tran_bank2_dir,

    // GBA AD[7:0]
    inout  wire [7:0] cart_tran_bank3,
    output wire       cart_tran_bank3_dir,

    // GBA A[23:16]
    inout  wire [7:0] cart_tran_bank1,
    output wire       cart_tran_bank1_dir,

    // GBA [7] PHI#
    // GBA [6] WR#
    // GBA [5] RD#
    // GBA [4] CS1#/CS#
    //     [3:0] unwired
    inout  wire [7:4] cart_tran_bank0,
    output wire       cart_tran_bank0_dir,

    // GBA CS2#/RES#
    inout  wire cart_tran_pin30,
    output wire cart_tran_pin30_dir,
    // when GBC cart is inserted, this signal when low or weak will pull GBC /RES low with a special circuit
    // the goal is that when unconfigured, the FPGA weak pullups won't interfere.
    // thus, if GBC cart is inserted, FPGA must drive this high in order to let the level translators
    // and general IO drive this pin.
    output wire cart_pin30_pwroff_reset,

    // GBA IRQ/DRQ
    inout  wire cart_tran_pin31,
    output wire cart_tran_pin31_dir,

    // infrared
    input  wire port_ir_rx,
    output wire port_ir_tx,
    output wire port_ir_rx_disable,

    // GBA link port
    inout  wire port_tran_si,
    output wire port_tran_si_dir,
    inout  wire port_tran_so,
    output wire port_tran_so_dir,
    inout  wire port_tran_sck,
    output wire port_tran_sck_dir,
    inout  wire port_tran_sd,
    output wire port_tran_sd_dir,

    ///////////////////////////////////////////////////
    // cellular psram 0 and 1, two chips (64mbit x2 dual die per chip)

    output wire [21:16] cram0_a,
    inout  wire [ 15:0] cram0_dq,
    input  wire         cram0_wait,
    output wire         cram0_clk,
    output wire         cram0_adv_n,
    output wire         cram0_cre,
    output wire         cram0_ce0_n,
    output wire         cram0_ce1_n,
    output wire         cram0_oe_n,
    output wire         cram0_we_n,
    output wire         cram0_ub_n,
    output wire         cram0_lb_n,

    output wire [21:16] cram1_a,
    inout  wire [ 15:0] cram1_dq,
    input  wire         cram1_wait,
    output wire         cram1_clk,
    output wire         cram1_adv_n,
    output wire         cram1_cre,
    output wire         cram1_ce0_n,
    output wire         cram1_ce1_n,
    output wire         cram1_oe_n,
    output wire         cram1_we_n,
    output wire         cram1_ub_n,
    output wire         cram1_lb_n,

    ///////////////////////////////////////////////////
    // sdram, 512mbit 16bit

    output wire [12:0] dram_a,
    output wire [ 1:0] dram_ba,
    inout  wire [15:0] dram_dq,
    output wire [ 1:0] dram_dqm,
    output wire        dram_clk,
    output wire        dram_cke,
    output wire        dram_ras_n,
    output wire        dram_cas_n,
    output wire        dram_we_n,

    ///////////////////////////////////////////////////
    // sram, 1mbit 16bit

    output wire [16:0] sram_a,
    inout  wire [15:0] sram_dq,
    output wire        sram_oe_n,
    output wire        sram_we_n,
    output wire        sram_ub_n,
    output wire        sram_lb_n,

    ///////////////////////////////////////////////////
    // vblank driven by dock for sync in a certain mode

    input wire vblank,

    ///////////////////////////////////////////////////
    // i/o to 6515D breakout usb uart

    output wire dbg_tx,
    input  wire dbg_rx,

    ///////////////////////////////////////////////////
    // i/o pads near jtag connector user can solder to

    output wire user1,
    input  wire user2,

    ///////////////////////////////////////////////////
    // RFU internal i2c bus

    inout  wire aux_sda,
    output wire aux_scl,

    ///////////////////////////////////////////////////
    // RFU, do not use
    output wire vpll_feed,


    //
    // logical connections
    //

    ///////////////////////////////////////////////////
    // video, audio output to scaler
    output wire [23:0] video_rgb,
    output wire        video_rgb_clock,
    output wire        video_rgb_clock_90,
    output wire        video_de,
    output wire        video_skip,
    output wire        video_vs,
    output wire        video_hs,

    output wire audio_mclk,
    input  wire audio_adc,
    output wire audio_dac,
    output wire audio_lrck,

    ///////////////////////////////////////////////////
    // bridge bus connection
    // synchronous to clk_74a
    output wire        bridge_endian_little,
    input  wire [31:0] bridge_addr,
    input  wire        bridge_rd,
    output reg  [31:0] bridge_rd_data,
    input  wire        bridge_wr,
    input  wire [31:0] bridge_wr_data,

    ///////////////////////////////////////////////////
    // controller data
    //
    // key bitmap:
    //   [0]    dpad_up
    //   [1]    dpad_down
    //   [2]    dpad_left
    //   [3]    dpad_right
    //   [4]    face_a
    //   [5]    face_b
    //   [6]    face_x
    //   [7]    face_y
    //   [8]    trig_l1
    //   [9]    trig_r1
    //   [10]   trig_l2
    //   [11]   trig_r2
    //   [12]   trig_l3
    //   [13]   trig_r3
    //   [14]   face_select
    //   [15]   face_start
    // joy values - unsigned
    //   [ 7: 0] lstick_x
    //   [15: 8] lstick_y
    //   [23:16] rstick_x
    //   [31:24] rstick_y
    // trigger values - unsigned
    //   [ 7: 0] ltrig
    //   [15: 8] rtrig
    //
    input wire [15:0] cont1_key,
    input wire [15:0] cont2_key,
    input wire [15:0] cont3_key,
    input wire [15:0] cont4_key,
    input wire [31:0] cont1_joy,
    input wire [31:0] cont2_joy,
    input wire [31:0] cont3_joy,
    input wire [31:0] cont4_joy,
    input wire [15:0] cont1_trig,
    input wire [15:0] cont2_trig,
    input wire [15:0] cont3_trig,
    input wire [15:0] cont4_trig

);

  // not using the IR port, so turn off both the LED, and
  // disable the receive circuit to save power
  assign port_ir_tx              = 0;
  assign port_ir_rx_disable      = 1;

  // bridge endianness
  assign bridge_endian_little    = 0;

  // The cartridge pins are assigned with the tilt sensor, before nes_top.

  // link port is input only
  assign port_tran_so            = 1'bz;
  assign port_tran_so_dir        = 1'b0;  // SO is output only
  assign port_tran_si            = 1'bz;
  assign port_tran_si_dir        = 1'b0;  // SI is input only
  assign port_tran_sck           = 1'bz;
  assign port_tran_sck_dir       = 1'b0;  // clock direction can change
  assign port_tran_sd            = 1'bz;
  assign port_tran_sd_dir        = 1'b0;  // SD is input and not used

  // tie off the rest of the pins we are not using
  assign cram0_a                 = 'h0;
  assign cram0_dq                = {16{1'bZ}};
  assign cram0_clk               = 0;
  assign cram0_adv_n             = 1;
  assign cram0_cre               = 0;
  assign cram0_ce0_n             = 1;
  assign cram0_ce1_n             = 1;
  assign cram0_oe_n              = 1;
  assign cram0_we_n              = 1;
  assign cram0_ub_n              = 1;
  assign cram0_lb_n              = 1;

  assign cram1_a                 = 'h0;
  assign cram1_dq                = {16{1'bZ}};
  assign cram1_clk               = 0;
  assign cram1_adv_n             = 1;
  assign cram1_cre               = 0;
  assign cram1_ce0_n             = 1;
  assign cram1_ce1_n             = 1;
  assign cram1_oe_n              = 1;
  assign cram1_we_n              = 1;
  assign cram1_ub_n              = 1;
  assign cram1_lb_n              = 1;

  assign sram_a                  = 'h0;
  assign sram_dq                 = {16{1'bZ}};
  assign sram_oe_n               = 1;
  assign sram_we_n               = 1;
  assign sram_ub_n               = 1;
  assign sram_lb_n               = 1;

  assign dbg_tx                  = 1'bZ;
  assign user1                   = 1'bZ;
  assign aux_scl                 = 1'bZ;
  assign vpll_feed               = 1'bZ;

  // for bridge write data, we just broadcast it to all bus devices
  // for bridge read data, we have to mux it
  // add your own devices here
  always @(*) begin
    casex (bridge_addr)
      default: begin
        bridge_rd_data <= 0;
      end
      32'hF8xxxxxx: begin
        bridge_rd_data <= cmd_bridge_rd_data;
      end
    endcase

    if (bridge_addr[31:28] == 4'h2) begin
      bridge_rd_data <= sd_read_data;
    end else if (bridge_addr[31:28] == 4'h4) begin
      bridge_rd_data <= save_state_bridge_read_data;
    end
  end

  always @(posedge clk_74a) begin
    if (fds_eject_ticks != 0) fds_eject_ticks <= fds_eject_ticks - 1'b1;
    if (reset_delay > 0) begin
      reset_delay <= reset_delay - 1;
    end

    if (bridge_wr) begin
      casex (bridge_addr)
        32'h050: begin
          reset_delay <= 32'h100000;
        end
        // 32'h054: begin
        //   region <= bridge_wr_data[1:0];
        // end
        32'h200: begin
          hide_overscan <= bridge_wr_data[0];
        end
        32'h204: begin
          mask_vid_edges <= bridge_wr_data[1:0];
        end
        32'h208: begin
          allow_extra_sprites <= bridge_wr_data[0];
        end
        32'h20C: begin
          selected_palette <= bridge_wr_data[2:0];
        end
        32'h210: begin
          square_pixels <= bridge_wr_data[0];
        end
        32'h214: begin
          composite_blend_mode <= bridge_wr_data[3:0];
        end
        32'h300: begin
          multitap_enabled <= bridge_wr_data[0];
        end
        32'h304: begin
          lightgun_enabled <= bridge_wr_data[0];
        end
        32'h308: begin
          lightgun_dpad_aim_speed <= bridge_wr_data[7:0];
        end
        32'h30C: begin
          swap_controllers <= bridge_wr_data[0];
        end
        32'h310: begin
          turbo_speed <= bridge_wr_data[2:0];
        end
        32'h314: begin
          tilt_percent <= bridge_wr_data[7:0];
        end
        32'h320: fds_eject_ticks <= 24'hffffff;
        32'h324: fds_manual_swap <= bridge_wr_data[0];
        32'h328: fds_fast_load <= bridge_wr_data[0];
      endcase
    end
  end

  //
  // host/target command handler
  //
  wire reset_n;  // driven by host commands, can be used as core-wide reset
  wire [31:0] cmd_bridge_rd_data;

  // bridge host commands
  // synchronous to clk_74a
  wire status_boot_done = pll_core_locked;
  wire status_setup_done = pll_core_locked;  // rising edge triggers a target command
  wire status_running = reset_n;  // we are running as soon as reset_n goes high

  wire dataslot_requestread;
  wire [15:0] dataslot_requestread_id;
  wire dataslot_requestread_ack;
  wire dataslot_requestread_ok = 1;

  wire dataslot_requestwrite;
  wire [15:0] dataslot_requestwrite_id;
  wire dataslot_requestwrite_ack;
  wire dataslot_requestwrite_ok = 1;

  wire dataslot_allcomplete;

  // TODO: Use mapper_has_savestate (and sync it)
  wire mapper_state_capable_s;
  synch_3 #(.WIDTH(1)) state_capability_s (.i(mapper_has_savestate), .o(mapper_state_capable_s), .clk(clk_74a), .rise(), .fall());
  wire savestate_supported = mapper_state_capable_s;
  wire [31:0] savestate_addr = 32'h40000000;
  wire [31:0] savestate_size = 32'h143308;
  // Add buffer of 0x1000 for extra data that we'll just discard on loading
  wire [31:0] savestate_maxloadsize = savestate_size + 32'h1000;

  wire savestate_start;
  wire savestate_start_ack;
  wire savestate_start_busy;
  wire savestate_start_ok;
  wire savestate_start_err;

  wire savestate_load;
  wire savestate_load_ack;
  wire savestate_load_busy;
  wire savestate_load_ok;
  wire savestate_load_err;

  core_bridge_cmd icb (

      .clk    (clk_74a),
      .reset_n(reset_n),

      .bridge_endian_little(bridge_endian_little),
      .bridge_addr         (bridge_addr),
      .bridge_rd           (bridge_rd),
      .bridge_rd_data      (cmd_bridge_rd_data),
      .bridge_wr           (bridge_wr),
      .bridge_wr_data      (bridge_wr_data),

      .status_boot_done (status_boot_done),
      .status_setup_done(status_setup_done),
      .status_running   (status_running),

      .dataslot_requestread    (dataslot_requestread),
      .dataslot_requestread_id (dataslot_requestread_id),
      .dataslot_requestread_ack(dataslot_requestread_ack),
      .dataslot_requestread_ok (dataslot_requestread_ok),

      .dataslot_requestwrite    (dataslot_requestwrite),
      .dataslot_requestwrite_id (dataslot_requestwrite_id),
      .dataslot_requestwrite_ack(dataslot_requestwrite_ack),
      .dataslot_requestwrite_ok (dataslot_requestwrite_ok),

      .dataslot_allcomplete(dataslot_allcomplete),

      .savestate_supported  (savestate_supported),
      .savestate_addr       (savestate_addr),
      .savestate_size       (savestate_size),
      .savestate_maxloadsize(savestate_maxloadsize),

      .savestate_start     (savestate_start),
      .savestate_start_ack (savestate_start_ack),
      .savestate_start_busy(savestate_start_busy),
      .savestate_start_ok  (savestate_start_ok),
      .savestate_start_err (savestate_start_err),

      .savestate_load     (savestate_load),
      .savestate_load_ack (savestate_load_ack),
      .savestate_load_busy(savestate_load_busy),
      .savestate_load_ok  (savestate_load_ok),
      .savestate_load_err (savestate_load_err),

      .datatable_addr(datatable_addr),
      .datatable_wren(datatable_wren),
      .datatable_data(datatable_data),
      .datatable_q   (datatable_q)
  );

  // bridge data slot access

  reg [9:0] datatable_addr;
  reg datatable_wren;
  reg [31:0] datatable_data;
  wire [31:0] datatable_q;

  reg is_downloading = 0;
  wire save_transfer_s, save_loading_s, save_memory_ready;
  save_transfer_controller persistent_transfer (
      .clk_74a(clk_74a), .clk_ppu_21_47(clk_ppu_21_47),
      .clock_locked(pll_core_locked),
      .requestread(dataslot_requestread), .requestread_id(dataslot_requestread_id),
      .requestwrite(dataslot_requestwrite), .requestwrite_id(dataslot_requestwrite_id),
      .requestread_ack(dataslot_requestread_ack), .requestwrite_ack(dataslot_requestwrite_ack),
      .allcomplete(dataslot_allcomplete), .memory_ready(save_memory_ready),
      .active(save_transfer_s), .loading(save_loading_s)
  );

  wire ioctl_download = is_downloading && dataslot_requestwrite_id == 0;
  wire palette_download = is_downloading && dataslot_requestwrite_id == 11;

  wire has_save;
  wire [31:0] save_size;

  always @(posedge clk_74a) begin
    if (dataslot_requestwrite) is_downloading <= 1;
    else if (dataslot_allcomplete) is_downloading <= 0;
  end

  always @(posedge clk_74a or negedge pll_core_locked) begin
    if (~pll_core_locked) begin
      datatable_addr <= 0;
      datatable_data <= 0;
      datatable_wren <= 0;
    end else begin
      // Write sram size
      datatable_wren <= 1;
      datatable_data <= has_save ? save_size : 32'h0;
      // Data slot index 1, not id 1
      datatable_addr <= 1 * 2 + 1;
    end
  end

  // Data Loader 8
  wire ioctl_wr;
  wire [7:0] ioctl_dout;
  wire [27:0] ioctl_addr;

  data_loader #(
      .ADDRESS_MASK_UPPER_4(4'h1)
  ) data_loader (
      .clk_74a(clk_74a),
      .clk_memory(clk_ppu_21_47),

      .bridge_wr(bridge_wr),
      .bridge_endian_little(bridge_endian_little),
      .bridge_addr(bridge_addr),
      .bridge_wr_data(bridge_wr_data),

      .write_en  (ioctl_wr),
      .write_addr(ioctl_addr),  // Unused
      .write_data(ioctl_dout)
  );

  wire [31:0] sd_read_data;

  wire sd_buff_wr;
  wire sd_buff_rd;

  wire [18:0] sd_buff_addr_in;
  wire [18:0] sd_buff_addr_out;

  wire [18:0] sd_buff_addr = sd_buff_wr ? sd_buff_addr_in : sd_buff_addr_out;

  wire [7:0] sd_buff_din;
  wire [7:0] sd_buff_dout;

  data_unloader #(
      .ADDRESS_MASK_UPPER_4(4'h2),
      .ADDRESS_SIZE(19),
      .READ_MEM_CLOCK_DELAY(14)
  ) save_data_unloader (
      .clk_74a(clk_74a),
      .clk_memory(clk_85_9),

      .bridge_rd(bridge_rd),
      .bridge_endian_little(bridge_endian_little),
      .bridge_addr(bridge_addr),
      .bridge_rd_data(sd_read_data),

      .read_en  (sd_buff_rd),
      .read_addr(sd_buff_addr_out),
      .read_data(sd_buff_din)
  );

  data_loader #(
      .ADDRESS_MASK_UPPER_4(4'h2),
      .ADDRESS_SIZE(19),
      .WRITE_MEM_CLOCK_DELAY(16),
      .WRITE_MEM_EN_CYCLE_LENGTH(8)
  ) save_data_loader (
      .clk_74a(clk_74a),
      .clk_memory(clk_85_9),

      .bridge_wr(bridge_wr),
      .bridge_endian_little(bridge_endian_little),
      .bridge_addr(bridge_addr),
      .bridge_wr_data(bridge_wr_data),

      .write_en  (sd_buff_wr),
      .write_addr(sd_buff_addr_in),
      .write_data(sd_buff_dout)
  );

  // Save states
  // Save state unloader
  wire ss_busy;
  wire [63:0] ss_din;
  wire [63:0] ss_dout;
  wire [25:0] ss_addr;
  wire ss_rnw;
  wire ss_req;
  wire [7:0] ss_be;
  wire ss_ack;

  wire ss_save;
  wire ss_load;
  wire ss_load_done;

  wire mapper_has_savestate;
  wire [31:0] save_state_bridge_read_data;

  save_state_controller save_state_controller (
      .clk_74a(clk_74a),
      .clk_mem_85_9(clk_85_9),
      .clk_ppu_21_47(clk_ppu_21_47),

      // APF
      .bridge_wr(bridge_wr),
      .bridge_rd(bridge_rd),
      .bridge_endian_little(bridge_endian_little),
      .bridge_addr(bridge_addr),
      .bridge_wr_data(bridge_wr_data),
      .save_state_bridge_read_data(save_state_bridge_read_data),

      // APF Save States
      .savestate_load(savestate_load),
      .savestate_load_ack_s(savestate_load_ack),
      .savestate_load_busy_s(savestate_load_busy),
      .savestate_load_ok_s(savestate_load_ok),
      .savestate_load_err_s(savestate_load_err),

      .savestate_start(savestate_start),
      .savestate_start_ack_s(savestate_start_ack),
      .savestate_start_busy_s(savestate_start_busy),
      .savestate_start_ok_s(savestate_start_ok),
      .savestate_start_err_s(savestate_start_err),

      // Save States Manager
      .ss_save(ss_save),
      .ss_load(ss_load),

      .ss_din (ss_din),
      .ss_dout(ss_dout),
      .ss_addr(ss_addr),
      .ss_rnw (ss_rnw),
      .ss_req (ss_req),
      .ss_be  (ss_be),
      .ss_ack (ss_ack),

      .ss_busy(ss_busy),
      .ss_load_done(ss_load_done)
  );

  // Core

  wire [15:0] cont1_key_s;
  wire [15:0] cont2_key_s;
  wire [15:0] cont3_key_s;
  wire [15:0] cont4_key_s;
  wire [31:0] cont1_joy_s;

  synch_3 #(
      .WIDTH(32)
  ) cont1_s (
      cont1_key,
      cont1_key_s,
      clk_ppu_21_47
  );

  synch_3 #(
      .WIDTH(32)
  ) cont2_s (
      cont2_key,
      cont2_key_s,
      clk_ppu_21_47
  );

  synch_3 #(
      .WIDTH(32)
  ) cont3_s (
      cont3_key,
      cont3_key_s,
      clk_ppu_21_47
  );

  synch_3 #(
      .WIDTH(32)
  ) cont4_s (
      cont4_key,
      cont4_key_s,
      clk_ppu_21_47
  );

  synch_3 #(
      .WIDTH(32)
  ) joy1_s (
      cont1_joy,
      cont1_joy_s,
      clk_ppu_21_47
  );

  // Settings
  reg [1:0] region = 0;

  reg hide_overscan = 0;
  reg [1:0] mask_vid_edges = 0;
  reg square_pixels = 0;
  reg [3:0] composite_blend_mode = 0;
  reg allow_extra_sprites = 0;
  reg [2:0] selected_palette = 0;
  wire external_reset = reset_delay > 0;

  reg [23:0] fds_eject_ticks = 0;
  reg fds_manual_swap = 0;
  reg fds_fast_load = 0;
  wire [2:0] fds_controls;
  // Composite Blend 9 and 10 are the TV Signal modes (NTSC only).
  wire tv_signal_mode = (composite_blend_mode == 4'd9 || composite_blend_mode == 4'd10) &&
                        region == 2'b0;
  wire tv_signal_premium = composite_blend_mode == 4'd10;
  wire tv_signal_ppu;
  synch_3 #(.WIDTH(1)) tv_signal_ppu_s (
      .i(tv_signal_mode), .o(tv_signal_ppu), .clk(clk_ppu_21_47), .rise(), .fall()
  );
  wire [1:0] tv_signal_vid;
  synch_3 #(.WIDTH(2)) tv_signal_vid_s (
      .i({tv_signal_mode, tv_signal_premium}), .o(tv_signal_vid), .clk(clk_vid_42_95),
      .rise(), .fall()
  );
  synch_3 #(.WIDTH(3)) fds_settings_s (
      .i({(fds_eject_ticks != 0), ~fds_manual_swap, fds_fast_load}),
      .o(fds_controls), .clk(clk_ppu_21_47), .rise(), .fall()
  );
  reg multitap_enabled = 0;
  reg lightgun_enabled = 0;
  reg [7:0] lightgun_dpad_aim_speed = 0;
  reg [7:0] tilt_percent = 0;  // see tilt_aim.sv

  reg [2:0] turbo_speed = 0;
  reg swap_controllers = 0;

  wire [1:0] region_s;

  wire hide_overscan_s;
  wire [1:0] mask_vid_edges_s;
  wire square_pixels_s;
  wire allow_extra_sprites_s;
  wire [2:0] selected_palette_s;
  wire external_reset_s;

  wire multitap_enabled_s;
  wire lightgun_enabled_s;
  wire [7:0] lightgun_dpad_aim_speed_s;

  wire [2:0] turbo_speed_s;
  wire swap_controllers_s;

  synch_3 #(
      .WIDTH(24)
  ) settings_s (
      {
        region,
        hide_overscan,
        mask_vid_edges,
        square_pixels,
        allow_extra_sprites,
        selected_palette,
        external_reset,
        multitap_enabled,
        lightgun_enabled,
        lightgun_dpad_aim_speed,
        turbo_speed,
        swap_controllers
      },
      {
        region_s,
        hide_overscan_s,
        mask_vid_edges_s,
        square_pixels_s,
        allow_extra_sprites_s,
        selected_palette_s,
        external_reset_s,
        multitap_enabled_s,
        lightgun_enabled_s,
        lightgun_dpad_aim_speed_s,
        turbo_speed_s,
        swap_controllers_s
      },
      clk_ppu_21_47
  );

  reg [1:0] prev_region = 0;

  always @(posedge clk_ppu_21_47) begin
    prev_region <= region_s;
  end

  reg [31:0] reset_delay = 0;

  wire hide_overscan_with_region = hide_overscan_s && region_s == 2'b0;

  //
  // Zapper aim from the tilt sensor of an EverDrive GBA PRO
  //
  // With Use Zapper on and Tilt Sensitivity above 0, edgba_bridge powers up the cart's sensor
  // emulation through the cartridge slot: it launches /pocketsensor.gba from the
  // cart's microSD with tilt enabled, then reads the tilt registers. The game
  // itself still loads from the Pocket's SD card. Only the standard image,
  // which has the mappers of the Zapper games, includes the bridge.
  //
  wire [7:0] tilt_percent_s;
  synch_3 #(.WIDTH(8)) tilt_percent_sync (
      .i(tilt_percent), .o(tilt_percent_s), .clk(clk_ppu_21_47), .rise(), .fall()
  );

  wire        tilt_valid_s;
  wire [11:0] tilt_x_s, tilt_y_s;

`ifdef POCKET_SENSOR_CART
  // Settings writes and reset_n are in the clk_74a domain, like the bridge.
  // The supervisor starts the bridge after Pocket has started the core and
  // powered the slot, and releases the slot if no cart answers.
  wire        edb_enable, edb_good;
  wire        edb_own = edb_enable;

  wire [15:0] edb_ad_out;
  wire        edb_ad_oe;
  wire [7:0]  edb_ahi_out;
  wire        edb_ahi_oe;
  wire        edb_cs_n, edb_rd_n, edb_wr_n, edb_cs2_n, edb_phi;
  wire        edb_tilt_valid, edb_tilt_update;
  wire [11:0] edb_tilt_x, edb_tilt_y;

  tilt_supervisor tilt_supervisor (
      .clk   (clk_74a),
      .want  (tilt_percent != 8'd0 && lightgun_enabled && reset_n),
      .update(edb_tilt_update),
      .x     (edb_tilt_x),
      .y     (edb_tilt_y),
      .enable(edb_enable),
      .good  (edb_good)
  );

  edgba_bridge edb (
      .clk        (clk_74a),
      .enable     (edb_enable),
      .auto_setup (1'b1),
      .cfg_tilt   (1'b1),
      .cfg_gyro   (1'b0),
      .diag       (1'b0),
      .host_req   (1'b0),
      .host_rnw   (1'b1),
      .host_addr  (8'h00),
      .host_wdata (16'h0000),
      .host_ack   (),
      .host_rdata (),
      .ready      (),
      .gave_up    (),
      .gpio_fwd   (),
      .tilt_x     (edb_tilt_x),
      .tilt_y     (edb_tilt_y),
      .tilt_valid (edb_tilt_valid),
      .tilt_update(edb_tilt_update),
      .ad_out     (edb_ad_out),
      .ad_oe      (edb_ad_oe),
      .ad_in      ({cart_tran_bank2, cart_tran_bank3}),
      .ahi_out    (edb_ahi_out),
      .ahi_oe     (edb_ahi_oe),
      .ahi_in     (cart_tran_bank1),
      .cs_n       (edb_cs_n),
      .rd_n       (edb_rd_n),
      .wr_n       (edb_wr_n),
      .cs2_n      (edb_cs2_n),
      .phi        (edb_phi)
  );

  edgba_tilt_cdc edb_tilt_cdc (
      .clk_br (clk_74a),
      .update (edb_good),
      .valid  (edb_tilt_valid),
      .x      (edb_tilt_x),
      .y      (edb_tilt_y),
      .clk_dst(clk_ppu_21_47),
      .valid_s(tilt_valid_s),
      .x_s    (tilt_x_s),
      .y_s    (tilt_y_s)
  );

  // GBA cartridge bus while the bridge owns the slot: AD[15:0] = bank2:bank3,
  // A[23:16] = bank1, bank0 = {PHI, /WR, /RD, /CS}, pin30 = /CS2.
  // Otherwise the pins stay as in the other images.
  // Directions are 0:IN, 1:OUT.
  assign cart_tran_bank3         = edb_own && edb_ad_oe ? edb_ad_out[7:0] : 8'hzz;
  assign cart_tran_bank3_dir     = edb_own && edb_ad_oe;
  assign cart_tran_bank2         = edb_own && edb_ad_oe ? edb_ad_out[15:8] : 8'hzz;
  assign cart_tran_bank2_dir     = edb_own && edb_ad_oe;
  assign cart_tran_bank1         = edb_own && edb_ahi_oe ? edb_ahi_out : 8'hzz;
  assign cart_tran_bank1_dir     = edb_own && edb_ahi_oe;
  assign cart_tran_bank0         = edb_own ? {edb_phi, edb_wr_n, edb_rd_n, edb_cs_n} : 4'hf;
  assign cart_tran_bank0_dir     = 1'b1;
  assign cart_tran_pin30         = edb_own ? edb_cs2_n : 1'b0;
  assign cart_tran_pin30_dir     = edb_own ? 1'b1 : 1'bz;
  assign cart_pin30_pwroff_reset = edb_own;
`else
  assign tilt_valid_s = 1'b0;
  assign tilt_x_s     = 12'h3C0;
  assign tilt_y_s     = 12'h3C0;

  // cart is unused, so set all level translators accordingly
  // directions are 0:IN, 1:OUT
  assign cart_tran_bank3         = 8'hzz;
  assign cart_tran_bank3_dir     = 1'b0;
  assign cart_tran_bank2         = 8'hzz;
  assign cart_tran_bank2_dir     = 1'b0;
  assign cart_tran_bank1         = 8'hzz;
  assign cart_tran_bank1_dir     = 1'b0;
  assign cart_tran_bank0         = 4'hf;
  assign cart_tran_bank0_dir     = 1'b1;
  assign cart_tran_pin30         = 1'b0;  // reset or cs2, we let the hw control it by itself
  assign cart_tran_pin30_dir     = 1'bz;
  assign cart_pin30_pwroff_reset = 1'b0;  // hardware can control this
`endif
  assign cart_tran_pin31         = 1'bz;  // input
  assign cart_tran_pin31_dir     = 1'b0;  // input

  wire       tilt_aim_active;
  wire [7:0] tilt_aim_x, tilt_aim_y;

  wire v_blank;

  // The D-pad shifts the aim; the right trigger recentres it.
  tilt_aim tilt_aim (
      .clk     (clk_ppu_21_47),
      .percent (tilt_percent_s),
      .valid   (tilt_valid_s & lightgun_enabled_s),
      .tilt_x  (tilt_x_s),
      .tilt_y  (tilt_y_s),
      .recenter(cont1_key_s[9]),
      .frame   (v_blank),
      .dpad_up   (cont1_key_s[0]),
      .dpad_down (cont1_key_s[1]),
      .dpad_left (cont1_key_s[2]),
      .dpad_right(cont1_key_s[3]),
      .dpad_speed(lightgun_dpad_aim_speed_s),
      .active  (tilt_aim_active),
      .aim_x   (tilt_aim_x),
      .aim_y   (tilt_aim_y)
  );

  wire       zapper_shown;
  wire [7:0] zapper_x;
  wire [8:0] zapper_y;

  // Cheats: the loader writes the codes before the game starts.
  wire cheats_enabled, gg_reset;
  wire [128:0] gg_code;
  cheat_codes cheat_codes (
      .clk_74a(clk_74a),
      .bridge_wr(bridge_wr),
      .bridge_addr(bridge_addr),
      .bridge_wr_data(bridge_wr_data),
      .clk(clk_ppu_21_47),
      .gg_reset(gg_reset),
      .gg_code(gg_code),
      .enabled(cheats_enabled)
  );

  nes_top nes (
      .clk_74a(clk_74a),
      .clk_ppu_21_47(clk_ppu_21_47),
      .clk_85_9(clk_85_9),
      .clock_locked(pll_core_locked),

      .sys_type(region_s),

      // Control
      // Region changed, reset
      .external_reset(external_reset_s || prev_region != region_s || pll_reset),

      // Input
      .p1_button_a(cont1_key_s[4]),
      .p1_button_b(cont1_key_s[5]),
      .p1_button_a_turbo(cont1_key_s[6]),
      .p1_button_b_turbo(cont1_key_s[7]),
      .p1_button_start(cont1_key_s[15]),
      .p1_button_select(cont1_key_s[14]),
      .p1_dpad_up(cont1_key_s[0]),
      .p1_dpad_down(cont1_key_s[1]),
      .p1_dpad_left(cont1_key_s[2]),
      .p1_dpad_right(cont1_key_s[3]),

      .p1_lstick_x(cont1_joy_s[7:0]),
      .p1_lstick_y(cont1_joy_s[15:8]),

      .p2_button_a(cont2_key_s[4]),
      .p2_button_b(cont2_key_s[5]),
      .p2_button_a_turbo(cont2_key_s[6]),
      .p2_button_b_turbo(cont2_key_s[7]),
      .p2_button_start(cont2_key_s[15]),
      .p2_button_select(cont2_key_s[14]),
      .p2_dpad_up(cont2_key_s[0]),
      .p2_dpad_down(cont2_key_s[1]),
      .p2_dpad_left(cont2_key_s[2]),
      .p2_dpad_right(cont2_key_s[3]),

      .p3_button_a(cont3_key_s[4]),
      .p3_button_b(cont3_key_s[5]),
      .p3_button_a_turbo(cont3_key_s[6]),
      .p3_button_b_turbo(cont3_key_s[7]),
      .p3_button_start(cont3_key_s[15]),
      .p3_button_select(cont3_key_s[14]),
      .p3_dpad_up(cont3_key_s[0]),
      .p3_dpad_down(cont3_key_s[1]),
      .p3_dpad_left(cont3_key_s[2]),
      .p3_dpad_right(cont3_key_s[3]),

      .p4_button_a(cont4_key_s[4]),
      .p4_button_b(cont4_key_s[5]),
      .p4_button_a_turbo(cont4_key_s[6]),
      .p4_button_b_turbo(cont4_key_s[7]),
      .p4_button_start(cont4_key_s[15]),
      .p4_button_select(cont4_key_s[14]),
      .p4_dpad_up(cont4_key_s[0]),
      .p4_dpad_down(cont4_key_s[1]),
      .p4_dpad_left(cont4_key_s[2]),
      .p4_dpad_right(cont4_key_s[3]),

      // Settings
      .hide_overscan(hide_overscan_with_region),
      .mask_vid_edges(mask_vid_edges_s),
      .allow_extra_sprites(allow_extra_sprites_s),
      .selected_palette(selected_palette_s),

      .multitap_enabled(multitap_enabled_s),
      .lightgun_enabled(lightgun_enabled_s),
      .lightgun_dpad_aim_speed(lightgun_dpad_aim_speed_s),
      .tilt_aim_active(tilt_aim_active),
      .tilt_aim_x(tilt_aim_x),
      .tilt_aim_y(tilt_aim_y),
      .zapper_shown(zapper_shown),
      .zapper_x(zapper_x),
      .zapper_y(zapper_y),
      .cheats_enabled(cheats_enabled),
      .gg_reset(gg_reset),
      .gg_code(gg_code),

      .turbo_speed(turbo_speed_s),
      .swap_controllers(swap_controllers_s),
      .fds_eject_button(fds_controls[2] | cont1_key_s[8]),
      .fds_auto_swap(fds_controls[1]),
      .fds_fast_load(fds_controls[0]),
      .save_transfer_active(save_transfer_s),
      .save_transfer_loading(save_loading_s),
      .save_memory_ready(save_memory_ready),

      // APF
      .ioctl_wr(ioctl_wr),
      .ioctl_addr(ioctl_addr),
      .ioctl_dout(ioctl_dout),
      .ioctl_download(ioctl_download),

      .palette_download(palette_download),
      .is_downloading  (is_downloading),

      // Save data
      .has_save(has_save),
      .save_size(save_size),
      .sd_buff_wr(sd_buff_wr),
      .sd_buff_rd(sd_buff_rd),
      .sd_buff_addr(sd_buff_addr),
      .sd_buff_din(sd_buff_din),
      .sd_buff_dout(sd_buff_dout),

      // Save states
      .mapper_has_savestate(mapper_has_savestate),
      .ss_save(ss_save),
      .ss_load(ss_load),
      .ss_load_done(ss_load_done),

      .ss_busy(ss_busy),

      .ss_din (ss_din),
      .ss_dout(ss_dout),
      .ss_addr(ss_addr),
      .ss_rnw (ss_rnw),
      .ss_req (ss_req),
      .ss_be  (ss_be),
      .ss_ack (ss_ack),

      // SDRAM
      .dram_a(dram_a),
      .dram_ba(dram_ba),
      .dram_dq(dram_dq),
      .dram_dqm(dram_dqm),
      .dram_clk(dram_clk),
      .dram_cke(dram_cke),
      .dram_ras_n(dram_ras_n),
      .dram_cas_n(dram_cas_n),
      .dram_we_n(dram_we_n),

      // Video
      .HBlank (h_blank),
      .VBlank (v_blank),
      .HSync  (video_hs_nes),
      .VSync  (video_vs_nes),
      .video_r(video_rgb_nes[23:16]),
      .video_g(video_rgb_nes[15:8]),
      .video_b(video_rgb_nes[7:0]),
      .tv_signal(tv_signal_ppu),
      .composite_a(composite_a),
      .composite_b(composite_b),

      .audio(audio)
  );

  // Video

  wire h_blank;
  wire video_hs_nes;
  wire video_vs_nes;
  wire [23:0] video_rgb_nes;
  wire signed [23:0] composite_a;
  wire signed [23:0] composite_b;

  // All nine modes delay RGB, blanking and sync together before Pocket metadata.
  // Filter from snckrz/openfpga-NES-Analogizer v0.2.0-rc.2 (5afb6390).
  wire [3:0] composite_blend_video;
  synch_3 #(.WIDTH(4)) composite_settings_s (
      .i(tv_signal_mode ? 4'd0 : composite_blend_mode), .o(composite_blend_video),
      .clk(clk_video_5_37), .rise(), .fall()
  );
  wire [23:0] video_rgb_composite_raw;
  wire filtered_hblank_raw, filtered_vblank_raw, filtered_hsync_raw, filtered_vsync_raw;
  reg [23:0] video_rgb_composite = 24'h000000;
  reg filtered_hblank = 1'b1;
  reg filtered_vblank = 1'b1;
  reg filtered_hsync = 1'b0;
  reg filtered_vsync = 1'b0;
  // Register the PAL line-buffer output and all timing signals together.
  always @(posedge clk_video_5_37) begin
    video_rgb_composite <= video_rgb_composite_raw;
    filtered_hblank <= filtered_hblank_raw;
    filtered_vblank <= filtered_vblank_raw;
    filtered_hsync <= filtered_hsync_raw;
    filtered_vsync <= filtered_vsync_raw;
  end
  composite_blend pocket_composite_blend (
      .clk(clk_video_5_37), .mode(composite_blend_video),
      .hblank_in(h_blank), .vblank_in(v_blank),
      .hsync_in(video_hs_nes), .vsync_in(video_vs_nes),
      .dotclk_in(1'b0), .interlace_in(1'b0), .rgb_in(video_rgb_nes),
      .rgb_out(video_rgb_composite_raw),
      .hblank_out(filtered_hblank_raw), .vblank_out(filtered_vblank_raw),
      .hsync_out(filtered_hsync_raw), .vsync_out(filtered_vsync_raw), .dotclk_out()
  );

  reg video_de_reg;
  reg video_hs_reg;
  reg video_vs_reg;
  reg [23:0] video_rgb_reg;


  reg hs_prev;
  reg [2:0] hs_delay;
  reg vs_prev;
  reg de_prev;

  wire de = ~(filtered_hblank || filtered_vblank);
  wire [23:0] video_slot_rgb = {9'b0, hide_overscan_with_region, square_pixels_s, 10'b0, 3'b0};

  always @(posedge clk_video_5_37) begin
    video_hs_reg  <= 0;
    video_de_reg  <= 0;
    video_rgb_reg <= 24'h0;

    if (de) begin
      video_de_reg  <= 1;

      video_rgb_reg <= video_rgb_composite;
    end else if (de_prev && ~de) begin
      video_rgb_reg <= video_slot_rgb;
    end

    if (hs_delay > 0) begin
      hs_delay <= hs_delay - 1;
    end

    if (hs_delay == 1) begin
      video_hs_reg <= 1;
    end

    if (~hs_prev && filtered_hsync) begin
      // HSync went high. Delay by 3 cycles to prevent overlapping with VSync
      hs_delay <= 7;
    end

    // Set VSync to be high for a single cycle on the rising edge of the VSync coming out of the core
    video_vs_reg <= ~vs_prev && filtered_vsync;
    hs_prev <= filtered_hsync;
    vs_prev <= filtered_vsync;
    de_prev <= de;
  end

  // Pocket video runs at 42.95 MHz, eight clocks per NES dot. The RGB modes
  // above produce one output word per 5.37 MHz cycle; the cycle after each
  // 5.37 MHz edge latches it and SKIP drops the other seven, so Pocket still
  // receives 256 pixels per line. The TV Signal modes produce two pixels per
  // dot from the composite decoder on this clock.
  reg rgb_word_toggle = 1'b0;
  always @(posedge clk_video_5_37) rgb_word_toggle <= ~rgb_word_toggle;
  reg rgb_word_toggle_prev = 1'b0;
  always @(posedge clk_vid_42_95) rgb_word_toggle_prev <= rgb_word_toggle;
  wire rgb_word_strobe = rgb_word_toggle ^ rgb_word_toggle_prev;

  wire tv_strobe, tv_de, tv_hs, tv_vs;
  wire [23:0] tv_rgb;
  // The Zapper position changes at most once per frame; tv_signal takes it
  // at VS.
  wire       zapper_shown_vid;
  wire [7:0] zapper_x_vid;
  wire [8:0] zapper_y_vid;
  synch_3 #(.WIDTH(18)) zapper_vid_s (
      .i({zapper_shown, zapper_x, zapper_y}), .o({zapper_shown_vid, zapper_x_vid, zapper_y_vid}),
      .clk(clk_vid_42_95), .rise(), .fall()
  );

  tv_signal tv_signal (
      .clk_ppu(clk_ppu_21_47),
      .clk_vid(clk_vid_42_95),
      .reset(~pll_core_locked),
      .composite_a(composite_a),
      .composite_b(composite_b),
      .premium(tv_signal_vid[0]),
      .hide_overscan(hide_overscan_with_region),
      .slot_rgb({8'b0, 1'b1, hide_overscan_with_region, square_pixels_s, 10'b0, 3'b0}),
      .reticle_shown(zapper_shown_vid),
      .reticle_x(zapper_x_vid),
      .reticle_y(zapper_y_vid),
      .strobe(tv_strobe),
      .de(tv_de),
      .hs(tv_hs),
      .vs(tv_vs),
      .rgb(tv_rgb)
  );

  pocket_video_out pocket_video_out (
      .clk(clk_vid_42_95),
      .select_b(tv_signal_vid[1]),
      .a_strobe(rgb_word_strobe),
      .a_de(video_de_reg),
      .a_hs(video_hs_reg),
      .a_vs(video_vs_reg),
      .a_rgb(video_rgb_reg),
      .b_strobe(tv_strobe),
      .b_de(tv_de),
      .b_hs(tv_hs),
      .b_vs(tv_vs),
      .b_rgb(tv_rgb),
      .de(video_de),
      .hs(video_hs),
      .vs(video_vs),
      .skip(video_skip),
      .rgb(video_rgb)
  );

  assign video_rgb_clock = clk_vid_42_95;
  assign video_rgb_clock_90 = clk_vid_42_95_90deg;

  // Sound

  wire [15:0] audio;

  reg  [15:0] audio_buffer = 0;

  // Buffer audio to have better fitting on audio route
  always @(posedge clk_ppu_21_47) begin
    audio_buffer <= audio;
  end

  audio_mixer #(
      .DW(16),
      .STEREO(0)
  ) audio_mixer (
      .clk_74b  (clk_74b),
      .clk_audio(clk_ppu_21_47),

      // .reset()

      .vol_att(0),
      .mix(0),

      .is_signed(0),
      .core_l(audio_buffer),
      .core_r(audio_buffer),

      .audio_mclk(audio_mclk),
      .audio_lrck(audio_lrck),
      .audio_dac (audio_dac)
  );

  ///////////////////////////////////////////////

  wire clk_85_9;
  wire clk_ppu_21_47;
  wire clk_video_5_37;
  wire clk_vid_42_95;
  wire clk_vid_42_95_90deg;

  // wire [63:0] reconfig_to_pll;
  // wire [63:0] reconfig_from_pll;

  wire pll_core_locked;

  reg  pll_reset = 0;

  mf_pllbase mp1 (
      .refclk(clk_74a),
      .rst   (pll_reset),
      // .rst(0),

      .outclk_0(clk_85_9),
      .outclk_1(clk_ppu_21_47),
      .outclk_2(clk_video_5_37),
      .outclk_3(clk_vid_42_95),
      .outclk_4(clk_vid_42_95_90deg),

      // .reconfig_to_pll  (reconfig_to_pll),
      // .reconfig_from_pll(reconfig_from_pll),

      .locked(pll_core_locked)
  );

  // See https://github.com/agg23/openfpga-NES/issues/26

  // wire        cfg_waitrequest;
  // reg         cfg_write;
  // reg  [ 5:0] cfg_address;
  // reg  [31:0] cfg_data;

  // pll_reconfig pll_reconfig (
  //     .mgmt_clk(clk_74a),
  //     .mgmt_reset(0),
  //     .mgmt_waitrequest(cfg_waitrequest),
  //     .mgmt_read(0),
  //     .mgmt_readdata(),
  //     .mgmt_write(cfg_write),
  //     .mgmt_address(cfg_address),
  //     .mgmt_writedata(cfg_data),
  //     .reconfig_to_pll(reconfig_to_pll),
  //     .reconfig_from_pll(reconfig_from_pll)
  // );

  // wire pal = region != 0;

  // reg prev_pal = 0;
  // reg write_pal = 0;

  // reg [3:0] state = 0;

  // reg prev_pll_core_locked = 0;
  // reg [19:0] pll_reset_delay = 0;

  // always @(posedge clk_74a) begin
  //   prev_pal <= pal;
  //   prev_pll_core_locked <= pll_core_locked;

  //   cfg_write <= 0;
  //   if (prev_pal != pal) begin
  //     state <= 1;
  //     write_pal <= pal;
  //   end

  //   if (~pll_core_locked && prev_pll_core_locked) begin
  //     pll_reset_delay <= 20'hF_FFFF;
  //   end

  //   if (pll_reset_delay == 20'hFFFF) begin
  //     pll_reset <= 1;
  //   end else if (pll_reset_delay == 20'h0) begin
  //     pll_reset <= 0;
  //   end

  //   if (pll_reset_delay > 20'h0) begin
  //     pll_reset_delay <= pll_reset_delay - 20'h1;
  //   end

  //   if (!cfg_waitrequest) begin
  //     if (state) state <= state + 1'd1;
  //     case (state)
  //       1: begin
  //         cfg_address <= 0;
  //         cfg_data <= 0;
  //         cfg_write <= 1;
  //       end
  //       3: begin
  //         // Set fractional division
  //         // Config addresses come from https://www.intel.com/content/www/us/en/docs/programmable/683640/current/fractional-pll-dynamic-reconfiguration.html
  //         cfg_address <= 7;
  //         // NTSC: 425907062
  //         //   Mem: 85.908992 MHz
  //         //   Main: 21.477248 MHz
  //         //   Vid: 5.369312 MHz
  //         // PAL: 737738000
  //         //   Mem: 85.125472 MHz
  //         //   Main: 21.281368 MHz
  //         //   Vid: 5.320342 MHz
  //         cfg_data <= write_pal ? 737738000 : 425907062;
  //         cfg_write <= 1;
  //       end
  //       5: begin
  //         // Set counter C0
  //         cfg_address <= 'h5;
  //         cfg_data <= write_pal ? 32'h000404 : 32'h020403;
  //         cfg_write <= 1;
  //       end
  //       7: begin
  //         // Set counter C1
  //         cfg_address <= 'h5;
  //         cfg_data <= write_pal ? 32'h041010 : 32'h040E0E;
  //         cfg_write <= 1;
  //       end
  //       9: begin
  //         // Set counter C2
  //         cfg_address <= 'h5;
  //         cfg_data <= write_pal ? 32'h084040 : 32'h083838;
  //         cfg_write <= 1;
  //       end
  //       11: begin
  //         // Set counter C3
  //         cfg_address <= 'h5;
  //         cfg_data <= write_pal ? 32'h0C4040 : 32'h0C3838;
  //         cfg_write <= 1;
  //       end
  //       13: begin
  //         // Set counter M
  //         cfg_address <= 'h4;
  //         cfg_data <= write_pal ? 32'h20504 : 32'h00404;
  //         cfg_write <= 1;
  //       end
  //       15: begin
  //         // Begin fractional PLL reconfig
  //         cfg_address <= 2;
  //         cfg_data <= 0;
  //         cfg_write <= 1;
  //       end
  //     endcase
  //   end
  // end

endmodule
