// =============================================================================
// Dosya     : id_ex_reg.sv
// Modül     : id_ex_reg
// Tanım     : 5-Aşamalı RISC-V Boru Hattı için ID/EX Aşamalar Arası Saklayıcı
// Kaynak    : [Patterson & Hennessy Section 4.6 - Pipelined Datapath]
// Neden     : Çözümleme (ID) aşamasında control_unit tarafından üretilen tüm
//             denetim sinyallerini, yazmaç defterinden okunan rs1/rs2 verilerini
//             ve komut adresini Yürütme (EX) aşamasına taşır.
// =============================================================================

import riscv_pkg::*;
import alu_ops::*;

module id_ex_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        stall,      // Multicycle MDU için dondurma
    input  logic        flush,      // Load-Use veya Branch flush için kabarcık basma

    // ID Aşaması Girişleri (Veri Yolu)
    input  logic [31:0] id_pc,
    input  logic [31:0] id_rs1_data,
    input  logic [31:0] id_rs2_data,
    input  logic [31:0] id_imm,
    input  logic [4:0]  id_rs1_addr,
    input  logic [4:0]  id_rs2_addr,
    input  logic [4:0]  id_rd_addr,

    // ID Aşaması Girişleri (Kontrol Sinyalleri)
    input  logic [1:0]  id_alu_src_a_sel,
    input  logic [4:0]  id_alu_operation,
    input  logic        id_alu_src_b,
    input  logic        id_reg_write,
    input  logic        id_mem_read,
    input  logic        id_mem_write,
    input  logic        id_mem_to_reg,
    input  logic        id_jump,
    input  logic        id_branch,
    input  logic [1:0]  id_pc_src,
    input  logic        id_mdu_start,
    input  logic        id_mret_en,
    input  logic        id_csr_reg_en,
    input  logic        id_csr_write_en,
    input  logic [11:0] id_csr_addr,

    // İstisna (Exception) Taşıma
    input  logic        id_exception_valid,
    input  logic [31:0] id_exception_cause,
    input  logic [31:0] id_exception_val,
    input  logic [31:0] id_instruction,
    input  logic        id_valid,

    // EX Aşaması Çıkışları (Veri Yolu)
    output logic [31:0] ex_pc,
    output logic [31:0] ex_instruction,
    output logic [31:0] ex_rs1_data,
    output logic [31:0] ex_rs2_data,
    output logic [31:0] ex_imm,
    output logic [4:0]  ex_rs1_addr,
    output logic [4:0]  ex_rs2_addr,
    output logic [4:0]  ex_rd_addr,

    // EX Aşaması Çıkışları (Kontrol Sinyalleri)
    output logic [1:0]  ex_alu_src_a_sel,
    output logic [4:0]  ex_alu_operation,
    output logic        ex_alu_src_b,
    output logic        ex_reg_write,
    output logic        ex_mem_read,
    output logic        ex_mem_write,
    output logic        ex_mem_to_reg,
    output logic        ex_jump,
    output logic        ex_branch,
    output logic [1:0]  ex_pc_src,
    output logic        ex_mdu_start,
    output logic        ex_mret_en,
    output logic        ex_csr_reg_en,
    output logic        ex_csr_write_en,
    output logic [11:0] ex_csr_addr,

    // İstisna (Exception) Taşıma Çıkışları
    output logic        ex_exception_valid,
    output logic [31:0] ex_exception_cause,
    output logic [31:0] ex_exception_val,
    output logic        ex_valid
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ex_pc              <= 32'b0;
            ex_instruction     <= 32'h00000013;
            ex_rs1_data        <= 32'b0;
            ex_rs2_data        <= 32'b0;
            ex_imm             <= 32'b0;
            ex_rs1_addr        <= 5'b0;
            ex_rs2_addr        <= 5'b0;
            ex_rd_addr         <= 5'b0;

            ex_alu_src_a_sel   <= 2'b0;
            ex_alu_operation   <= ALU_ADD;
            ex_alu_src_b       <= 1'b0;
            ex_reg_write       <= 1'b0;
            ex_mem_read        <= 1'b0;
            ex_mem_write       <= 1'b0;
            ex_mem_to_reg      <= 1'b0;
            ex_jump            <= 1'b0;
            ex_branch          <= 1'b0;
            ex_pc_src          <= 2'b0;
            ex_mdu_start       <= 1'b0;
            ex_mret_en         <= 1'b0;
            ex_csr_reg_en      <= 1'b0;
            ex_csr_write_en    <= 1'b0;
            ex_csr_addr        <= 12'b0;

            ex_exception_valid <= 1'b0;
            ex_exception_cause <= 32'b0;
            ex_exception_val   <= 32'b0;
            ex_valid           <= 1'b0;
        end else if (flush) begin
            // Flush durumunda sadece tehlikeli yetkileri (write) sıfırlasak yeterli,
            // NOP komutu gibi davranır.
            ex_pc              <= 32'b0;
            ex_instruction     <= 32'h00000013;
            ex_rs1_data        <= 32'b0;
            ex_rs2_data        <= 32'b0;
            ex_imm             <= 32'b0;
            ex_rs1_addr        <= 5'b0;
            ex_rs2_addr        <= 5'b0;
            ex_rd_addr         <= 5'b0;

            ex_alu_src_a_sel   <= 2'b0;
            ex_alu_operation   <= ALU_ADD;
            ex_alu_src_b       <= 1'b0;
            ex_reg_write       <= 1'b0; // İPTAL
            ex_mem_read        <= 1'b0; // İPTAL
            ex_mem_write       <= 1'b0; // İPTAL
            ex_mem_to_reg      <= 1'b0;
            ex_jump            <= 1'b0;
            ex_branch          <= 1'b0;
            ex_pc_src          <= 2'b0;
            ex_mdu_start       <= 1'b0;
            ex_mret_en         <= 1'b0;
            ex_csr_reg_en      <= 1'b0;
            ex_csr_write_en    <= 1'b0;
            ex_csr_addr        <= 12'b0;

            ex_exception_valid <= 1'b0;
            ex_exception_cause <= 32'b0;
            ex_exception_val   <= 32'b0;
            ex_valid           <= 1'b0;
        end else if (!stall) begin
            ex_pc              <= id_pc;
            ex_instruction     <= id_instruction;
            ex_rs1_data        <= id_rs1_data;
            ex_rs2_data        <= id_rs2_data;
            ex_imm             <= id_imm;
            ex_rs1_addr        <= id_rs1_addr;
            ex_rs2_addr        <= id_rs2_addr;
            ex_rd_addr         <= id_rd_addr;

            ex_alu_src_a_sel   <= id_alu_src_a_sel;
            ex_alu_operation   <= id_alu_operation;
            ex_alu_src_b       <= id_alu_src_b;
            ex_reg_write       <= id_reg_write;
            ex_mem_read        <= id_mem_read;
            ex_mem_write       <= id_mem_write;
            ex_mem_to_reg      <= id_mem_to_reg;
            ex_jump            <= id_jump;
            ex_branch          <= id_branch;
            ex_pc_src          <= id_pc_src;
            ex_mdu_start       <= id_mdu_start;
            ex_mret_en         <= id_mret_en;
            ex_csr_reg_en      <= id_csr_reg_en;
            ex_csr_write_en    <= id_csr_write_en;
            ex_csr_addr        <= id_csr_addr;

            ex_exception_valid <= id_exception_valid;
            ex_exception_cause <= id_exception_cause;
            ex_exception_val   <= id_exception_val;
            ex_valid           <= id_valid;
        end
    end

endmodule
