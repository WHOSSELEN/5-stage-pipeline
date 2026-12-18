// ============================================================
// Module  : cpu
// Purpose : Top-level RV32IM CPU core (5-Stage Pipelined)
//           Instantiates the pipelined datapath.
// ============================================================
module cpu #(
    parameter logic [31:0] PC_RESET = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst_n,

    // Machine timer interrupt from peripheral bus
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
    datapath #(
        .PC_RESET (PC_RESET)
    ) u_datapath (
        .clk              (clk),
        .rst_n            (rst_n),
        .irq_m_timer      (irq_m_timer),
        .imem_addr        (imem_addr),
        .imem_data        (imem_data),
        .dmem_addr        (dmem_addr),
        .dmem_write_data  (dmem_write_data),
        .dmem_byte_enable (dmem_byte_enable),
        .dmem_write_en    (dmem_write_en),
        .dmem_read_en     (dmem_read_en),
        .dmem_read_data   (dmem_read_data)
    );

endmodule
