// =============================================================================
// Dosya     : mem_wb_reg.sv
// Modül     : mem_wb_reg
// Tanım     : 5-Aşamalı RISC-V Boru Hattı için MEM/WB Aşamalar Arası Saklayıcı
// Kaynak    : [Patterson & Hennessy Section 4.6 - Pipelined Datapath]
// Neden     : Bellek (MEM) aşamasından okunan veriyi, ALU sonucunu ve hedef
//             yazmaca (rd) yazma yetkilerini Geri Yazma (WB) aşamasına taşır.
//             Bu aşama "Commit" (Onaylama) aşamasıdır. Trap/Exception işlemleri
//             burada tetiklenir.
// =============================================================================

import riscv_pkg::*;

module mem_wb_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        stall,      // Normalde WB stall olmaz ama tutarlılık için var
    input  logic        flush,      // Trap sırasında flush edilir

    // MEM Aşaması Girişleri
    input  logic [31:0] mem_pc,
    input  logic [31:0] mem_instruction,
    input  logic [31:0] mem_alu_result,
    input  logic [31:0] mem_read_data,
    input  logic [31:0] mem_write_data,
    input  logic [3:0]  mem_byte_enable,
    input  logic [4:0]  mem_rd_addr,

    // MEM Aşaması Kontrol Girişleri (WB'ye aktarılacaklar)
    input  logic        mem_reg_write,
    input  logic        mem_mem_write,
    input  logic        mem_mem_to_reg,
    input  logic        mem_mret_en,
    input  logic        mem_csr_reg_en,
    input  logic        mem_csr_write_en,
    input  logic [11:0] mem_csr_addr,
    input  logic [31:0] mem_csr_new_value,

    input  logic        mem_exception_valid,
    input  logic [31:0] mem_exception_cause,
    input  logic [31:0] mem_exception_val,
    input  logic        mem_valid,

    // WB Aşaması Çıkışları
    output logic [31:0] wb_pc,
    output logic [31:0] wb_instruction,
    output logic [31:0] wb_alu_result,
    output logic [31:0] wb_read_data,
    output logic [31:0] wb_write_data_mem,
    output logic [3:0]  wb_byte_enable,
    output logic [4:0]  wb_rd_addr,

    // WB Aşaması Kontrol Çıkışları
    output logic        wb_reg_write,
    output logic        wb_mem_write,
    output logic        wb_mem_to_reg,
    output logic        wb_mret_en,
    output logic        wb_csr_reg_en,
    output logic        wb_csr_write_en,
    output logic [11:0] wb_csr_addr,
    output logic [31:0] wb_csr_new_value,

    output logic        wb_exception_valid,
    output logic [31:0] wb_exception_cause,
    output logic [31:0] wb_exception_val,
    output logic        wb_valid
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wb_pc              <= 32'b0;
            wb_instruction     <= 32'h00000013;
            wb_alu_result      <= 32'b0;
            wb_read_data       <= 32'b0;
            wb_write_data_mem  <= 32'b0;
            wb_byte_enable     <= 4'b0;
            wb_rd_addr         <= 5'b0;

            wb_reg_write       <= 1'b0;
            wb_mem_write       <= 1'b0;
            wb_mem_to_reg      <= 1'b0;
            wb_mret_en         <= 1'b0;
            wb_csr_reg_en      <= 1'b0;
            wb_csr_write_en    <= 1'b0;
            wb_csr_addr        <= 12'b0;
            wb_csr_new_value   <= 32'b0;

            wb_exception_valid <= 1'b0;
            wb_exception_cause <= 32'b0;
            wb_exception_val   <= 32'b0;
            wb_valid           <= 1'b0;
        end else if (flush) begin
            wb_pc              <= 32'b0;
            wb_instruction     <= 32'h00000013;
            wb_alu_result      <= 32'b0;
            wb_read_data       <= 32'b0;
            wb_write_data_mem  <= 32'b0;
            wb_byte_enable     <= 4'b0;
            wb_rd_addr         <= 5'b0;

            wb_reg_write       <= 1'b0; // İPTAL
            wb_mem_write       <= 1'b0;
            wb_mem_to_reg      <= 1'b0;
            wb_mret_en         <= 1'b0; // İPTAL
            wb_csr_reg_en      <= 1'b0; // İPTAL
            wb_csr_write_en    <= 1'b0; // İPTAL
            wb_csr_addr        <= 12'b0;
            wb_csr_new_value   <= 32'b0;

            wb_exception_valid <= 1'b0;
            wb_exception_cause <= 32'b0;
            wb_exception_val   <= 32'b0;
            wb_valid           <= 1'b0;
        end else if (!stall) begin
            wb_pc              <= mem_pc;
            wb_instruction     <= mem_instruction;
            wb_alu_result      <= mem_alu_result;
            wb_read_data       <= mem_read_data;
            wb_write_data_mem  <= mem_write_data;
            wb_byte_enable     <= mem_byte_enable;
            wb_rd_addr         <= mem_rd_addr;

            wb_reg_write       <= mem_reg_write;
            wb_mem_write       <= mem_mem_write;
            wb_mem_to_reg      <= mem_mem_to_reg;
            wb_mret_en         <= mem_mret_en;
            wb_csr_reg_en      <= mem_csr_reg_en;
            wb_csr_write_en    <= mem_csr_write_en;
            wb_csr_addr        <= mem_csr_addr;
            wb_csr_new_value   <= mem_csr_new_value;

            wb_exception_valid <= mem_exception_valid;
            wb_exception_cause <= mem_exception_cause;
            wb_exception_val   <= mem_exception_val;
            wb_valid           <= mem_valid;
        end
    end

endmodule
