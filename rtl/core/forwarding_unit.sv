// =============================================================================
// Dosya     : forwarding_unit.sv
// Modül     : forwarding_unit
// Tanım     : 5-Aşamalı RISC-V Boru Hattı için Veri İletimi Birimi (Data Forwarding Unit)
// Kaynak    : [Patterson & Hennessy Section 4.7 - Data Hazards & Forwarding]
// Neden     : RAW (Read-After-Write) hazard'ları donanım seviyesinde çözmek için,
//             EX/MEM veya MEM/WB aşamalarındaki güncel sonuçları, henüz ID aşamasından
//             yeni gelmiş eski yazmaç verilerinin yerine ALU girişlerine yönlendirir.
// =============================================================================

module forwarding_unit (
    input  logic [4:0] id_ex_rs1_addr,
    input  logic [4:0] id_ex_rs2_addr,

    input  logic       ex_mem_reg_write,
    input  logic [4:0] ex_mem_rd_addr,

    input  logic       mem_wb_reg_write,
    input  logic [4:0] mem_wb_rd_addr,

    output logic [1:0] forward_a,
    output logic [1:0] forward_b
);
    // Forwarding A (rs1)
    always @(*) begin
        if (ex_mem_reg_write && (ex_mem_rd_addr != 0) && (ex_mem_rd_addr == id_ex_rs1_addr)) begin
            forward_a = 2'b10; // EX/MEM aşamasından taze sonuç
        end else if (mem_wb_reg_write && (mem_wb_rd_addr != 0) && (mem_wb_rd_addr == id_ex_rs1_addr)) begin
            forward_a = 2'b01; // MEM/WB aşamasından daha da taze sonuç
        end else begin
            forward_a = 2'b00; // Normal veri yolu (ID/EX'ten gelen rs1_data)
        end
    end

    // Forwarding B (rs2)
    always @(*) begin
        if (ex_mem_reg_write && (ex_mem_rd_addr != 0) && (ex_mem_rd_addr == id_ex_rs2_addr)) begin
            forward_b = 2'b10; // EX/MEM aşamasından taze sonuç
        end else if (mem_wb_reg_write && (mem_wb_rd_addr != 0) && (mem_wb_rd_addr == id_ex_rs2_addr)) begin
            forward_b = 2'b01; // MEM/WB aşamasından daha da taze sonuç
        end else begin
            forward_b = 2'b00; // Normal veri yolu (ID/EX'ten gelen rs2_data)
        end
    end

endmodule
