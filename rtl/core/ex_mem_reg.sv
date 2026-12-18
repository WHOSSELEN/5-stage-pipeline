// =============================================================================
// Dosya     : ex_mem_reg.sv
// Modül     : ex_mem_reg
// Tanım     : 5-Aşamalı RISC-V Boru Hattı için EX/MEM Aşamalar Arası Saklayıcı
// Kaynak    : [Patterson & Hennessy Section 4.6 - Pipelined Datapath]
// Neden     : Yürütme (EX) aşamasında hesaplanan ALU/MDU sonucunu, belleğe
//             yazılacak veriyi (rs2_data) ve kalan kontrol sinyallerini
//             Bellek (MEM) aşamasına iletir.
// =============================================================================

import riscv_pkg::*;

module ex_mem_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        stall,      // Multicycle stall durumları
    input  logic        flush,      // Trap veya branch flush

    // EX Aşaması Girişleri
    input  logic [31:0] ex_pc,
    input  logic [31:0] ex_instruction,
    input  logic [31:0] ex_alu_result,
    input  logic [31:0] ex_rs2_data, // Store işlemleri için
    input  logic [4:0]  ex_rd_addr,

    // EX Aşaması Kontrol Girişleri (Sadece MEM ve WB aşamasında lazım olanlar)
    input  logic        ex_reg_write,
    input  logic        ex_mem_read,
    input  logic        ex_mem_write,
    input  logic        ex_mem_to_reg,
    input  logic        ex_mret_en,
    input  logic        ex_csr_reg_en,
    input  logic        ex_csr_write_en,
    input  logic [11:0] ex_csr_addr,
    input  logic [31:0] ex_csr_new_value,

    input  logic        ex_exception_valid,
    input  logic [31:0] ex_exception_cause,
    input  logic [31:0] ex_exception_val,
    input  logic        ex_valid,

    // MEM Aşaması Çıkışları
    output logic [31:0] mem_pc,
    output logic [31:0] mem_instruction,
    output logic [31:0] mem_alu_result,
    output logic [31:0] mem_rs2_data,
    output logic [4:0]  mem_rd_addr,

    // MEM Aşaması Kontrol Çıkışları
    output logic        mem_reg_write,
    output logic        mem_mem_read,
    output logic        mem_mem_write,
    output logic        mem_mem_to_reg,
    output logic        mem_mret_en,
    output logic        mem_csr_reg_en,
    output logic        mem_csr_write_en,
    output logic [11:0] mem_csr_addr,
    output logic [31:0] mem_csr_new_value,

    output logic        mem_exception_valid,
    output logic [31:0] mem_exception_cause,
    output logic [31:0] mem_exception_val,
    output logic        mem_valid
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_pc              <= 32'b0;
            mem_instruction     <= 32'h00000013;
            mem_alu_result      <= 32'b0;
            mem_rs2_data        <= 32'b0;
            mem_rd_addr         <= 5'b0;

            mem_reg_write       <= 1'b0;
            mem_mem_read        <= 1'b0;
            mem_mem_write       <= 1'b0;
            mem_mem_to_reg      <= 1'b0;
            mem_mret_en         <= 1'b0;
            mem_csr_reg_en      <= 1'b0;
            mem_csr_write_en    <= 1'b0;
            mem_csr_addr        <= 12'b0;
            mem_csr_new_value   <= 32'b0;

            mem_exception_valid <= 1'b0;
            mem_exception_cause <= 32'b0;
            mem_exception_val   <= 32'b0;
            mem_valid           <= 1'b0;
        end else if (flush) begin
            mem_pc              <= 32'b0;
            mem_instruction     <= 32'h00000013;
            mem_alu_result      <= 32'b0;
            mem_rs2_data        <= 32'b0;
            mem_rd_addr         <= 5'b0;

            mem_reg_write       <= 1'b0; // İPTAL
            mem_mem_read        <= 1'b0; // İPTAL
            mem_mem_write       <= 1'b0; // İPTAL
            mem_mem_to_reg      <= 1'b0;
            mem_mret_en         <= 1'b0; // İPTAL
            mem_csr_reg_en      <= 1'b0; // İPTAL
            mem_csr_write_en    <= 1'b0; // İPTAL
            mem_csr_addr        <= 12'b0;
            mem_csr_new_value   <= 32'b0;

            mem_exception_valid <= 1'b0; // Exception da flush olur! (Gerçi trap gelince her yer flush olur)
            mem_exception_cause <= 32'b0;
            mem_exception_val   <= 32'b0;
            mem_valid           <= 1'b0;
        end else if (!stall) begin
            mem_pc              <= ex_pc;
            mem_instruction     <= ex_instruction;
            mem_alu_result      <= ex_alu_result;
            mem_rs2_data        <= ex_rs2_data;
            mem_rd_addr         <= ex_rd_addr;

            mem_reg_write       <= ex_reg_write;
            mem_mem_read        <= ex_mem_read;
            mem_mem_write       <= ex_mem_write;
            mem_mem_to_reg      <= ex_mem_to_reg;
            mem_mret_en         <= ex_mret_en;
            mem_csr_reg_en      <= ex_csr_reg_en;
            mem_csr_write_en    <= ex_csr_write_en;
            mem_csr_addr        <= ex_csr_addr;
            mem_csr_new_value   <= ex_csr_new_value;

            mem_exception_valid <= ex_exception_valid;
            mem_exception_cause <= ex_exception_cause;
            mem_exception_val   <= ex_exception_val;
            mem_valid           <= ex_valid;
        end
    end

endmodule
