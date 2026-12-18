// =============================================================================
// Dosya     : control_unit.sv
// Modül     : control_unit
// Tanım     : 5-Aşamalı Boru Hattı için Tek Çevrimlik Kombinezonsal Komut Çözücü
// Kaynak    : [Hussain & Sarkar (2024)], [Kang & Choi (2025)]
// =============================================================================

import riscv_pkg::*;
import alu_ops::*;

module control_unit (
    input  logic [31:0] instruction,

    // ID Aşaması Kontrol Sinyalleri Çıkışları
    output logic [1:0]  alu_src_a_sel,
    output logic [4:0]  alu_operation,
    output logic        alu_src_b,
    output logic        reg_write,
    output logic        mem_read,
    output logic        mem_write,
    output logic        mem_to_reg,
    output logic        jump,
    output logic        branch,
    output logic [1:0]  pc_src,
    output logic        mdu_start,

    // CSR Kontrol Sinyalleri
    output logic        mret_en,
    output logic        csr_reg_en,
    output logic        csr_write_en,

    // İstisna (Exception) Sinyalleri (ID Aşamasında tespit edilenler)
    output logic        illegal_instruction,
    output logic        ecall,
    output logic        ebreak
);

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;

    assign opcode = instruction[6:0];
    assign funct3 = instruction[14:12];
    assign funct7 = instruction[31:25];

    logic [11:0] csr_addr_w;
    assign csr_addr_w = instruction[31:20];

    logic is_m_op;
    assign is_m_op = (opcode == OP_R) && (funct7 == F7_MEXT);

    logic csr_no_write;
    assign csr_no_write = instruction[13] && (instruction[19:15] == 5'b0);

    logic is_valid_opcode;
    assign is_valid_opcode = (opcode == OP_R)     || (opcode == OP_I_ALU) ||
                             (opcode == OP_I_LOAD) || (opcode == OP_S)    ||
                             (opcode == OP_B)      || (opcode == OP_JAL)  ||
                             (opcode == OP_JALR)   || (opcode == OP_LUI)  ||
                             (opcode == OP_AUIPC)  || (opcode == OP_SYSTEM) ||
                             (opcode == OP_FENCE);

    logic encoding_legal;
    logic csr_supported, csr_read_only;
    always @(*) begin
        csr_supported = (csr_addr_w == CSR_MSTATUS) || (csr_addr_w == CSR_MIE) ||
                        (csr_addr_w == CSR_MTVEC) || (csr_addr_w == CSR_MSCRATCH) ||
                        (csr_addr_w == CSR_MEPC) || (csr_addr_w == CSR_MCAUSE) ||
                        (csr_addr_w == CSR_MTVAL) || (csr_addr_w == CSR_MIP) ||
                        (csr_addr_w == CSR_MHARTID) || (csr_addr_w == CSR_CYCLE) ||
                        (csr_addr_w == CSR_INSTRET);
        csr_read_only = (csr_addr_w == CSR_MIP) || (csr_addr_w == CSR_MHARTID) ||
                        (csr_addr_w == CSR_CYCLE) || (csr_addr_w == CSR_INSTRET);
        encoding_legal = is_valid_opcode;
        case (opcode)
            OP_R: begin
                if (funct7 == F7_MEXT) encoding_legal = 1'b1;
                else if ((funct3 == F3_ADD_SUB) || (funct3 == F3_SR))
                    encoding_legal = (funct7 == F7_NORMAL) || (funct7 == F7_ALT);
                else encoding_legal = (funct7 == F7_NORMAL);
            end
            OP_I_ALU: begin
                if (funct3 == F3_SLL) encoding_legal = (funct7 == F7_NORMAL);
                else if (funct3 == F3_SR)
                    encoding_legal = (funct7 == F7_NORMAL) || (funct7 == F7_ALT);
                else encoding_legal = 1'b1;
            end
            OP_I_LOAD: encoding_legal = (funct3 == F3_LB) || (funct3 == F3_LH) ||
                (funct3 == F3_LW) || (funct3 == F3_LBU) || (funct3 == F3_LHU);
            OP_S: encoding_legal = (funct3 == F3_SB) || (funct3 == F3_SH) || (funct3 == F3_SW);
            OP_B: encoding_legal = (funct3 == F3_BEQ) || (funct3 == F3_BNE) ||
                (funct3 == F3_BLT) || (funct3 == F3_BGE) ||
                (funct3 == F3_BLTU) || (funct3 == F3_BGEU);
            OP_JALR: encoding_legal = (funct3 == 3'b000);
            OP_SYSTEM: begin
                if (funct3 == 3'b000)
                    encoding_legal = (instruction == 32'h0000_0073) ||
                        (instruction == 32'h0010_0073) || (instruction == 32'h3020_0073);
                else
                    encoding_legal = ((funct3 == 3'b001) || (funct3 == 3'b010) ||
                        (funct3 == 3'b011) || (funct3 == 3'b101) ||
                        (funct3 == 3'b110) || (funct3 == 3'b111)) &&
                        csr_supported && !(csr_read_only && !csr_no_write);
            end
            OP_FENCE: encoding_legal = (funct3 == 3'b000) || (funct3 == 3'b001);
            default: ;
        endcase
    end

    // --- Kombinezonsal Çözümleme Mantığı ---
    always @(*) begin
        // Varsayılan Değerler
        alu_src_a_sel = 2'b00;
        alu_src_b     = 0;
        alu_operation = ALU_ADD;
        reg_write     = 0;
        mem_read      = 0;
        mem_write     = 0;
        mem_to_reg    = 0;
        jump          = 0;
        branch        = 0;
        pc_src        = 2'b00;
        mdu_start     = 0;
        mret_en       = 0;
        csr_reg_en    = 0;
        csr_write_en  = 0;
        illegal_instruction = 0;
        ecall         = 0;
        ebreak        = 0;

        if (!encoding_legal) begin
            illegal_instruction = 1;
        end else begin
            case (opcode)
                OP_R: begin
                    reg_write = 1;
                    if (is_m_op) begin
                        mdu_start = 1;
                        case (funct3)
                            3'b000:  alu_operation = ALU_MUL;
                            3'b001:  alu_operation = ALU_MULH;
                            3'b010:  alu_operation = ALU_MULHSU;
                            3'b011:  alu_operation = ALU_MULHU;
                            3'b100:  alu_operation = ALU_DIV;
                            3'b101:  alu_operation = ALU_DIVU;
                            3'b110:  alu_operation = ALU_REM;
                            3'b111:  alu_operation = ALU_REMU;
                            default: alu_operation = ALU_ADD;
                        endcase
                    end else begin
                        case (funct3)
                            F3_ADD_SUB: alu_operation = (funct7 == F7_ALT) ? ALU_SUB : ALU_ADD;
                            F3_AND:     alu_operation = ALU_AND;
                            F3_OR:      alu_operation = ALU_OR;
                            F3_XOR:     alu_operation = ALU_XOR;
                            F3_SLL:     alu_operation = ALU_SLL;
                            F3_SR:      alu_operation = (funct7 == F7_ALT) ? ALU_SRA : ALU_SRL;
                            F3_SLT:     alu_operation = ALU_SLT;
                            F3_SLTU:    alu_operation = ALU_SLTU;
                        endcase
                    end
                end

                OP_I_ALU: begin
                    reg_write = 1;
                    alu_src_b = 1;
                    case (funct3)
                        F3_ADD_SUB: alu_operation = ALU_ADD;
                        F3_AND:     alu_operation = ALU_AND;
                        F3_OR:      alu_operation = ALU_OR;
                        F3_XOR:     alu_operation = ALU_XOR;
                        F3_SLL:     alu_operation = ALU_SLL;
                        F3_SR:      alu_operation = (funct7 == F7_ALT) ? ALU_SRA : ALU_SRL;
                        F3_SLT:     alu_operation = ALU_SLT;
                        F3_SLTU:    alu_operation = ALU_SLTU;
                    endcase
                end

                OP_I_LOAD: begin
                    reg_write     = 1;
                    mem_read      = 1;
                    mem_to_reg    = 1;
                    alu_src_b     = 1;
                    alu_operation = ALU_ADD;
                end

                OP_S: begin
                    mem_write     = 1;
                    alu_src_b     = 1;
                    alu_operation = ALU_ADD;
                end

                OP_B: begin
                    branch        = 1;
                    alu_operation = ALU_SUB; // Karşılaştırma için çıkarma
                end

                OP_JAL: begin
                    jump      = 1;
                    reg_write = 1;
                    pc_src    = 2'b11; // pc_plus4
                end

                OP_JALR: begin
                    jump          = 1;
                    reg_write     = 1;
                    alu_src_a_sel = 2'b00; // rs1
                    pc_src        = 2'b10; // rs1 + imm
                end

                OP_LUI: begin
                    reg_write     = 1;
                    alu_src_a_sel = 2'b10; // 0
                    alu_src_b     = 1;     // imm
                    alu_operation = ALU_ADD;
                end

                OP_AUIPC: begin
                    reg_write     = 1;
                    alu_src_a_sel = 2'b01; // pc
                    alu_src_b     = 1;     // imm
                    alu_operation = ALU_ADD;
                end

                OP_SYSTEM: begin
                    if (funct3 == 3'b000) begin
                        if (csr_addr_w == 12'h302) begin
                            mret_en = 1;
                            jump    = 1;
                        end else if (csr_addr_w == 12'h001) begin
                            ebreak = 1;
                        end else if (csr_addr_w == 12'h000) begin
                            ecall = 1;
                        end else begin
                            illegal_instruction = 1;
                        end
                    end else begin
                        // CSR instructions
                        reg_write    = 1;
                        csr_reg_en   = 1;
                        csr_write_en = ~csr_no_write;
                    end
                end

                OP_FENCE: begin
                    // NOP in our simple implementation
                end

                default: begin
                    illegal_instruction = 1;
                end
            endcase
        end
    end
endmodule
