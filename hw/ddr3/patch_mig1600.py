#!/usr/bin/env python3
"""Turn a supported Artix DDR3-1066 4:1 MIG core into a 1600 experiment."""
from __future__ import annotations
import sys
from pathlib import Path

root = Path(sys.argv[1])
byte_path = root / 'user_design/rtl/phy/mig_7series_v4_2_ddr_byte_group_io.v'
core_path = root / 'user_design/rtl/mig_7series_0_mig.v'
wrapper_path = root / 'user_design/rtl/mig_7series_0.v'

core = core_path.read_text()
for old, new in [
    ('parameter CL                    = 8,', 'parameter CL                    = 11,'),
    ('parameter CWL                   = 6,', 'parameter CWL                   = 8,'),
    ('parameter CLKFBOUT_MULT         = 16,', 'parameter CLKFBOUT_MULT         = 8,'),
    ('parameter DIVCLK_DIVIDE         = 3,', 'parameter DIVCLK_DIVIDE         = 1,'),
    ('parameter MMCM_VCO              = 1066,', 'parameter MMCM_VCO              = 1600,'),
    ('parameter MMCM_MULT_F           = 8,', 'parameter MMCM_MULT_F           = 4,'),
    ('parameter REF_CLK_MMCM_IODELAY_CTRL    = "FALSE",',
     'parameter REF_CLK_MMCM_IODELAY_CTRL    = "TRUE",'),
    ('parameter tCK                   = 1875,', 'parameter tCK                   = 1250,'),
]:
    if core.count(old) != 1:
        raise SystemExit(f'unexpected MIG core occurrence for {old}: {core.count(old)}')
    core = core.replace(old, new)
# CLKOUT3_DIVIDE remains 8: 800 MHz CK / four memory clocks = 200 MHz UI.
core_path.write_text(core)

# Export calibration progress from otherwise-private MIG debug nets.  This is
# intentionally confined to the unsupported experiment so an ILA can show the
# exact calibration stage at which Artix-7 stops.
core = core_path.read_text()
core_port = '   output [11:0]                                 device_temp,\n'
if core.count(core_port) != 1:
    raise SystemExit(f'unexpected core device_temp port count: {core.count(core_port)}')
core = core.replace(
    core_port,
    core_port
    + '   output [31:0]                                 debug_status,\n'
    + '   output [63:0]                                 debug_calib,\n',
)
core_assign = '  assign device_temp = device_temp_s;\n'
if core.count(core_assign) != 1:
    raise SystemExit(f'unexpected core device_temp assignment count: {core.count(core_assign)}')
core = core.replace(
    core_assign,
    core_assign
    + '  assign debug_status = {5\'d0, rst, sys_rst_o, dbg_rddata_valid,\n'
    + '      dbg_rdlvl_err, dbg_rdlvl_done, dbg_rdlvl_start,\n'
    + '      dbg_wrcal_err, dbg_wrcal_done, dbg_wrcal_start,\n'
    + '      dbg_oclkdelay_calib_done, dbg_oclkdelay_calib_start,\n'
    + '      dbg_pi_dqsfound_err, dbg_pi_dqsfound_done, dbg_pi_dqsfound_start,\n'
    + '      dbg_pi_phaselock_err, dbg_pi_phaselocked_done,\n'
    + '      dbg_pi_phaselock_start, dbg_wrlvl_err, dbg_wrlvl_done,\n'
    + '      dbg_wrlvl_start, iodelay_ctrl_rdy, pll_lock,\n'
    + '      init_calib_complete};\n'
    + '  assign debug_calib = dbg_calib_top[63:0];\n',
)
core_path.write_text(core)

wrapper = wrapper_path.read_text()
wrapper_port = '  output [11:0]                                device_temp,\n'
if wrapper.count(wrapper_port) != 1:
    raise SystemExit(f'unexpected wrapper device_temp port count: {wrapper.count(wrapper_port)}')
wrapper = wrapper.replace(
    wrapper_port,
    wrapper_port
    + '  output [31:0]                                debug_status,\n'
    + '  output [63:0]                                debug_calib,\n',
)
wrapper_conn = '       .device_temp            (device_temp),\n'
if wrapper.count(wrapper_conn) != 1:
    raise SystemExit(f'unexpected wrapper device_temp connection count: {wrapper.count(wrapper_conn)}')
wrapper = wrapper.replace(
    wrapper_conn,
    wrapper_conn
    + '       .debug_status           (debug_status),\n'
    + '       .debug_calib            (debug_calib),\n',
)
wrapper_path.write_text(wrapper)

text = byte_path.read_text()
text = text.replace(
    'localparam    IDELAY_FINEDELAY_USE          = (TCK > 1500) ? "FALSE" : "TRUE";',
    'localparam    IDELAY_FINEDELAY_USE          = "FALSE";',
)
marker = '    end else begin : idelay_dq\n'
if text.count(marker) != 1:
    raise SystemExit(f'unexpected ordinary IDELAY branch count: {text.count(marker)}')
head, tail = text.split(marker)
end_marker = '\n     end\n    end // iserdes_dq'
branch, rest = tail.split(end_marker, 1)
insert = r'''      // Artix-7 has no implementable IDELAYE2_FINEDELAY site.  Preserve
      // MIG's fine-calibration feedback by quantizing each fine step to one
      // ordinary 400 MHz IDELAYE2 tap while retaining its coarse count.
      wire [4:0] quantized_count;
      reg [4:0] quantized_target = 0;
      reg [2:0] previous_fine = 0;
      reg quantized_load = 0;
      always @(posedge phy_clk) begin
        quantized_load <= 1'b0;
        if (rst) begin
          quantized_target <= 0;
          previous_fine <= 0;
        end else if (fine_delay_sel &&
                     fine_delay[i*3+:3] != previous_fine) begin
          previous_fine <= fine_delay[i*3+:3];
          if (fine_delay[i*3+:3] > previous_fine)
            quantized_target <= quantized_count + 1'b1;
          else
            quantized_target <= quantized_count - 1'b1;
          quantized_load <= 1'b1;
        end
      end
'''
branch = insert + branch
for old, new in [
    ('.IDELAY_TYPE              ( IDELAYE2_IDELAY_TYPE),', '.IDELAY_TYPE              ( "VAR_LOAD"),'),
    ('.CNTVALUEOUT              (),', '.CNTVALUEOUT              (quantized_count),'),
    ('.CNTVALUEIN               (5\'b00000),', '.CNTVALUEIN               (quantized_target),'),
    ('.LD                       (idelay_ld | idelay_ld_rst),', '.LD                       (idelay_ld | idelay_ld_rst | quantized_load),'),
]:
    if branch.count(old) != 1:
        raise SystemExit(f'unexpected IDELAY branch occurrence for {old}: {branch.count(old)}')
    branch = branch.replace(old, new)
byte_path.write_text(head + marker + branch + end_marker + rest)
