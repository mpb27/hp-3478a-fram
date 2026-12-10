`timescale 1ns/1ps

// Behavioral bus-functional model of an Intel 8039 (MCS-48) CPU.
// One machine cycle (t_CY) = 5 states (S1..S5) x 3 XTAL periods = 15 XTAL cycles
// (30 half-XTAL clock edges).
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

  // Wait N half-XTAL clock edges (1 machine cycle = 30 half-XTAL edges).
  task wait_half_xtals;
    input integer count;
    integer i;
    begin
      for (i = 0; i < count; i = i + 1) begin
        @(posedge xtal or negedge xtal);
      end
    end
  endtask

  // Cycle 1 of an instruction: external program memory fetch (PSEN# cycle).
  // Sets P2[3:0] to p2_next near the end of S5 so Port 2 is stable before Cycle 2 ALE.
  task instruction_fetch;
    input [11:0] pc;
    input  [3:0] p2_next;
    begin
      ALE     <= 1'b1;
      wait_half_xtals(3);            // 1.5 XTAL: drive PC[7:0] (t_AL = 2.0 XTAL before ALE falls)
      bus_drv <= pc[7:0];
      wait_half_xtals(4);            // 3.5 XTAL: ALE falls (t_LL = 3.5 XTAL)
      ALE     <= 1'b0;
      wait_half_xtals(2);            // 4.5 XTAL: float BUS (t_LA = 1.0 XTAL)
      bus_drv <= 8'hZZ;
      wait_half_xtals(1);            // 5.0 XTAL: PSEN# asserts low (t_AFC = 0.5 XTAL)
      PSENb   <= 1'b0;
      wait_half_xtals(12);           // 11.0 XTAL: PSEN# deasserts high (t_CC2 = 6.0 XTAL)
      PSENb   <= 1'b1;
      wait_half_xtals(4);            // 13.0 XTAL: restore Port 2 latch before next ALE
      P2[3:0] <= p2_next;
      wait_half_xtals(4);            // 15.0 XTAL: end of machine cycle (t_CA2 = 4.0 XTAL)
    end
  endtask

  // Cycle 2 of MOVX A, @Ri: external data memory read (RD# cycle).
  task data_read_cycle;
    input  [7:0] addr;
    output [7:0] data;
    begin
      ALE     <= 1'b1;
      wait_half_xtals(3);            // 1.5 XTAL: drive RAM addr (t_AL = 2.0 XTAL before ALE falls)
      bus_drv <= addr;
      wait_half_xtals(4);            // 3.5 XTAL: ALE falls (t_LL = 3.5 XTAL)
      ALE     <= 1'b0;
      wait_half_xtals(2);            // 4.5 XTAL: float BUS (t_LA = 1.0 XTAL)
      bus_drv <= 8'hZZ;
      wait_half_xtals(4);            // 6.5 XTAL: RD# asserts low (t_AFC = 2.0 XTAL)
      RDb     <= 1'b0;
      wait_half_xtals(15);           // 14.0 XTAL: sample BUS on RD# rising edge (t_CC1 = 7.5 XTAL)
      data     = BUS;
      RDb     <= 1'b1;
      wait_half_xtals(2);            // 15.0 XTAL: end of machine cycle (t_CA1 = 1.0 XTAL)
    end
  endtask

  // Cycle 2 of MOVX @Ri, A: external data memory write (WR# cycle).
  task data_write_cycle;
    input [7:0] addr;
    input [7:0] data;
    begin
      ALE     <= 1'b1;
      wait_half_xtals(3);            // 1.5 XTAL: drive RAM addr (t_AL = 2.0 XTAL before ALE falls)
      bus_drv <= addr;
      wait_half_xtals(4);            // 3.5 XTAL: ALE falls (t_LL = 3.5 XTAL)
      ALE     <= 1'b0;
      wait_half_xtals(2);            // 4.5 XTAL: float BUS (t_LA = 1.0 XTAL)
      bus_drv <= 8'hZZ;
      wait_half_xtals(4);            // 6.5 XTAL: WR# asserts low (t_AFC = 2.0 XTAL)
      WRb     <= 1'b0;
      wait_half_xtals(2);            // 7.5 XTAL: drive write data (t_DW = 6.5 XTAL before WR# rises)
      bus_drv <= data;
      wait_half_xtals(13);           // 14.0 XTAL: WR# deasserts high (t_CC1 = 7.5 XTAL)
      WRb     <= 1'b1;
      wait_half_xtals(2);            // 15.0 XTAL: hold data for t_WD = 1.0 XTAL, then release BUS (t_CA1 = 1.0 XTAL)
      bus_drv <= 8'hZZ;
    end
  endtask

  // Complete 2-cycle MOVX A, @Ri external data memory read.
  task movx_read;
    input  [11:0] pc;
    input   [7:0] addr;
    input   [3:0] p2_out;
    output  [7:0] data;
    begin
      @(posedge xtal);
      P2[3:0] <= pc[11:8];
      wait_half_xtals(2);            // Allow P2[11:8] to settle before Cycle 1 ALE
      instruction_fetch(pc, p2_out);
      data_read_cycle(addr, data);
    end
  endtask

  // Complete 2-cycle MOVX @Ri, A external data memory write.
  task movx_write;
    input [11:0] pc;
    input  [7:0] addr;
    input  [3:0] p2_out;
    input  [7:0] data;
    begin
      @(posedge xtal);
      P2[3:0] <= pc[11:8];
      wait_half_xtals(2);            // Allow P2[11:8] to settle before Cycle 1 ALE
      instruction_fetch(pc, p2_out);
      data_write_cycle(addr, data);
    end
  endtask

endmodule
