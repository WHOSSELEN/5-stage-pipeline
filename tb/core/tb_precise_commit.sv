`timescale 1ns/1ps
import riscv_pkg::*;
module tb_precise_commit;
    logic clk=0,rst_n=0; logic [31:0] imem_addr,imem_data=32'h13;
    logic [31:0] dmem_addr,dmem_write_data,dmem_read_data=0;
    logic [3:0] dmem_byte_enable; logic dmem_write_en,dmem_read_en;
    logic [31:0] imem[0:255],dmem[0:255]; int failures=0;
    cpu dut(.clk(clk),.rst_n(rst_n),.irq_m_timer(1'b0),.imem_addr(imem_addr),
      .imem_data(imem_data),.dmem_addr(dmem_addr),.dmem_write_data(dmem_write_data),
      .dmem_byte_enable(dmem_byte_enable),.dmem_write_en(dmem_write_en),
      .dmem_read_en(dmem_read_en),.dmem_read_data(dmem_read_data));
    always #5 clk=~clk;
    always_ff @(posedge clk) begin
      imem_data<=imem[imem_addr[9:2]];
      if(dmem_read_en) dmem_read_data<=dmem[dmem_addr[9:2]];
      if(dmem_write_en) begin
        if(dmem_byte_enable[0]) dmem[dmem_addr[9:2]][7:0]<=dmem_write_data[7:0];
        if(dmem_byte_enable[1]) dmem[dmem_addr[9:2]][15:8]<=dmem_write_data[15:8];
        if(dmem_byte_enable[2]) dmem[dmem_addr[9:2]][23:16]<=dmem_write_data[23:16];
        if(dmem_byte_enable[3]) dmem[dmem_addr[9:2]][31:24]<=dmem_write_data[31:24];
      end
    end
    function automatic [31:0] ei(input int x,input logic[4:0] a,input logic[2:0] f,input logic[4:0] d,input logic[6:0] o); ei={x[11:0],a,f,d,o}; endfunction
    function automatic [31:0] es(input int x,input logic[4:0] b,input logic[4:0] a,input logic[2:0] f,input logic[6:0] o); es={x[11:5],b,a,f,x[4:0],o}; endfunction
    function automatic [31:0] eu(input logic[31:0] x,input logic[4:0] d,input logic[6:0] o); eu={x[31:12],d,o}; endfunction
    function automatic [31:0] cw(input logic[11:0] c,input logic[4:0] a); cw={c,a,3'b001,5'd0,OP_SYSTEM}; endfunction
    integer i; initial begin
      for(i=0;i<256;i++) begin imem[i]=32'h13; dmem[i]=0; end
      imem[0]=eu(0,7,OP_AUIPC); imem[1]=ei(64,7,F3_ADD_SUB,7,OP_I_ALU);
      imem[2]=cw(CSR_MTVEC,7); imem[3]=eu(32'h20000000,5,OP_LUI);
      imem[4]=ei(90,0,F3_ADD_SUB,8,OP_I_ALU); imem[5]=32'h00000073;
      imem[6]=es(0,8,5,F3_SW,OP_S); imem[7]=cw(CSR_MSCRATCH,8);
      imem[8]=32'h0000006f; imem[16]=32'h0000006f;
      repeat(2) @(posedge clk); rst_n=1; repeat(80) @(posedge clk);
      if(dmem[0]!==0) failures++; if(dut.u_datapath.u_csr_file.mscratch_reg!==0) failures++;
      if(dut.u_datapath.u_csr_file.mcause_reg!==EXC_ECALL_M) failures++;
      if(failures) $fatal(1,"tb_precise_commit failed");
      $display("tb_precise_commit PASSED"); $finish;
    end
endmodule
