// =============================================================================
// Dosya     : tb_pipeline_mdu.sv
// Modül     : tb_pipeline_mdu
// Tanım     : Pipeline MDU Stall Testbench'i
// =============================================================================

`timescale 1ns/1ps

import riscv_pkg::*;
import alu_ops::*;

module tb_pipeline_mdu();
    logic clk;
    logic rst_n;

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

        // TEST SENARYOSU: MDU Stall
        // 1. addi x1, x0, 20
        // 2. addi x2, x0, 3
        // 3. mul  x3, x1, x2   (x3 = 60, 3 cycle stall)
        // 4. div  x4, x1, x2   (x4 = 6, 38 cycle stall)

        imem[0] = encode_i(20, 5'd0, F3_ADD_SUB, 5'd1, OP_I_ALU); // x1 = 20
        imem[1] = encode_i(3,  5'd0, F3_ADD_SUB, 5'd2, OP_I_ALU); // x2 = 3
        imem[2] = encode_r(7'b0000001, 5'd2, 5'd1, 3'b000, 5'd3, OP_R); // mul x3, x1, x2
        imem[3] = encode_r(7'b0000001, 5'd2, 5'd1, 3'b100, 5'd4, OP_R); // div x4, x1, x2

        #10;
        rst_n = 1;

        repeat(60) begin
            @(posedge clk);
            $display("Time: %0t | PC: %0h | ID_Inst: %0h | ex_mdu_start: %b | ex_mdu_busy: %b | ex_mdu_done: %b | mdu_res: %0d",
                $time, dut.u_datapath.if_pc, dut.u_datapath.id_instruction,
                dut.u_datapath.ex_mdu_start, dut.u_datapath.ex_mdu_busy, dut.u_datapath.ex_mdu_done, dut.u_datapath.ex_mdu_result);
        end

        $display("--- MDU Unit Tests ---");
        check_reg(5'd3, 32'd60, "x3 (20 * 3 check)");
        check_reg(5'd4, 32'd6,  "x4 (20 / 3 check)");

        if (error_count == 0) $display("tb_pipeline_mdu PASSED!");
        else $display("tb_pipeline_mdu FAILED with %0d errors.", error_count);

        $finish;
    end
endmodule
