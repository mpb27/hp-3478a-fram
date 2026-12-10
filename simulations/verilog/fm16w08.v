`timescale 1ns/1ps

module fm16w08 #(
  parameter real tCE     = 70.0,     // CE# access time (max)
  parameter real tCA_MIN = 70.0,     // CE# active time (min)
  parameter real tCA_MAX = 10000.0,  // CE# low time (max, parameterized)
  parameter real tPC     = 60.0,     // Pre-charge time (min)
  parameter real tOE     = 12.0,     // OE# access time (max)
  parameter real tHZ     = 15.0,     // CE# high to Hi-Z (max)
  parameter real tOHZ    = 15.0,     // OE# high to Hi-Z (max)
  parameter real tWP     = 40.0      // WE# pulse width (min)
) (
  input  wire [12:0] A,
  inout  wire  [7:0] DQ,
  input  wire        CEb,
  input  wire        OEb,
  input  wire        WEb
);

  reg [7:0]  mem [0:8191];
  reg [12:0] latched_addr;
  reg [7:0]  dq_out;
  reg        dq_oe;

  real t_ce_fall;
  real t_ce_rise;
  real t_we_fall;
  reg  seen_ce_fall;
  reg  seen_ce_rise;
  reg  precharged;
  reg  ce_low_active;

  assign DQ = dq_oe ? dq_out : 8'hZZ;

  initial begin
    dq_out          = 8'hXX;
    dq_oe           = 1'b0;
    seen_ce_fall    = 1'b0;
    seen_ce_rise    = 1'b0;
    precharged      = 1'b1;
    ce_low_active   = 1'b0;
    t_ce_fall       = 0.0;
    t_ce_rise       = 0.0;
    t_we_fall       = 0.0;
  end

  // Latch address on falling edge of CE# (non-blocking so subsequent reads are not missed)
  always @(negedge CEb) begin
    if (CEb === 1'b0) begin
      disable precharge_watch;
      latched_addr  = A;
      t_ce_fall     = $realtime;
      seen_ce_fall  = 1'b1;
      ce_low_active = 1'b1;
      precharged    = 1'b0;

      if (seen_ce_rise && (($realtime - t_ce_rise) < tPC)) begin
        $display("[%0t ns] FM16W08 ERROR: tPC violated! CE# high for %0.1f ns (min %0.1f ns).",
                 $realtime, $realtime - t_ce_rise, tPC);
      end
    end
  end

  // Monitor max CE# low time independently of negedge CEb
  always @(posedge ce_low_active) begin : ce_max_watch
    #(tCA_MAX);
    if (ce_low_active) begin
      $display("[%0t ns] FM16W08 ERROR: Max CE# low time exceeded (> %0.1f ns)!",
               $realtime, tCA_MAX);
    end
  end

  // Check CE# active time on rising edge
  always @(posedge CEb) begin
    if (CEb === 1'b1 && seen_ce_fall) begin
      disable ce_max_watch;
      t_ce_rise     = $realtime;
      seen_ce_rise  = 1'b1;
      ce_low_active = 1'b0;

      if (($realtime - t_ce_fall) < tCA_MIN) begin
        $display("[%0t ns] FM16W08 ERROR: tCA min violated! CE# low for %0.1f ns (min %0.1f ns).",
                 $realtime, $realtime - t_ce_fall, tCA_MIN);
      end else if (($realtime - t_ce_fall) > tCA_MAX) begin
        $display("[%0t ns] FM16W08 ERROR: tCA max violated! CE# low for %0.1f ns (max %0.1f ns).",
                 $realtime, $realtime - t_ce_fall, tCA_MAX);
      end else begin
        $display("[%0t ns] FM16W08 OK: CE# low pulse = %0.1f ns (within %0.1f..%0.1f ns).",
                 $realtime, $realtime - t_ce_fall, tCA_MIN, tCA_MAX);
      end
    end
  end

  // Monitor pre-charge completion independently of posedge CEb
  always @(negedge ce_low_active) begin : precharge_watch
    #(tPC);
    if (CEb === 1'b1) begin
      precharged = 1'b1;
      $display("[%0t ns] FM16W08: Pre-charge accomplished (CE# high for >= %0.1f ns).",
               $realtime, tPC);
    end
  end

  // Read output drive (models tCE, tOE, tHZ, tOHZ)
  always @(CEb or OEb or WEb) begin
    if (CEb === 1'b0 && OEb === 1'b0 && WEb === 1'b1) begin
      if (($realtime - t_ce_fall) >= tCE) begin
        #(tOE) if (CEb === 1'b0 && OEb === 1'b0 && WEb === 1'b1) begin
          dq_out <= mem[latched_addr];
          dq_oe  <= 1'b1;
        end
      end else begin
        #(tCE - ($realtime - t_ce_fall))
        if (CEb === 1'b0 && OEb === 1'b0 && WEb === 1'b1) begin
          dq_out <= mem[latched_addr];
          dq_oe  <= 1'b1;
        end
      end
    end else begin
      if (CEb === 1'b1)
        dq_oe <= #(tHZ) 1'b0;
      else
        dq_oe <= #(tOHZ) 1'b0;
    end
  end

  // Write capture (Verilog-2001)
  always @(negedge WEb) t_we_fall = $realtime;

  always @(posedge WEb) begin
    if (CEb === 1'b0) begin
      if (($realtime - t_we_fall) >= tWP)
        mem[latched_addr] <= DQ;
      else
        $display("[%0t ns] FM16W08 WARNING: tWP violated (%0.1f ns < %0.1f ns).",
                 $realtime, $realtime - t_we_fall, tWP);
    end
  end

  always @(posedge CEb) begin
    if (WEb === 1'b0) begin
      if (($realtime - t_we_fall) >= tWP)
        mem[latched_addr] <= DQ;
      else
        $display("[%0t ns] FM16W08 WARNING: tWP violated (%0.1f ns < %0.1f ns).",
                 $realtime, $realtime - t_we_fall, tWP);
    end
  end

endmodule
