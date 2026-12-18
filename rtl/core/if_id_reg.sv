// =============================================================================
// Dosya     : if_id_reg.sv
// Modül     : if_id_reg
// Tanım     : 5-Aşamalı RISC-V Boru Hattı için IF/ID Aşamalar Arası Saklayıcı
// Kaynak    : [Patterson & Hennessy Section 4.6 - Pipelined Datapath]
// Neden     : Komut Alma (IF) aşamasında bellekten çekilen 32-bitlik komut kelimesini
//             ve komut adresini (PC) saat darbesiyle yakalayarak Çözümleme (ID)
//             aşamasına aktarır. Boru hattının bağımsız çevrimlerde paralel çalışmasını
//             ve hazard durumlarında akışın kontrol edilmesini (Stall/Flush) sağlar.
// =============================================================================

import riscv_pkg::*;

module if_id_reg (
    input  logic        clk,           // Sistem saat sinyali
    input  logic        rst_n,         // Asenkron aktif-düşük reset sinyali
    input  logic        stall,         // Dondurma sinyali (Load-Use hazard veya MDU stall durumunda mevcut değer korunur)
    input  logic        flush,         // Temizleme sinyali (Misprediction veya Trap durumunda boru hattına NOP basar)

    // IF (Instruction Fetch) Aşaması Girişleri
    input  logic [31:0] if_pc,          // Çekilen komutun adresi (Program Counter)
    input  logic [31:0] if_pc_plus4,    // Varsayılan sonraki komut adresi (PC + 4)
    input  logic [31:0] if_instruction, // IMEM'den okunan 32-bit ham komut kelimesi
    input  logic        if_valid,       // Komut geçerlilik bayrağı

    // ID (Instruction Decode) Aşaması Çıkışları
    output logic [31:0] id_pc,          // ID aşamasına iletilen komut adresi
    output logic [31:0] id_pc_plus4,    // ID aşamasına iletilen PC + 4 adresi
    output logic [31:0] id_instruction, // ID aşamasına iletilen 32-bit komut kelimesi
    output logic        id_valid        // ID aşamasına iletilen geçerlilik bayrağı
);
    logic flush_reg;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) flush_reg <= 1'b1;
        else if (flush) flush_reg <= 1'b1;
        else if (!stall) flush_reg <= 1'b0;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Donanım Reset Durumu
            id_pc          <= 32'h00000000;
            id_pc_plus4    <= 32'h00000004;
            id_valid       <= 1'b0;
        end else if (flush) begin
            // Boru Hattı Temizleme (Flush)
            id_pc          <= 32'h00000000;
            id_pc_plus4    <= 32'h00000004;
            id_valid       <= 1'b0;
        end else if (!stall) begin
            // Normal Çevrimsel Aktarım
            id_pc          <= if_pc;
            id_pc_plus4    <= if_pc_plus4;
            id_valid       <= if_valid;
        end
        // Duraklatma (stall == 1) durumunda saklayıcı içeriği sabit kalır.
    end

    logic [31:0] saved_instruction;
    logic        use_saved;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            saved_instruction <= 32'h00000013;
            use_saved <= 1'b0;
        end else if (flush) begin
            use_saved <= 1'b0;
        end else if (stall) begin
            if (!use_saved) begin
                saved_instruction <= if_instruction;
                use_saved <= 1'b1;
            end
        end else begin
            use_saved <= 1'b0;
        end
    end

    // Instruction memory on FPGA is usually synchronous (1 cycle latency BRAM).
    // The BRAM's output register acts as the pipeline register.
    // We only multiplex NOP on flush.
    // If we are stalling, the BRAM will fetch the next instruction and we will lose
    // the current one, so we must use a saved copy.
    assign id_instruction = flush_reg ? 32'h00000013 : (use_saved ? saved_instruction : if_instruction);

endmodule
