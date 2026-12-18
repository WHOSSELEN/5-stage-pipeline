`timescale 1ns/1ps
import riscv_pkg::*;
module tb_sva;
    logic clk=0,rst_n=0; logic [31:0] imem_addr,imem_data=32'h13;
    logic [31:0] dmem_addr,dmem_write_data,dmem_read_data=0;
    logic [3:0] dmem_byte_enable; logic dmem_write_en,dmem_read_en;
    logic [31:0] imem[0:63], previous_pc; logic previous_hold; int errors=0;
    cpu dut(.clk(clk),.rst_n(rst_n),.irq_m_timer(1'b0),.imem_addr(imem_addr),
      .imem_data(imem_data),.dmem_addr(dmem_addr),.dmem_write_data(dmem_write_data),
      .dmem_byte_enable(dmem_byte_enable),.dmem_write_en(dmem_write_en),
      .dmem_read_en(dmem_read_en),.dmem_read_data(dmem_read_data));
    always #5 clk=~clk;
    always_ff @(posedge clk) imem_data<=imem[imem_addr[7:2]];
    always_ff @(posedge clk) begin
      if(!rst_n) begin previous_pc<=0; previous_hold<=0; end else begin
        if(imem_addr[1:0]!=0) errors++;
        if((dut.u_datapath.id_rs1_addr==0 && dut.u_datapath.id_rs1_data!==0)||
           (dut.u_datapath.id_rs2_addr==0 && dut.u_datapath.id_rs2_data!==0)) errors++;
        if(dmem_write_en && !(dut.u_datapath.wb_valid && dut.u_datapath.wb_mem_write &&
           !dut.u_datapath.wb_exception_valid)) errors++;
        if(dmem_write_en && dmem_byte_enable==0) errors++;
        if(previous_hold && imem_addr!=previous_pc) errors++;
        previous_pc<=imem_addr;
        previous_hold<=dut.u_datapath.pc_stall||dut.u_datapath.mem_port_conflict;
      end
    end
    integer i; initial begin
      for(i=0;i<64;i++) imem[i]=32'h13;
      imem[0]=32'h01400093; imem[1]=32'h00300113;
      imem[2]=32'h022081b3; imem[3]=32'h0220c233;
      repeat(2) @(posedge clk); rst_n=1; repeat(80) @(posedge clk);
      if(errors) $fatal(1,"tb_sva failed");
      $display("tb_sva PASSED: five pipeline properties held"); $finish;
    end
endmodule
