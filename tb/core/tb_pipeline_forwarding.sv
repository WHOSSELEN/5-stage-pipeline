// =============================================================================
// Dosya     : tb_pipeline_forwarding.sv
// Modül     : tb_pipeline_forwarding
// Tanım     : Pipeline Veri Yönlendirme (Data Forwarding) Testbench'i
// =============================================================================

`timescale 1ns/1ps

import riscv_pkg::*;
import alu_ops::*;

module tb_pipeline_forwarding();
    logic clk;
    logic rst_n;

    // CPU Arayüzü (Mock Bellek)
    logic [31:0] imem_addr, imem_data;
    logic [31:0] dmem_addr, dmem_write_data;
    logic [3:0]  dmem_byte_enable;
    logic        dmem_write_en, dmem_read_en;
    logic [31:0] dmem_read_data;

    logic [31:0] imem [0:255];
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

    always_ff @(posedge clk)
        imem_data <= imem[imem_addr[31:2]];

    assign dmem_read_data = 32'b0;

    // --- YARDIMCI FONKSİYONLAR ---
    function automatic [31:0] encode_i(input int imm, input logic [4:0] rs1, input logic [2:0] funct3, input logic [4:0] rd, input logic [6:0] opcode);
        encode_i = {imm[11:0], rs1, funct3, rd, opcode};
    endfunction
    function automatic [31:0] encode_r(input logic [6:0] funct7, input logic [4:0] rs2, input logic [4:0] rs1, input logic [2:0] funct3, input logic [4:0] rd, input logic [6:0] opcode);
        encode_r = {funct7, rs2, rs1, funct3, rd, opcode};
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
        for (int i=0; i<256; i++) imem[i] = encode_nop();

        imem[0] = encode_i(5,  5'd0, F3_ADD_SUB, 5'd1, OP_I_ALU); // x1 = 5
        imem[1] = encode_i(10, 5'd0, F3_ADD_SUB, 5'd2, OP_I_ALU); // x2 = 10
        imem[2] = encode_r(F7_NORMAL, 5'd2, 5'd1, F3_ADD_SUB, 5'd3, OP_R); // x3 = x1 + x2
        imem[3] = encode_i(100, 5'd0, F3_ADD_SUB, 5'd0, OP_I_ALU); // x0 = 100
        imem[4] = encode_r(F7_NORMAL, 5'd0, 5'd0, F3_ADD_SUB, 5'd4, OP_R); // x4 = x0 + x0

        #10;
        rst_n = 1;

        repeat(15) @(posedge clk);

        $display("--- Forwarding Unit Tests ---");
        check_reg(5'd3, 32'd15, "x3 (5 + 10) forwarding check");
        check_reg(5'd4, 32'd0,  "x4 (x0 forwarding check)");

        if (error_count == 0) $display("tb_pipeline_forwarding PASSED!");
        else $display("tb_pipeline_forwarding FAILED with %0d errors.", error_count);

        $finish;
    end
endmodule
