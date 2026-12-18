// ============================================================
// Module  : datapath
// Purpose : CPU datapath for RV32IM 5-Stage Pipelined Implementation
//           Connects pipeline stages, ALUs, Memory, CSRs, and Hazards
// ============================================================

import riscv_pkg::*;
import alu_ops::*;

module datapath #(
    parameter logic [31:0] PC_RESET = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst_n,

    // External interrupt request
    input  logic        irq_m_timer,

    // Instruction memory interface
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_data,

    // Data memory interface
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_write_data,
    output logic [3:0]  dmem_byte_enable,
    output logic        dmem_write_en,
    output logic        dmem_read_en,
    input  logic [31:0] dmem_read_data
);
    // ============================================================
    // PIPELINE SIGNALS
    // ============================================================

    // --- Hazard Unit Signals ---
    logic pc_stall, if_id_stall, if_id_flush;
    logic id_ex_stall, id_ex_flush;
    logic ex_mem_stall, ex_mem_flush;

    // --- IF (Instruction Fetch) Stage ---
    logic [31:0] if_pc;
    logic [31:0] if_pc_next;
    logic [31:0] if_pc_plus4;
    logic [31:0] if_instruction;

    // --- ID (Instruction Decode) Stage ---
    logic [31:0] id_pc, id_pc_plus4, id_instruction;
    logic        id_valid;
    logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
    logic [31:0] id_rs1_data, id_rs2_data, id_imm;
    logic [1:0]  id_alu_src_a_sel;
    logic [4:0]  id_alu_operation;
    logic        id_alu_src_b, id_reg_write, id_mem_read, id_mem_write, id_mem_to_reg;
    logic        id_jump, id_branch;
    logic [1:0]  id_pc_src;
    logic        id_mdu_start, id_mret_en, id_csr_reg_en, id_csr_write_en;
    logic [11:0] id_csr_addr;
    logic        id_exception_valid;
    logic [31:0] id_exception_cause, id_exception_val;
    logic        id_illegal, id_ecall, id_ebreak;

    // --- EX (Execute) Stage ---
    logic [31:0] ex_pc, ex_instruction, ex_rs1_data, ex_rs2_data, ex_imm;
    logic [4:0]  ex_rs1_addr, ex_rs2_addr, ex_rd_addr;
    logic [1:0]  ex_alu_src_a_sel;
    logic [4:0]  ex_alu_operation;
    logic        ex_alu_src_b, ex_reg_write, ex_mem_read, ex_mem_write, ex_mem_to_reg;
    logic        ex_jump, ex_branch;
    logic [1:0]  ex_pc_src;
    logic        ex_mdu_start, ex_mret_en, ex_csr_reg_en, ex_csr_write_en;
    logic [11:0] ex_csr_addr;
    logic        ex_exception_valid;
    logic [31:0] ex_exception_cause, ex_exception_val;
    logic        ex_valid;

    logic [31:0] ex_alu_a, ex_alu_b, ex_alu_result;
    logic [31:0] ex_rs1_forwarded, ex_rs2_forwarded;
    logic [1:0]  forward_a, forward_b;
    logic        ex_mdu_busy, ex_mdu_done;
    logic [31:0] ex_mdu_result;
    logic [31:0] ex_final_result;
    logic [31:0] ex_pc_target;
    logic        ex_branch_taken, ex_jump_taken;
    logic        fetch_addr_misaligned;
    logic [31:0] ex_csr_operand, ex_csr_old_value, ex_csr_new_value;

    // --- MEM (Memory) Stage ---
    logic [31:0] mem_pc, mem_instruction, mem_alu_result, mem_rs2_data;
    logic [4:0]  mem_rd_addr;
    logic        mem_reg_write, mem_mem_read, mem_mem_write, mem_mem_to_reg;
    logic        mem_mret_en, mem_csr_reg_en, mem_csr_write_en;
    logic [11:0] mem_csr_addr;
    logic [31:0] mem_csr_new_value;
    logic        mem_exception_valid;
    logic [31:0] mem_exception_cause, mem_exception_val;
    logic        mem_valid;

    logic [31:0] mem_read_data;
    logic        mem_addr_misaligned;
    logic        mem_read_done;

    // --- WB (Writeback / Commit) Stage ---
    logic [31:0] wb_pc, wb_instruction, wb_alu_result, wb_read_data;
    logic [31:0] wb_store_data, wb_csr_new_value;
    logic [3:0]  wb_store_byte_enable;
    logic [4:0]  wb_rd_addr;
    logic        wb_reg_write, wb_mem_write, wb_mem_to_reg;
    logic        wb_mret_en, wb_csr_reg_en, wb_csr_write_en;
    logic [11:0] wb_csr_addr;
    logic        wb_exception_valid;
    logic [31:0] wb_exception_cause, wb_exception_val;
    logic        wb_valid;

    logic [31:0] wb_write_data;

    // CSRs
    logic [31:0] csr_rdata, mtvec_out, mepc_out;
    logic        irq_pending;
    logic [1:0]  csr_op;

    // Trap logic
    logic wb_trap_en;
    logic mem_port_conflict;
    assign wb_trap_en = wb_exception_valid ||
                        (irq_pending && wb_valid && !wb_csr_write_en);
    assign mem_port_conflict = wb_mem_write && wb_valid &&
                               !wb_exception_valid && mem_mem_read && mem_valid;

    // ============================================================
    // IF (INSTRUCTION FETCH) STAGE
    // ============================================================
    always_ff @(posedge clk) begin
        if (!rst_n)
            if_pc <= PC_RESET;
        else if (!pc_stall && !mem_port_conflict)
            if_pc <= if_pc_next;
    end

    assign if_pc_plus4 = if_pc + 4;
    assign imem_addr = if_pc;
    assign if_instruction = imem_data;

    // PC Next Logic (Prioritize WB traps > EX branches > PC+4)
    always @(*) begin
        if (wb_trap_en) begin // Trap at WB
            if_pc_next = mtvec_out;
        end else if (wb_mret_en && !wb_exception_valid) begin
            if_pc_next = mepc_out;
        end else if ((ex_branch_taken || ex_jump_taken) && !fetch_addr_misaligned) begin
            if_pc_next = ex_pc_target;
        end else begin
            if_pc_next = if_pc_plus4;
        end
    end

    // Pipeline Register: IF/ID
    // Also flush IF/ID if WB takes a trap or MRET!
    logic if_id_flush_actual;
    assign if_id_flush_actual = if_id_flush || wb_trap_en || wb_mret_en;

    if_id_reg u_if_id_reg (
        .clk            (clk),
        .rst_n          (rst_n),
        .stall          (if_id_stall || mem_port_conflict),
        .flush          (if_id_flush_actual),
        .if_pc          (if_pc),
        .if_pc_plus4    (if_pc_plus4),
        .if_instruction (if_instruction),
        .if_valid       (1'b1), // Always valid unless flushed (handled inside reg)
        .id_pc          (id_pc),
        .id_pc_plus4    (id_pc_plus4),
        .id_instruction (id_instruction),
        .id_valid       (id_valid)
    );

    // ============================================================
    // ID (INSTRUCTION DECODE) STAGE
    // ============================================================
    assign id_rs1_addr = id_instruction[19:15];
    assign id_rs2_addr = id_instruction[24:20];
    assign id_rd_addr  = id_instruction[11:7];
    assign id_csr_addr = id_instruction[31:20];

    register_file u_register_file (
        .clk          (clk),
        .read_addr_1  (id_rs1_addr),
        .read_data_1  (id_rs1_data),
        .read_addr_2  (id_rs2_addr),
        .read_data_2  (id_rs2_data),
        .write_enable (wb_reg_write && !wb_exception_valid && wb_valid), // Trap iptal
        .write_addr   (wb_rd_addr),
        .write_data   (wb_write_data)
    );

    imm_gen u_imm_gen (
        .instruction (id_instruction),
        .imm_out     (id_imm)
    );

    control_unit u_control_unit (
        .instruction         (id_instruction),
        .alu_src_a_sel       (id_alu_src_a_sel),
        .alu_operation       (id_alu_operation),
        .alu_src_b           (id_alu_src_b),
        .reg_write           (id_reg_write),
        .mem_read            (id_mem_read),
        .mem_write           (id_mem_write),
        .mem_to_reg          (id_mem_to_reg),
        .jump                (id_jump),
        .branch              (id_branch),
        .pc_src              (id_pc_src),
        .mdu_start           (id_mdu_start),
        .mret_en             (id_mret_en),
        .csr_reg_en          (id_csr_reg_en),
        .csr_write_en        (id_csr_write_en),
        .illegal_instruction (id_illegal),
        .ecall               (id_ecall),
        .ebreak              (id_ebreak)
    );

    // Exception grouping in ID
    always @(*) begin
        id_exception_valid = 1'b0;
        id_exception_cause = 32'b0;
        id_exception_val   = 32'b0;

        if (id_valid) begin
            if (id_illegal) begin
                id_exception_valid = 1'b1;
                id_exception_cause = EXC_ILLEGAL_INSTR;
                id_exception_val   = id_instruction;
            end else if (id_ecall) begin
                id_exception_valid = 1'b1;
                id_exception_cause = EXC_ECALL_M;
            end else if (id_ebreak) begin
                id_exception_valid = 1'b1;
                id_exception_cause = EXC_EBREAK;
            end
        end
    end

    // Pipeline Register: ID/EX
    logic id_ex_flush_actual;
    assign id_ex_flush_actual = (id_ex_flush && !mem_port_conflict) || wb_trap_en || wb_mret_en;

    id_ex_reg u_id_ex_reg (
        .clk                (clk),
        .rst_n              (rst_n),
        .stall              (id_ex_stall || mem_port_conflict),
        .flush              (id_ex_flush_actual),

        .id_pc              (id_pc),
        .id_instruction     (id_instruction),
        .id_rs1_data        (id_rs1_data),
        .id_rs2_data        (id_rs2_data),
        .id_imm             (id_imm),
        .id_rs1_addr        (id_rs1_addr),
        .id_rs2_addr        (id_rs2_addr),
        .id_rd_addr         (id_rd_addr),

        .id_alu_src_a_sel   (id_alu_src_a_sel),
        .id_alu_operation   (id_alu_operation),
        .id_alu_src_b       (id_alu_src_b),
        .id_reg_write       (id_reg_write),
        .id_mem_read        (id_mem_read),
        .id_mem_write       (id_mem_write),
        .id_mem_to_reg      (id_mem_to_reg),
        .id_jump            (id_jump),
        .id_branch          (id_branch),
        .id_pc_src          (id_pc_src),
        .id_mdu_start       (id_mdu_start),
        .id_mret_en         (id_mret_en),
        .id_csr_reg_en      (id_csr_reg_en),
        .id_csr_write_en    (id_csr_write_en),
        .id_csr_addr        (id_csr_addr),

        .id_exception_valid (id_exception_valid),
        .id_exception_cause (id_exception_cause),
        .id_exception_val   (id_exception_val),
        .id_valid           (id_valid),

        .ex_pc              (ex_pc),
        .ex_instruction     (ex_instruction),
        .ex_rs1_data        (ex_rs1_data),
        .ex_rs2_data        (ex_rs2_data),
        .ex_imm             (ex_imm),
        .ex_rs1_addr        (ex_rs1_addr),
        .ex_rs2_addr        (ex_rs2_addr),
        .ex_rd_addr         (ex_rd_addr),

        .ex_alu_src_a_sel   (ex_alu_src_a_sel),
        .ex_alu_operation   (ex_alu_operation),
        .ex_alu_src_b       (ex_alu_src_b),
        .ex_reg_write       (ex_reg_write),
        .ex_mem_read        (ex_mem_read),
        .ex_mem_write       (ex_mem_write),
        .ex_mem_to_reg      (ex_mem_to_reg),
        .ex_jump            (ex_jump),
        .ex_branch          (ex_branch),
        .ex_pc_src          (ex_pc_src),
        .ex_mdu_start       (ex_mdu_start),
        .ex_mret_en         (ex_mret_en),
        .ex_csr_reg_en      (ex_csr_reg_en),
        .ex_csr_write_en    (ex_csr_write_en),
        .ex_csr_addr        (ex_csr_addr),

        .ex_exception_valid (ex_exception_valid),
        .ex_exception_cause (ex_exception_cause),
        .ex_exception_val   (ex_exception_val),
        .ex_valid           (ex_valid)
    );

    // ============================================================
    // EX (EXECUTE) STAGE
    // ============================================================
    forwarding_unit u_forwarding_unit (
        .id_ex_rs1_addr   (ex_rs1_addr),
        .id_ex_rs2_addr   (ex_rs2_addr),
        .ex_mem_reg_write (mem_reg_write),
        .ex_mem_rd_addr   (mem_rd_addr),
        .mem_wb_reg_write (wb_reg_write),
        .mem_wb_rd_addr   (wb_rd_addr),
        .forward_a        (forward_a),
        .forward_b        (forward_b)
    );

    // Forwarding Muxes
    always @(*) begin
        case (forward_a)
            2'b10:   ex_rs1_forwarded = mem_alu_result; // From EX/MEM
            2'b01:   ex_rs1_forwarded = wb_write_data;  // From MEM/WB
            default: ex_rs1_forwarded = ex_rs1_data;
        endcase
    end

    always @(*) begin
        case (forward_b)
            2'b10:   ex_rs2_forwarded = mem_alu_result; // From EX/MEM
            2'b01:   ex_rs2_forwarded = wb_write_data;  // From MEM/WB
            default: ex_rs2_forwarded = ex_rs2_data;
        endcase
    end

    // ALU Operand Muxes
    always @(*) begin
        case (ex_alu_src_a_sel)
            2'b01:   ex_alu_a = ex_pc;
            2'b10:   ex_alu_a = 32'b0;
            default: ex_alu_a = ex_rs1_forwarded;
        endcase
    end

    assign ex_alu_b = ex_alu_src_b ? ex_imm : ex_rs2_forwarded;

    alu u_alu (
        .operation (ex_alu_operation),
        .operand_a (ex_alu_a),
        .operand_b (ex_alu_b),
        .result    (ex_alu_result),
        .zero      () // We evaluate branch explicitly below
    );

    mdu u_mdu (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (ex_mdu_start && ex_valid && !ex_mdu_busy && !ex_mdu_done && !wb_exception_valid && !wb_mret_en && !irq_pending),
        .operation (ex_alu_operation),
        .operand_a (ex_alu_a),
        .operand_b (ex_alu_b),
        .result    (ex_mdu_result),
        .busy      (ex_mdu_busy),
        .done      (ex_mdu_done)
    );

    // assign ex_final_result = (ex_mdu_start || ex_mdu_busy || ex_mdu_done) ? ex_mdu_result : ex_alu_result;

    // Branch Evaluation
    logic eq, lt, ltu;
    assign eq  = (ex_rs1_forwarded == ex_rs2_forwarded);
    assign lt  = ($signed(ex_rs1_forwarded) < $signed(ex_rs2_forwarded));
    assign ltu = (ex_rs1_forwarded < ex_rs2_forwarded);

    logic [2:0] ex_funct3;
    assign ex_funct3 = ex_instruction[14:12];

    always @(*) begin
        ex_branch_taken = 1'b0;
        if (ex_branch && ex_valid) begin
            case (ex_funct3)
                F3_BEQ:  ex_branch_taken = eq;
                F3_BNE:  ex_branch_taken = !eq;
                F3_BLT:  ex_branch_taken = lt;
                F3_BGE:  ex_branch_taken = !lt;
                F3_BLTU: ex_branch_taken = ltu;
                F3_BGEU: ex_branch_taken = !ltu;
                default: ex_branch_taken = 1'b0;
            endcase
        end
    end

    assign ex_jump_taken = ex_jump && ex_valid;

    // Target Calculation for Branch / Jump
    always @(*) begin
        if (ex_pc_src == 2'b10) // JALR
            ex_pc_target = (ex_rs1_forwarded + ex_imm) & ~32'b1;
        else
            ex_pc_target = ex_pc + ex_imm; // Branch & JAL
    end

    assign fetch_addr_misaligned = (ex_branch_taken || ex_jump_taken) && ex_pc_target[1];

    // Exception override in EX (Fetch misalignment from branches)
    logic ex_final_exception_valid;
    logic [31:0] ex_final_exception_cause, ex_final_exception_val;
    always @(*) begin
        ex_final_exception_valid = ex_exception_valid;
        ex_final_exception_cause = ex_exception_cause;
        ex_final_exception_val   = ex_exception_val;

        if (!ex_exception_valid && fetch_addr_misaligned && ex_valid) begin
            ex_final_exception_valid = 1'b1;
            ex_final_exception_cause = EXC_FETCH_MISALIGN;
            ex_final_exception_val   = ex_pc_target;
        end
    end

    hazard_unit u_hazard_unit (
        .id_ex_mem_read  (ex_mem_read),
        .id_ex_rd_addr   (ex_rd_addr),
        .if_id_rs1_addr  (id_rs1_addr),
        .if_id_rs2_addr  (id_rs2_addr),
        .ex_branch_taken (ex_branch_taken),
        .ex_jump_taken   (ex_jump_taken),
        .ex_mdu_start    (ex_mdu_start),
        .ex_mdu_busy     (ex_mdu_busy),
        .ex_mdu_done     (ex_mdu_done),

        .pc_stall        (pc_stall),
        .if_id_stall     (if_id_stall),
        .if_id_flush     (if_id_flush),
        .id_ex_stall     (id_ex_stall),
        .id_ex_flush     (id_ex_flush),
        .ex_mem_stall    (ex_mem_stall),
        .ex_mem_flush    (ex_mem_flush),

        .wb_trap_en      (wb_trap_en),
        .wb_mret_en      (wb_mret_en)
    );

    // Pipeline Register: EX/MEM
    logic ex_mem_flush_actual;
    assign ex_mem_flush_actual = (ex_mem_flush && !mem_port_conflict) || wb_trap_en || wb_mret_en;

    ex_mem_reg u_ex_mem_reg (
        .clk                 (clk),
        .rst_n               (rst_n),
        .stall               (ex_mem_stall || mem_port_conflict),
        .flush               (ex_mem_flush_actual),

        .ex_pc               (ex_pc),
        .ex_instruction      (ex_instruction),
        .ex_alu_result       (ex_final_result),
        .ex_rs2_data         (ex_rs2_forwarded), // IMPORTANT: forward rs2 for stores!
        .ex_rd_addr          (ex_rd_addr),

        .ex_reg_write        (ex_reg_write),
        .ex_mem_read         (ex_mem_read),
        .ex_mem_write        (ex_mem_write),
        .ex_mem_to_reg       (ex_mem_to_reg),
        .ex_mret_en          (ex_mret_en),
        .ex_csr_reg_en       (ex_csr_reg_en),
        .ex_csr_write_en     (ex_csr_write_en),
        .ex_csr_addr         (ex_csr_addr),
        .ex_csr_new_value    (ex_csr_new_value),

        .ex_exception_valid  (ex_final_exception_valid),
        .ex_exception_cause  (ex_final_exception_cause),
        .ex_exception_val    (ex_final_exception_val),
        .ex_valid            (ex_valid),

        .mem_pc              (mem_pc),
        .mem_instruction     (mem_instruction),
        .mem_alu_result      (mem_alu_result),
        .mem_rs2_data        (mem_rs2_data),
        .mem_rd_addr         (mem_rd_addr),

        .mem_reg_write       (mem_reg_write),
        .mem_mem_read        (mem_mem_read),
        .mem_mem_write       (mem_mem_write),
        .mem_mem_to_reg      (mem_mem_to_reg),
        .mem_mret_en         (mem_mret_en),
        .mem_csr_reg_en      (mem_csr_reg_en),
        .mem_csr_write_en    (mem_csr_write_en),
        .mem_csr_addr        (mem_csr_addr),
        .mem_csr_new_value   (mem_csr_new_value),

        .mem_exception_valid (mem_exception_valid),
        .mem_exception_cause (mem_exception_cause),
        .mem_exception_val   (mem_exception_val),
        .mem_valid           (mem_valid)
    );

    // ============================================================
    // MEM (MEMORY) STAGE
    // ============================================================

    // Check Misaligned Load/Store
    logic [2:0] mem_funct3;
    assign mem_funct3 = mem_instruction[14:12];

    always @(*) begin
        mem_addr_misaligned = 1'b0;
        if (mem_mem_read || mem_mem_write) begin
            case (mem_funct3)
                F3_LW, F3_SW:         mem_addr_misaligned = (mem_alu_result[1:0] != 2'b00);
                F3_LH, F3_LHU, F3_SH: mem_addr_misaligned = mem_alu_result[0];
                default:              mem_addr_misaligned = 1'b0; // byte
            endcase
        end
    end

    logic mem_final_exception_valid;
    logic [31:0] mem_final_exception_cause, mem_final_exception_val;
    always @(*) begin
        mem_final_exception_valid = mem_exception_valid;
        mem_final_exception_cause = mem_exception_cause;
        mem_final_exception_val   = mem_exception_val;

        if (!mem_exception_valid && mem_addr_misaligned && mem_valid) begin
            mem_final_exception_valid = 1'b1;
            mem_final_exception_cause = mem_mem_write ? EXC_STORE_MISALIGN : EXC_LOAD_MISALIGN;
            mem_final_exception_val   = mem_alu_result;
        end
    end

    // Aligned Memory Address
    assign dmem_addr = (wb_mem_write && wb_valid && !wb_exception_valid) ?
                       {wb_alu_result[31:2], 2'b00} : {mem_alu_result[31:2], 2'b00};

    // Exception üreten işlemler dış bellek arabirimine aktarılmaz.
    assign dmem_read_en = mem_mem_read && mem_valid && !mem_final_exception_valid &&
                          !(wb_mem_write && wb_valid && !wb_exception_valid);

    // Data memory formatting (WRITE)
    logic [1:0] off;
    assign off = mem_alu_result[1:0];

    logic [31:0] sb_data;
    logic [31:0] sh_data;
    logic [31:0] mem_store_write_data;
    logic [3:0]  mem_store_byte_enable;
    assign sb_data = {4{mem_rs2_data[7:0]}};
    assign sh_data = {2{mem_rs2_data[15:0]}};

    always @(*) begin
        mem_store_write_data = mem_rs2_data;
        mem_store_byte_enable = 4'b0000;
        if (mem_mem_write && mem_valid && !mem_final_exception_valid) begin
            case (mem_funct3)
                F3_SB: begin
                    mem_store_write_data = sb_data;
                    mem_store_byte_enable = 4'b0001 << off;
                end
                F3_SH: begin
                    mem_store_write_data = sh_data;
                    mem_store_byte_enable = 4'b0011 << off;
                end
                F3_SW: begin
                    mem_store_write_data = mem_rs2_data;
                    mem_store_byte_enable = 4'b1111;
                end
            endcase
        end
    end
    // Store verisi ve byte-enable bilgisi WB commit aşamasına taşınır.

    // Pipeline Register: MEM/WB
    logic mem_wb_flush_actual;
    assign mem_wb_flush_actual = wb_trap_en || wb_mret_en || mem_port_conflict;

    mem_wb_reg u_mem_wb_reg (
        .clk                 (clk),
        .rst_n               (rst_n),
        .stall               (1'b0),
        .flush               (mem_wb_flush_actual),

        .mem_pc              (mem_pc),
        .mem_instruction     (mem_instruction),
        .mem_alu_result      (mem_alu_result),
        .mem_read_data       (32'b0), // Not used, BRAM gives data directly to WB
        .mem_write_data      (mem_store_write_data),
        .mem_byte_enable     (mem_store_byte_enable),
        .mem_rd_addr         (mem_rd_addr),

        .mem_reg_write       (mem_reg_write),
        .mem_mem_write       (mem_mem_write),
        .mem_mem_to_reg      (mem_mem_to_reg),
        .mem_mret_en         (mem_mret_en),
        .mem_csr_reg_en      (mem_csr_reg_en),
        .mem_csr_write_en    (mem_csr_write_en),
        .mem_csr_addr        (mem_csr_addr),
        .mem_csr_new_value   (mem_csr_new_value),

        .mem_exception_valid (mem_final_exception_valid),
        .mem_exception_cause (mem_final_exception_cause),
        .mem_exception_val   (mem_final_exception_val),
        .mem_valid           (mem_valid),

        .wb_pc               (wb_pc),
        .wb_instruction      (wb_instruction),
        .wb_alu_result       (wb_alu_result),
        .wb_read_data        (wb_read_data),
        .wb_write_data_mem   (wb_store_data),
        .wb_byte_enable      (wb_store_byte_enable),
        .wb_rd_addr          (wb_rd_addr),

        .wb_reg_write        (wb_reg_write),
        .wb_mem_write        (wb_mem_write),
        .wb_mem_to_reg       (wb_mem_to_reg),
        .wb_mret_en          (wb_mret_en),
        .wb_csr_reg_en       (wb_csr_reg_en),
        .wb_csr_write_en     (wb_csr_write_en),
        .wb_csr_addr         (wb_csr_addr),
        .wb_csr_new_value    (wb_csr_new_value),

        .wb_exception_valid  (wb_exception_valid),
        .wb_exception_cause  (wb_exception_cause),
        .wb_exception_val    (wb_exception_val),
        .wb_valid            (wb_valid)
    );

    // ============================================================
    // WB (WRITEBACK) STAGE
    // ============================================================
    // Load verisi WB aşamasında instruction türüne göre biçimlendirilir.
    logic wb_mem_read;
    assign wb_mem_read = (wb_instruction[6:0] == OP_I_LOAD) && wb_valid;

    // WB store ile MEM load çakışması, tek portlu bellek için stall ile çözülür.
    logic [1:0] wb_off;
    assign wb_off = wb_alu_result[1:0];
    logic [2:0] wb_funct3;
    assign wb_funct3 = wb_instruction[14:12];
    // Senkron bellek verisi WB aşamasında işaret genişletilir.

    logic [7:0] wb_load_byte;
    logic [15:0] wb_load_half;
    logic [31:0] wb_read_data_formatted;

    always @(*) begin
        case (wb_off)
            2'b00: wb_load_byte = dmem_read_data[7:0];
            2'b01: wb_load_byte = dmem_read_data[15:8];
            2'b10: wb_load_byte = dmem_read_data[23:16];
            2'b11: wb_load_byte = dmem_read_data[31:24];
        endcase

        case (wb_off)
            2'b00: wb_load_half = dmem_read_data[15:0];
            2'b10: wb_load_half = dmem_read_data[31:16];
            default: wb_load_half = 16'b0;
        endcase
    end

    logic [31:0] wb_lb_data_w;
    logic [31:0] wb_lbu_data_w;
    logic [31:0] wb_lh_data_w;
    logic [31:0] wb_lhu_data_w;
    assign wb_lb_data_w = {{24{wb_load_byte[7]}}, wb_load_byte};
    assign wb_lbu_data_w = {24'b0, wb_load_byte};
    assign wb_lh_data_w = {{16{wb_load_half[15]}}, wb_load_half};
    assign wb_lhu_data_w = {16'b0, wb_load_half};

    always @(*) begin
        case (wb_funct3)
            F3_LB:   wb_read_data_formatted = wb_lb_data_w;
            F3_LBU:  wb_read_data_formatted = wb_lbu_data_w;
            F3_LH:   wb_read_data_formatted = wb_lh_data_w;
            F3_LHU:  wb_read_data_formatted = wb_lhu_data_w;
            default: wb_read_data_formatted = dmem_read_data;
        endcase
    end

    assign wb_write_data = wb_mem_to_reg ? wb_read_data_formatted : wb_alu_result;

    assign dmem_write_data = wb_store_data;
    assign dmem_byte_enable = wb_store_byte_enable;
    assign dmem_write_en = wb_mem_write && wb_valid && !wb_exception_valid;

    // CSR instructions read in EX and commit in WB. Pending writes are
    // forwarded to preserve program order for adjacent CSR instructions.
    assign ex_csr_operand = ex_instruction[14] ?
                            {27'b0, ex_instruction[19:15]} : ex_rs1_forwarded;
    always @(*) begin
        if (mem_csr_write_en && mem_valid && (mem_csr_addr == ex_csr_addr))
            ex_csr_old_value = mem_csr_new_value;
        else if (wb_csr_write_en && wb_valid && !wb_exception_valid &&
                 (wb_csr_addr == ex_csr_addr))
            ex_csr_old_value = wb_csr_new_value;
        else
            ex_csr_old_value = csr_rdata;
        case (ex_instruction[13:12])
            2'b01: ex_csr_new_value = ex_csr_operand;
            2'b10: ex_csr_new_value = ex_csr_old_value | ex_csr_operand;
            2'b11: ex_csr_new_value = ex_csr_old_value & ~ex_csr_operand;
            default: ex_csr_new_value = ex_csr_old_value;
        endcase
    end

    csr_file u_csr_file (
        .clk              (clk),
        .rst_n            (rst_n),
        .trap_en          (wb_trap_en),
        .mret_en          (wb_mret_en && wb_valid),
        .trap_cause       (wb_exception_valid ? wb_exception_cause : 32'h80000007),
        .trap_val         (wb_exception_val),
        .trap_pc          (wb_pc),
        .irq_m_timer      (irq_m_timer),
        .csr_addr         (ex_csr_addr),
        .csr_write_addr   (wb_csr_addr),
        .csr_wdata        (wb_csr_new_value),
        .csr_op           (2'b00),
        .csr_write_en     (wb_csr_write_en && wb_valid && !wb_exception_valid),
        .instret_en       (wb_valid && !wb_exception_valid),
        .csr_rdata        (csr_rdata), // Read by EX
        .mtvec_out        (mtvec_out),
        .mepc_out         (mepc_out),
        .irq_pending      (irq_pending)
    );

    // EX sonuç yolu jump, CSR, MDU ve ALU sonuçlarını birleştirir.
    assign ex_final_result = ex_jump ? (ex_pc + 4) :
                             ex_csr_reg_en ? ex_csr_old_value :
                             (ex_mdu_start || ex_mdu_busy || ex_mdu_done) ? ex_mdu_result :
                             ex_alu_result;

endmodule
