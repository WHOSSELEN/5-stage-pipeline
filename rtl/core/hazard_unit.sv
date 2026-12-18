// =============================================================================
// Dosya     : hazard_unit.sv
// Modül     : hazard_unit
// Tanım     : 5-Aşamalı RISC-V Boru Hattı için Hazard (Çakışma) Çözüm Birimi
// Kaynak    : [Patterson & Hennessy Section 4.7/4.8, lowRISC Ibex]
// Neden     : Load-Use veri hazardları, Control (Dallanma) hazardları ve
//             Çok çevrimli donanım (MDU) çakışmalarını yönetmek için gerekli
//             Stall (dondurma) ve Flush (temizleme) sinyallerini üretir.
// =============================================================================

module hazard_unit (
    // Load-Use Hazard Tespiti İçin (ID aşamasındaki komut vs EX aşamasındaki Load)
    input  logic       id_ex_mem_read,
    input  logic [4:0] id_ex_rd_addr,
    input  logic [4:0] if_id_rs1_addr,
    input  logic [4:0] if_id_rs2_addr,

    // Control Hazard Tespiti İçin (EX aşamasında dallanma gerçekleşti mi?)
    input  logic       ex_branch_taken, // branch AND alu_result (şart sağlandı)
    input  logic       ex_jump_taken,   // JAL veya JALR

    // MDU Stall Tespiti İçin (EX aşamasında uzun süren çarpma/bölme)
    input  logic       ex_mdu_start,    // MDU işlemi başlıyor
    input  logic       ex_mdu_busy,     // MDU işlemi devam ediyor (mdu_start = 1 veya mdu_done bekleniyor)
    input  logic       ex_mdu_done,     // MDU işlemi bitti

    // Exception / MRET Tespiti (WB aşamasında)
    input  logic       wb_trap_en,      // Interrupt veya Exception
    input  logic       wb_mret_en,      // MRET komutu

    // Çıkışlar: Boru Hattı Saklayıcıları ve PC Kontrolü
    output logic       pc_stall,
    output logic       if_id_stall,
    output logic       if_id_flush,
    output logic       id_ex_stall,
    output logic       id_ex_flush,
    output logic       ex_mem_stall,
    output logic       ex_mem_flush
);
    logic load_use_hazard;

    // Load-Use Tespiti: EX aşamasındaki komut bellekten okuyorsa ve hedef yazmacı,
    // ID aşamasındaki komutun kaynak yazmaçlarından biriyse (ve x0 değilse).
    assign load_use_hazard = id_ex_mem_read && (id_ex_rd_addr != 0) &&
                             ((id_ex_rd_addr == if_id_rs1_addr) || (id_ex_rd_addr == if_id_rs2_addr));

    always @(*) begin
        // Varsayılan: Her şey normal akıyor
        pc_stall      = 0;
        if_id_stall   = 0;
        if_id_flush   = 0;
        id_ex_stall   = 0;
        id_ex_flush   = 0;
        ex_mem_stall  = 0;
        ex_mem_flush  = 0;

        if (wb_trap_en || wb_mret_en) begin
            // WB aşamasında Trap (Exception/Interrupt) veya MRET alındı.
            // İşlenen komuttan sonraki TÜM komutlar (IF, ID, EX, MEM) iptal edilmeli!
            if_id_flush  = 1;
            id_ex_flush  = 1;
            ex_mem_flush = 1;
        end
        else if ((ex_mdu_start || ex_mdu_busy) && !ex_mdu_done) begin
            // MDU Stall: MDU işlemi bitene kadar üst aşamaları dondur.
            // EX aşamasından MEM aşamasına geçerli bir komut geçmesini engellemek için EX/MEM'i flushla.
            // (Yani MDU çalışırken MEM ve WB aşamalarına NOP yolluyoruz ki boş dursunlar)
            pc_stall      = 1;
            if_id_stall   = 1;
            id_ex_stall   = 1;
            ex_mem_flush  = 1;
        end
        else if (ex_branch_taken || ex_jump_taken) begin
            // Control Hazard (Faz 1: Static Predict-Not-Taken):
            // Eğer EX aşamasında bir Branch veya Jump alındığı kesinleşirse,
            // IF ve ID aşamasındaki komutlar yanlıştır (Predict Not Taken yanıldı).
            // Bu iki aşamayı temizle (Flush). -> 2-Cycle Bubble yaratır.
            if_id_flush   = 1;
            id_ex_flush   = 1;
        end
        else if (load_use_hazard) begin
            // Load-Use Hazard:
            // PC ve IF/ID dondurulur ki IF'deki komut kaybolmasın.
            // ID/EX aşamasına kabarcık (Flush/NOP) basılır.
            pc_stall      = 1;
            if_id_stall   = 1;
            id_ex_flush   = 1;
        end
    end

endmodule
