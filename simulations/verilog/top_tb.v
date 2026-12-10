`timescale 1ns/1ps

module top_tb;

  // 8039 crystal clock (11 MHz max rating; HP 3478A uses 5.856 MHz)
  parameter real XTAL_FREQ_MHZ = 11.0;
  localparam real HALF_XTAL_NS = 500.0 / XTAL_FREQ_MHZ;

  reg xtal;
  initial xtal = 1'b0;
  always #(HALF_XTAL_NS) xtal = ~xtal;

  // 8039 CPU signals
  reg [8*22-1:0] CPU_INSTR;
  wire       CPU_P23;
  wire [7:0] CPU_P2;
  wire       CPU_ALE;
  wire       CPU_PSENb;
  wire       CPU_RDb;
  wire       CPU_WRb;
  wire [7:0] CPU_BUS;
  reg  [7:0] A7_A0;

  // Glue / FRAM control signals
  reg        CAL_EN;
  reg        HP_CE1b;
  wire       HP_OD;
  wire       HP_RW;
  wire       N1;
  wire       N2;
  wire       FRAM_CEb;
  wire       FRAM_WEb;
  wire       FRAM_OEb;

  assign CPU_P23 = CPU_P2[3];

  intel8039 u_cpu (
    .xtal  (xtal),
    .ALE   (CPU_ALE),
    .PSENb (CPU_PSENb),
    .RDb   (CPU_RDb),
    .WRb   (CPU_WRb),
    .P2    (CPU_P2),
    .BUS   (CPU_BUS)
  );

  // Transparent address latch (74x373-style, 10ns prop delay) on 3478A board.
  always @(CPU_ALE or CPU_BUS) begin
    if (CPU_ALE)
      A7_A0 <= #10 CPU_BUS;
  end

  // HP_CE1b asserted low on falling edge of CPU_ALE (10ns delay).
  // HP_CE1b is a D-FF on the 3478A board where the D input is CPU_P23 and CLK is CPU_ALE).
  always @(posedge CPU_ALE) begin
      HP_CE1b <= #10 CPU_P23;
  end

  // Combinational logic on 3478A board.
  assign      HP_OD    = CPU_RDb;   // ... direct wiring to OD pin of SRAM ...
  assign #20  HP_RW    = CPU_WRb | ~CAL_EN; // U515C (NOR with ~CAL_EN) -> U515D (INV) gates writes

  // Combinational logic on the FRAM adapter board (74LVC1G58 chips).
  assign #10  N1       = HP_RW ^ HP_OD;       // ... XOR of HP_RW and HP_OD ...
  assign #10  N2       = ~N1;                 // ... Note: Technically a 2-input NAND with CE2 but CE2 is CPU reset line so its always high ...  
  assign #10  FRAM_CEb = N2 | HP_CE1b;        // ... FRAM Chip Enable 
  assign #10  FRAM_WEb = FRAM_CEb | HP_RW;    // ... FRAM Write Enable
  assign #10  FRAM_OEb = FRAM_CEb | HP_OD;    // ... FRAM Output Enable

  // FM16W08 FRAM instance (top address bits A[12:8] tied low)
  fm16w08 u_fram (
    .A   ({5'b00000, A7_A0}),
    .DQ  (CPU_BUS),
    .CEb (FRAM_CEb),
    .OEb (FRAM_OEb),
    .WEb (FRAM_WEb)
  );

  // Execute a 2-cycle Intel 8039 MOVX external data memory read from `addr`
  // (with P23 = 0 to select the RAM via HP_CE1b) and return the byte in `data`.
  task intel8039_memory_read;
    input  [7:0] addr;
    output [7:0] data;
    begin
      $sformat(CPU_INSTR, "MOVX A(??), @R0(%02h)", addr);
      u_cpu.movx_read(12'h800, addr, 4'b0000, data);
      CPU_INSTR = "IDLE";
      $display("[%0t ns] intel8039_memory_read(8'h%02h) -> 8'h%02h", $realtime, addr, data);
    end
  endtask

  // Execute a 2-cycle Intel 8039 MOVX external data memory write to `addr`
  // (with P23 = 0 to select the RAM via HP_CE1b).
  task intel8039_memory_write;
    input [7:0] addr;
    input [7:0] data;
    begin
      $sformat(CPU_INSTR, "MOVX @R0(%02h), A(%02h)", addr, data);
      u_cpu.movx_write(12'h800, addr, 4'b0000, data);
      CPU_INSTR = "IDLE";
      $display("[%0t ns] intel8039_memory_write(8'h%02h, 8'h%02h)", $realtime, addr, data);
    end
  endtask

  reg [7:0] read_data;

  // Intel 8039 (11 MHz) External Data Memory Read stimulus
  initial begin
    $timeformat(-9, 0, "", 0);
    $dumpfile("top_tb.vcd");
    $dumpvars(0, top_tb);

    // Preload FRAM test bytes
    u_fram.mem[13'h00A5] = 8'h5A;
    u_fram.mem[13'h003C] = 8'hC3;

    CPU_INSTR = "IDLE";
    HP_CE1b   = 1'b1;
    CAL_EN    = 1'b1;

    // Allow initial idle settling before first MOVX read
    repeat (11) @(posedge xtal);

    // 1. Verify preloaded reads
    $display("--- Stage 1: Verify preloaded reads ---");
    intel8039_memory_read(8'hA5, read_data);
    if (read_data !== 8'h5A)
      $display("ERROR: Expected 8'h5A at 0x00A5, got 8'h%02h", read_data);
    else
      $display("PASS: Read 8'h5A from 0x00A5");

    intel8039_memory_read(8'h3C, read_data);
    if (read_data !== 8'hC3)
      $display("ERROR: Expected 8'hC3 at 0x003C, got 8'h%02h", read_data);
    else
      $display("PASS: Read 8'hC3 from 0x003C");

    // 2. Verify write with CAL_EN = 1 and read back
    $display("--- Stage 2: Verify write with CAL_EN = 1 ---");
    CAL_EN = 1'b1;
    intel8039_memory_write(8'hA5, 8'h7E);
    intel8039_memory_read(8'hA5, read_data);
    if (read_data !== 8'h7E)
      $display("ERROR: Expected 8'h7E after write at 0x00A5, got 8'h%02h", read_data);
    else
      $display("PASS: Wrote and read back 8'h7E at 0x00A5");

    // 3. Verify write protection with CAL_EN = 0
    $display("--- Stage 3: Verify write protection with CAL_EN = 0 ---");
    CAL_EN = 1'b0;
    intel8039_memory_write(8'hA5, 8'h00);
    intel8039_memory_read(8'hA5, read_data);
    if (read_data !== 8'h7E)
      $display("ERROR: Write-protect failed at 0x00A5! Expected 8'h7E, got 8'h%02h", read_data);
    else
      $display("PASS: Write protected at 0x00A5 (value remained 8'h7E)");

    // Wait for FRAM pre-charge completion before finishing
    #200;
    $display("--- Simulation complete ---");
    $finish;
  end

endmodule
