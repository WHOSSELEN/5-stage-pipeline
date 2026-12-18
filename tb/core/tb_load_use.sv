// =============================================================================
// Dosya     : tb_load_use.sv
// Modül     : tb_load_use
// Tanım     : Pipeline Load-Use Hazard Testbench'i
// =============================================================================

`timescale 1ns/1ps

import riscv_pkg::*;
import alu_ops::*;

module tb_load_use();
    logic clk;
    logic rst_n;

    logic [31:0] imem_addr, imem_data;
    logic [31:0] dmem_addr, dmem_write_data;
    logic [3:0]  dmem_byte_enable;
    logic        dmem_write_en, dmem_read_en;
    logic [31:0] dmem_read_data;

    logic [31:0] imem [0:255];
    logic [31:0] dmem [0:255];
    int error_count;

    cpu dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .irq_m_timer      (1'b0),
        .imem_addr        (imem_addr),
        .imem_data        (imem_data),
        .dmem_addr        (dmem_addr),
        .dmem_write_data  (dmem_write_data),
        .dmem_byte_enable (dmem_byte_enable),
        .dmem_write_en    (dmem_write_en),
        .dmem_read_en     (dmem_read_en),
        .dmem_read_data   (dmem_read_data)
    );

    always #5 clk = ~clk;

    always_ff @(posedge clk) begin
        imem_data <= imem[imem_addr[31:2]];
        dmem_read_data <= dmem[dmem_addr[31:2]];
    end

    function automatic [31:0] encode_i(input int imm, input logic [4:0] rs1, input logic [2:0] funct3, input logic [4:0] rd, input logic [6:0] opcode);
        encode_i = {imm[11:0], rs1, funct3, rd, opcode};
    endfunction
    function automatic [31:0] encode_nop();
        encode_nop = 32'h00000013;
    endfunction

    task automatic check_reg(input logic [4:0] reg_idx, input logic [31:0] expected, input string name);
        logic [31:0] actual;
        begin
            actual = dut.u_datapath.u_register_file.registers[reg_idx];
            if (actual !== expected) begin
                error_count++;
                $display("FAIL: %s  expected 0x%08h  got 0x%08h", name, expected, actual);
            end else begin
                $display("PASS: %s = 0x%08h", name, actual);
            end
        end
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        error_count = 0;
        for (int i=0; i<256; i++) begin
            imem[i] = encode_nop();
            dmem[i] = 0;
        end

        dmem[0] = 32'd42;

        // TEST SENARYOSU: Load-Use
        // 1. lw x1, 0(x0)      (x1 = 42, MEM aşamasında veri gelecek)
        // 2. addi x2, x1, 10   (x1 okunacak, ama lw yüzünden stall yemeli)
        imem[0] = encode_i(0,  5'd0, F3_LW,      5'd1, OP_I_LOAD); // lw x1, 0(x0)
        imem[1] = encode_i(10, 5'd1, F3_ADD_SUB, 5'd2, OP_I_ALU); // addi x2, x1, 10

        #10;
        rst_n = 1;

        repeat(15) begin
            @(posedge clk);
            $display("Time: %0t | PC: %0h | ID_Inst: %0h | x1: %0d | x2: %0d | dmem_addr: %0h | dmem_rdata: %0h",
                $time, dut.u_datapath.if_pc, dut.u_datapath.id_instruction,
                dut.u_datapath.u_register_file.registers[1],
                dut.u_datapath.u_register_file.registers[2],
                dmem_addr, dmem_read_data);
        end

        $display("--- Load-Use Unit Tests ---");
        check_reg(5'd1, 32'd42, "x1 (load check)");
        check_reg(5'd2, 32'd52, "x2 (x1 + 10 check)");

        if (error_count == 0) $display("tb_load_use PASSED!");
        else $display("tb_load_use FAILED with %0d errors.", error_count);

        $finish;
    end
endmodule
