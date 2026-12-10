`timescale 1ns/1ps

// Behavioral bus-functional model of an Intel 8039 (MCS-48) CPU.
// One machine cycle (t_CY) = 5 states (S1..S5) x 3 XTAL ticks = 15 XTAL cycles
// (30 half-XTAL clock edges; 6 half-XTAL edges per state, 2 per tick).
//
// REFERENCES:
// - https://www.controller-designs.de/index.php?lang=de&cat=projekte&cont=demon48_128k&sub=documentation_2
//

module intel8039 (
  input  wire       xtal,
  output reg        ALE,
  output reg        PSENb,
  output reg        RDb,
  output reg        WRb,
  output reg  [7:0] P2,
  inout  wire [7:0] BUS
);

  reg [7:0] bus_drv;
  assign BUS = bus_drv;

  initial begin
    ALE     = 1'b0;
    PSENb   = 1'b1;
    RDb     = 1'b1;
    WRb     = 1'b1;
    P2      = 8'h00;
    bus_drv = 8'hZZ;
  end

  // Wait N half-XTAL clock edges (1 tick = 2, 1 state = 6, 1 cycle = 30).
  task wait_half_xtals;
    input integer count;
    integer i;
    begin
      for (i = 0; i < count; i = i + 1) begin
        @(posedge xtal or negedge xtal);
      end
    end
  endtask

  // Complete 2-cycle MOVX A, @Ri external data memory read.
  // Caller must be aligned to posedge xtal before invoking.
  task movx_read;
    input  [11:0] pc;
    input   [7:0] addr;
    input   [3:0] p2_out;
    output  [7:0] data;
    begin
      // --- Cycle 1 (15 XTALs = S1..S5) ---
      // S1 (ticks 1..3): Input MOVX opcode
      wait_half_xtals(6);
      PSENb   <= 1'b1;               // S1->S2: preceding PSEN# deasserts

      // S2 (ticks 1..3): Decode MOVX, switch P2.0..P2.3 to I/O latch
      P2[3:0] <= p2_out;
      wait_half_xtals(6);

      // S3 (ticks 1..3): Assert ALE at tick 2 start, output PCL at tick 2 middle, RAM Addr at tick 3 middle
      wait_half_xtals(2);            // S3 tick 2 start
      ALE     <= 1'b1;
      wait_half_xtals(1);            // S3 tick 2 middle
      bus_drv <= pc[7:0];
      wait_half_xtals(2);            // S3 tick 3 middle
      bus_drv <= addr;               // Drive RAM Addr before ALE falls
      wait_half_xtals(1);            // S3->S4

      // S4 (ticks 1..3): Deassert ALE in tick 2, float BUS after tick 3
      wait_half_xtals(3);            // S4 tick 2 middle
      ALE     <= 1'b0;
      wait_half_xtals(2);            // S4 tick 3 middle
      bus_drv <= 8'hZZ;
      wait_half_xtals(1);            // S4->S5

      // S5 (ticks 1..3): Assert RD# in tick 2
      wait_half_xtals(3);            // S5 tick 2 middle
      RDb     <= 1'b0;
      wait_half_xtals(3);            // C1 S5 -> C2 S1

      // --- Cycle 2 (15 XTALs = S1..S5) ---
      // S1 (ticks 1..3): RD# low, RAM data driven onto BUS
      wait_half_xtals(6);

      // S2 (ticks 1..3): Sample BUS and deassert RD# at S2->S3
      wait_half_xtals(6);
      data     = BUS;
      RDb     <= 1'b1;

      // S3 (ticks 1..3): Next instruction fetch ALE at tick 2 start, PCH at tick 2 middle, PCL at tick 3 middle
      wait_half_xtals(2);            // S3 tick 2 start
      ALE     <= 1'b1;
      wait_half_xtals(1);            // S3 tick 2 middle
      P2[3:0] <= pc[11:8];
      wait_half_xtals(2);            // S3 tick 3 middle
      bus_drv <= pc[7:0];
      wait_half_xtals(1);            // S3->S4

      // S4 (ticks 1..3): Deassert ALE in tick 2, float BUS, assert PSEN# at S4->S5
      wait_half_xtals(3);            // S4 tick 2 middle
      ALE     <= 1'b0;
      wait_half_xtals(2);            // S4 tick 3 middle
      bus_drv <= 8'hZZ;
      wait_half_xtals(1);            // S4->S5
      PSENb   <= 1'b0;

      // S5 (ticks 1..3): External ROM drives next instruction
      wait_half_xtals(6);
    end
  endtask

  // Complete 2-cycle MOVX @Ri, A external data memory write.
  // Caller must be aligned to posedge xtal before invoking.
  task movx_write;
    input [11:0] pc;
    input  [7:0] addr;
    input  [3:0] p2_out;
    input  [7:0] data;
    begin
      // --- Cycle 1 (15 XTALs = S1..S5) ---
      // S1 (ticks 1..3): Input MOVX opcode
      wait_half_xtals(6);
      PSENb   <= 1'b1;               // S1->S2: preceding PSEN# deasserts

      // S2 (ticks 1..3): Decode MOVX, switch P2.0..P2.3 to I/O latch
      P2[3:0] <= p2_out;
      wait_half_xtals(6);

      // S3 (ticks 1..3): Assert ALE at tick 2 start, output PCL at tick 2 middle, RAM Addr at tick 3 middle
      wait_half_xtals(2);            // S3 tick 2 start
      ALE     <= 1'b1;
      wait_half_xtals(1);            // S3 tick 2 middle
      bus_drv <= pc[7:0];
      wait_half_xtals(2);            // S3 tick 3 middle
      bus_drv <= addr;               // Drive RAM Addr before ALE falls
      wait_half_xtals(1);            // S3->S4

      // S4 (ticks 1..3): Deassert ALE in tick 2, float BUS after tick 3
      wait_half_xtals(3);            // S4 tick 2 middle
      ALE     <= 1'b0;
      wait_half_xtals(2);            // S4 tick 3 middle
      bus_drv <= 8'hZZ;
      wait_half_xtals(1);            // S4->S5

      // S5 (ticks 1..3): Assert WR# in tick 2, drive write data at S5->C2 S1
      wait_half_xtals(3);            // S5 tick 2 middle
      WRb     <= 1'b0;
      bus_drv <= addr;
      wait_half_xtals(2);            // S5 tick 3 middle
      bus_drv <= data;
      wait_half_xtals(1);            // C1 S5-> C2 S1

      // --- Cycle 2 (15 XTALs = S1..S5) ---
      // S1 (ticks 1..3): WR# low, write data valid on BUS
      wait_half_xtals(6);

      // S2 (ticks 1..3): Deassert WR# at S2->S3 (t_DW = 6.0 XTALs)
      wait_half_xtals(6);
      WRb     <= 1'b1;

      // S3 (ticks 1..3): Hold write data through tick 1 (t_WD = 1.0 XTAL), next fetch ALE at tick 2 start, PCH at tick 2 middle, PCL at tick 3 middle
      wait_half_xtals(2);            // S3 tick 2 start
      bus_drv <= 8'hZZ;
      ALE     <= 1'b1;
      wait_half_xtals(1);            // S3 tick 2 middle
      P2[3:0] <= pc[11:8];
      bus_drv <= data;
      wait_half_xtals(2);            // S3 tick 3 middle
      bus_drv <= pc[7:0];
      wait_half_xtals(1);            // S3->S4

      // S4 (ticks 1..3): Deassert ALE in tick 2, float BUS, assert PSEN# at S4->S5
      wait_half_xtals(3);            // S4 tick 2 middle
      ALE     <= 1'b0;
      wait_half_xtals(2);            // S4 tick 3 middle
      bus_drv <= 8'hZZ;
      wait_half_xtals(1);            // S4->S5
      PSENb   <= 1'b0;

      // S5 (ticks 1..3): External ROM drives next instruction
      wait_half_xtals(6);
    end
  endtask

endmodule
