// (C) 2001-2024 Intel Corporation. All rights reserved.
// Your use of Intel Corporation's design tools, logic functions and other 
// software and tools, and its AMPP partner logic functions, and any output 
// files from any of the foregoing (including device programming or simulation 
// files), and any associated documentation or information are expressly subject 
// to the terms and conditions of the Intel Program License Subscription 
// Agreement, Intel FPGA IP License Agreement, or other applicable 
// license agreement, including, without limitation, that your use is for the 
// sole purpose of programming logic devices manufactured by Intel and sold by 
// Intel or its authorized distributors.  Please refer to the applicable 
// agreement for further details.


// Copyright 2022 Intel Corporation.
//
// THIS SOFTWARE MAY CONTAIN PREPRODUCTION CODE AND IS PROVIDED BY THE
// COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED
// WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
// MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
// LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
// CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
// SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR
// BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
// WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
// OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE,
// EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
///////////////////////////////////////////////////////////////////////
/*                COHERENCE-COMPLIANCE VALIDATION AFU

  Description   : FPGA CXL Compliance Engine Initiator AFU
                  Speaks to the AXI-to-CCIP+ translator.
                  This afu is the initiatior
                  The axi-to-ccip+ is the responder

  initial -> 07/12/2022 -> Antony Mathew
*/


module cust_afu_wrapper
#(
  parameter MC_CH = 2
)
(
      // Clocks
  input logic  axi4_mm_clk, 

    // Resets
  input logic  axi4_mm_rst_n,
  
  // [harry] AVMM interface - imported from ex_default_csr_top
  input  logic        csr_avmm_clk,
  input  logic        csr_avmm_rstn,  
  output logic        csr_avmm_waitrequest,  
  output logic [63:0] csr_avmm_readdata,
  output logic        csr_avmm_readdatavalid,
  input  logic [63:0] csr_avmm_writedata,
  input  logic [21:0] csr_avmm_address,
  input  logic        csr_avmm_write,
  input  logic        csr_avmm_poison,
  input  logic        csr_avmm_read, 
  input  logic [7:0]  csr_avmm_byteenable,

  //test
  output logic [63:0] pio_tx_header_low,
  output logic [63:0] pio_tx_header_high,
  output logic [63:0] pio_tx_start,
  output logic [63:0] pio_tx_payload,

  //nvme controller 
  output logic o_end_proc,

  //control mc_top
  output ed_mc_axi_if_pkg::t_to_mc_axi4 [1:0] nvme2iafu_to_mc_axi4,
  input ed_mc_axi_if_pkg::t_from_mc_axi4 [1:0] iafu2nvme_from_mc_axi4,

  input ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CH-1:0] iafu2mc_to_nvme_axi4,
  output ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CH-1:0] mc2iafu_from_nvme_axi4,

  output logic [MC_CH-1: 0]   o_arready [1:0],
  output logic [MC_CH-1: 0]   o_awready [1:0],
  output logic [MC_CH-1: 0]   o_wready  [1:0],

  //to PIO
  output logic [63:0]     pio_bar_addr,

  output logic            pio_sqdb_valid,
  output logic [63:0]     pio_sqdb_tail,
  input logic             pio_sqdb_ready,

  output logic            pio_cqdb_valid,
  output logic [63:0]     pio_cqdb_head,
  input logic             pio_cqdb_ready,

  //to CAFU
  output logic [63:0]     afu_init,
  /*
    AXI-MM interface - write address channel
  */
  output logic [11:0]               awid,   //not sure
  output logic [63:0]               awaddr, 
  output logic [9:0]                awlen,  //must tie to 10'd0
  output logic [2:0]                awsize, //must tie to 3'b110 (64B/T)
  output logic [1:0]                awburst,//must tie to 2'b00
  output logic [2:0]                awprot, //must tie to 3'b000
  output logic [3:0]                awqos,  //must tie to 4'b0000
  output logic [5:0]                awuser, //v1.2
  output logic                      awvalid,
  output logic [3:0]                awcache,//must tie to 4'b0000
  output logic [1:0]                awlock, //must tie to 2'b00
  output logic [3:0]                awregion, //must tie to 4'b0000
  output logic [5:0]                awatop,
  input                            awready,
  
  /*
    AXI-MM interface - write data channel
  */
  output logic [511:0]              wdata,
  output logic [(512/8)-1:0]        wstrb,
  output logic                      wlast,
  output logic                      wuser,  //not sure
  output logic                      wvalid,
//  output logic [7:0]                wid, //removed in v3.0.2
   input                            wready,
  
  /*
    AXI-MM interface - write response channel
  */ 
   input [11:0]                     bid,  //not sure
   input [1:0]                      bresp,  //2'b00: OKAY, 2'b01: EXOKAY, 2'b10: SLVERR
   input [3:0]                      buser,  //must tie to 4'b0000
   input                            bvalid,
  output logic                      bready,
  
  /*
    AXI-MM interface - read address channel
  */
  output logic [11:0]               arid, //not sure
  output logic [63:0]               araddr,
  output logic [9:0]                arlen,  //must tie to 10'd0
  output logic [2:0]                arsize, //must tie to 3'b110
  output logic [1:0]                arburst,  //must tie to 2'b00
  output logic [2:0]                arprot, //must tie to 3'b000
  output logic [3:0]                arqos,  //must tie to 4'b0000
  output logic [5:0]                aruser, //4'b0000": non-cacheable, 4'b0001: cacheable shared, 4'b0010: cachebale owned
  output logic                      arvalid,
  output logic [3:0]                arcache,  //must tie to 4'b0000
  output logic [1:0]                arlock, //must tie to 2'b00
  output logic [3:0]                arregion, //must tie to 4'b0000
   input                            arready,

  /*
    AXI-MM interface - read response channel
  */ 
   input [11:0]                     rid,  //not sure
   input [511:0]                    rdata,  
   input [1:0]                      rresp,  //2'b00: OKAY, 2'b01: EXOKAY, 2'b10: SLVERR
   input                            rlast,  
   input                            ruser,  //not sure
   input                            rvalid,
   output logic                     rready
);

localparam Q_CH = 8;        //number of nvme queue used
localparam CH_READ = 1 + 2*Q_CH;     //num of read channel connected to read fifo
localparam CH_WRITE = 1 + 2*Q_CH;    //num of write channel connected to write fifo

//read channel signal 
logic arvalid_ch [0:CH_READ-1];
logic arready_ch [0:CH_READ-1];
logic [11:0] arid_ch [0:CH_READ-1];
logic [5:0] aruser_ch[0:CH_READ-1];
logic [63:0] araddr_ch[0:CH_READ-1];

//write channel signal
logic wvalid_ch [0:CH_WRITE-1];
logic wready_ch [0:CH_WRITE-1];
logic [511:0] wdata_ch [0:CH_WRITE-1];
logic wlast_ch [0:CH_WRITE-1];
logic [(512/8)-1:0] wstrb_ch [0:CH_WRITE-1];

logic awvalid_ch [0:CH_WRITE-1];
logic awready_ch [0:CH_WRITE-1];
logic [11:0] awid_ch [0:CH_WRITE-1];
logic [5:0] awuser_ch [0:CH_WRITE-1];
logic [63:0] awaddr_ch [0:CH_WRITE-1];

// Tied to Zero for all inputs. USER Can Modify

//assign awready = 1'b0;
//assign wready  = 1'b0;
//assign arready = 1'b0;
//assign bid     = 16'h0;
//assign bresp   = 4'h0;  
//assign buser   = 4'h0;
//assign bvalid  = 1'b0;
//
//assign rid     = 16'h0; 
//assign rdata   = 512'h0;
//assign rresp   = 4'h0;
//assign rlast   = 1'b0;
//assign ruser   = 4'h0;
//assign rvalid  = 1'b0;


//  assign  awid         = '0   ; //v3.0
  //assign  awaddr       = '0   ; 
  assign  awlen        = '0   ;
  assign  awsize       = 3'b110   ; //must tie to 3'b110
  assign  awburst      = '0   ;
  assign  awprot       = '0   ;
  assign  awqos        = '0   ;
//  assign  awuser       = '0   ; //v1.2
  //assign  awvalid      = '0   ;
  assign  awcache      = '0   ;
  assign  awlock       = '0   ;
  assign  awregion     = '0   ;
  assign awatop         = '0  ; 
//  assign  wdata        = '1;    //v3.0.3
//  assign  wstrb        = '1   ; //v1.1 
//  assign  wlast        = '1   ; //v1.1
  assign  wuser        = '0   ; //set to not poison in v1.2
//  assign  wvalid       = '1   ; //v1.1
  assign  wid          = '0   ; //not sure
//  assign  bready       = '0   ;//v1.1
//  assign  arid         = '0   ;//v3.0
 //assign  araddr       = '0   ;
  assign  arlen        = '0   ;
  assign  arsize       = 3'b110   ;//must tie to 3'b110
  assign  arburst      = '0   ;
  assign  arprot       = '0   ;
  assign  arqos        = '0   ;
//  assign  aruser       = '0   ; //v1.2
  //assign  arvalid      = 1'b1   ; 
  assign  arcache      = '0   ;
  assign  arlock       = '0   ;
  assign  arregion     = '0   ;
//  assign  rready       = 1'b1   ;//v3.0.5

logic [62:0] ignore, ignore_1, ignore_2, ignore_3;

//input to cdc
logic update_cdc; 
logic nvme_end_proc_cdc;
logic [63:0] sq_addr_cdc  [63:0];
logic [63:0] cq_addr_cdc  [63:0];
logic [63:0] sq_tail_cdc  [63:0];
logic [63:0] cq_head_cdc  [63:0];

logic start_proc_cdc; 
logic end_proc_cdc;
logic [63:0] test_case_cdc;
logic [63:0] page_addr_0_cdc;
logic [63:0] read_data_cdc [7:0];
logic [63:0] write_data_cdc [7:0];

logic [63:0] tx_header_low_cdc;
logic [63:0] tx_header_high_cdc;
logic [63:0] tx_start_cdc;
logic [63:0] tx_payload_cdc;

logic [63:0] host_buf_addr_cdc [63:0];

logic [63:0] pio_bar_addr_cdc;

//output from cdc
logic update_out; 
logic end_proc_out;
logic [63:0] sq_addr_out  [63:0];
logic [63:0] cq_addr_out  [63:0];
logic [63:0] sq_tail_out  [63:0];
logic [63:0] cq_head_out  [63:0];

logic start_proc;
logic end_proc;
logic [63:0] page_addr_0_out; // base address for page 0
logic [63:0] test_case_out; 
logic [63:0] read_data[7:0];
logic [63:0] write_data[7:0];

// logic [63:0] addr_cnt_out;
// logic [63:0] data_cnt_out;
// logic [63:0] resp_cnt_out;

logic [63:0] host_buf_addr_out [63:0];

logic [63:0] pio_bar_addr_out;

logic [63:0] afu_init_cdc;
// logic [63:0] afu_init; //output logic

logic [63:0] delay_cnt_cdc = '0;
logic [63:0] delay_cnt_out;

assign o_end_proc = end_proc_out;
assign pio_bar_addr = pio_bar_addr_out;

//CSR block
cust_afu_csr_avmm_slave cust_afu_csr_avmm_slave_inst(
    .clk          (csr_avmm_clk),
    .reset_n      (csr_avmm_rstn),
    .writedata    (csr_avmm_writedata),
    .read         (csr_avmm_read),
    .write        (csr_avmm_write),
    .byteenable   (csr_avmm_byteenable),
    .readdata     (csr_avmm_readdata),
    .readdatavalid(csr_avmm_readdatavalid),
    .address      (csr_avmm_address),
    .poison       (csr_avmm_poison),
    .waitrequest  (csr_avmm_waitrequest),

    //test
    .o_start_proc  (start_proc_cdc),
    .o_end_proc (end_proc_cdc),
    .page_addr_0_out(page_addr_0_cdc),
    .test_case_out(test_case_cdc),//see above for definition

    // .addr_cnt_out(addr_cnt_out),
    // .data_cnt_out(data_cnt_out),
    // .resp_cnt_out(resp_cnt_out),

    .read_data_out_0(read_data[0]),
    .read_data_out_1(read_data[1]),
    .read_data_out_2(read_data[2]),
    .read_data_out_3(read_data[3]),
    .read_data_out_4(read_data[4]),
    .read_data_out_5(read_data[5]),
    .read_data_out_6(read_data[6]),
    .read_data_out_7(read_data[7]),
    .write_data_out_0(write_data_cdc[0]),
    .write_data_out_1(write_data_cdc[1]),
    .write_data_out_2(write_data_cdc[2]),
    .write_data_out_3(write_data_cdc[3]),
    .write_data_out_4(write_data_cdc[4]),
    .write_data_out_5(write_data_cdc[5]),
    .write_data_out_6(write_data_cdc[6]),
    .write_data_out_7(write_data_cdc[7]),

    .tx_header_low(tx_header_low_cdc),
    .tx_header_high(tx_header_high_cdc),
    .tx_start(tx_start_cdc),
    .tx_payload(tx_payload_cdc),

    .afu_init(afu_init_cdc),

    //nvme controller 
    .sq_addr(sq_addr_cdc), 
    .cq_addr(cq_addr_cdc), 
    .sq_tail(sq_tail_cdc),
    .cq_head(cq_head_cdc),
    .host_buf_addr(host_buf_addr_cdc),

    .bar_addr(pio_bar_addr_cdc),

    .update(update_cdc),
    .end_proc(nvme_end_proc_cdc)
);

fifo page_addr_cdc_inst (
  .data(page_addr_0_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(page_addr_0_out),
  .rdempty(),
  .wrfull()
);

fifo test_case_cdc_inst (
  .data(test_case_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(test_case_out),
  .rdempty(),
  .wrfull()
);

fifo start_proc_cdc_inst (
  .data({63'b0, start_proc_cdc}),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q({ignore_2, start_proc}),
  .rdempty(),
  .wrfull()
);

fifo end_proc_cdc_inst (
  .data({63'b0, end_proc_cdc}),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q({ignore_3, end_proc}),
  .rdempty(),
  .wrfull()
);

generate for (genvar i=0; i<8; i++) begin: read_write_data  
  fifo read_data_fifo (
    .data(read_data_cdc[i]),
    .wrreq(1'b1),
    .rdreq(1'b1),
    .wrclk(axi4_mm_clk),
    .rdclk(csr_avmm_clk),
    .q(read_data[i]),
    .rdempty(),
    .wrfull()
  );
  fifo write_data_fifo (
    .data(write_data_cdc[i]),
    .wrreq(1'b1),
    .rdreq(1'b1),
    .wrclk(csr_avmm_clk),
    .rdclk(axi4_mm_clk),
    .q(write_data[i]),
    .rdempty(),
    .wrfull()    
  );
end endgenerate

fifo tx_header_low_cdc_inst (
  .data(tx_header_low_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(pio_tx_header_low),
  .rdempty(),
  .wrfull()
);

fifo tx_header_high_cdc_inst (
  .data(tx_header_high_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(pio_tx_header_high),
  .rdempty(),
  .wrfull()
);

fifo tx_start_cdc_inst (
  .data(tx_start_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(pio_tx_start),
  .rdempty(),
  .wrfull()
);

fifo tx_payload_cdc_inst (
  .data(tx_payload_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(pio_tx_payload),
  .rdempty(),
  .wrfull()
);

fifo afu_init_cdc_inst (
  .data(afu_init_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(afu_init),
  .rdempty(),
  .wrfull()
);

psedu_read_write psedu_read_write_inst(
    .axi4_mm_clk(axi4_mm_clk),
    .axi4_mm_rst_n(axi4_mm_rst_n),

    .start_proc(start_proc),
    .end_proc(end_proc),
    .page_addr_0(page_addr_0_out),
    .test_case(test_case_out),
    .read_data(read_data_cdc),
    .write_data(write_data),

    .rvalid(rvalid),
    .rlast(rlast),
    .rdata(rdata),
    .rresp(rresp),
    .rready(rready),

    .araddr(araddr_ch[0]),
    .arready(arready_ch[0]),
    .arvalid(arvalid_ch[0]),
    .aruser(aruser_ch[0]),
    .arid(arid_ch[0]),

    .wready(wready_ch[0]),
    .wvalid(wvalid_ch[0]),
    .wdata(wdata_ch[0]),
    .wlast(wlast_ch[0]),
    .wstrb(wstrb_ch[0]),

    .awaddr(awaddr_ch[0]),
    .awready(awready_ch[0]),
    .awvalid(awvalid_ch[0]),
    .awid(awid_ch[0]),
    .awuser(awuser_ch[0]),
    
    
    .bvalid(bvalid),
    .bresp(bresp),
    .bready(bready)
);



//nvme controller
fifo update_cdc_inst (
  .data({63'b0, update_cdc}),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q({ignore, update_out}),
  .rdempty(),
  .wrfull()
);

fifo end_cdc_inst (
  .data({63'b0, nvme_end_proc_cdc}),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q({ignore_1, end_proc_out}),
  .rdempty(),
  .wrfull()
);

fifo delay_cnt_cdc_inst (
  .data(delay_cnt_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(delay_cnt_out),
  .rdempty(),
  .wrfull()
);

fifo pio_bar_addr_cdc_inst (
  .data(pio_bar_addr_cdc),
  .wrreq(1'b1),
  .rdreq(1'b1),
  .wrclk(csr_avmm_clk),
  .rdclk(axi4_mm_clk),
  .q(pio_bar_addr_out),
  .rdempty(),
  .wrfull()
);

genvar j;
generate 
  for (j=0; j<64; j++) begin: nvme_pair
    fifo sq_addr_cdc_inst (
      .data(sq_addr_cdc[j]),
      .wrreq(1'b1),
      .rdreq(1'b1),
      .wrclk(csr_avmm_clk),
      .rdclk(axi4_mm_clk),
      .q(sq_addr_out[j]),
      .rdempty(),
      .wrfull()
    );

    fifo cq_addr_cdc_inst (
      .data(cq_addr_cdc[j]),
      .wrreq(1'b1),
      .rdreq(1'b1),
      .wrclk(csr_avmm_clk),
      .rdclk(axi4_mm_clk),
      .q(cq_addr_out[j]),
      .rdempty(),
      .wrfull()
    );


    fifo sq_tail_cdc_inst (
      .data(sq_tail_cdc[j]),
      .wrreq(1'b1),
      .rdreq(1'b1),
      .wrclk(csr_avmm_clk),
      .rdclk(axi4_mm_clk),
      .q(sq_tail_out[j]),
      .rdempty(),
      .wrfull()
    );

    fifo cq_head_cdc_inst (
      .data(cq_head_cdc[j]),
      .wrreq(1'b1),
      .rdreq(1'b1),
      .wrclk(csr_avmm_clk),
      .rdclk(axi4_mm_clk),
      .q(cq_head_out[j]),
      .rdempty(),
      .wrfull()
    );

    fifo host_buf_addr_cdc_inst (
      .data(host_buf_addr_cdc[j]),
      .wrreq(1'b1),
      .rdreq(1'b1),
      .wrclk(csr_avmm_clk),
      .rdclk(axi4_mm_clk),
      .q(host_buf_addr_out[j]),
      .rdempty(),
      .wrfull()
    );
  end
endgenerate



nvme_controller #(
  .MC_CH(2),
  .RW_CH(2*Q_CH),
  .Q_CH(Q_CH)
)
nvme_controller_inst
(
    .axi4_mm_clk(axi4_mm_clk),
    .axi4_mm_rst_n(axi4_mm_rst_n),

    //to CSR
    .i_sq_addr(sq_addr_out), 
    .i_cq_addr(cq_addr_out), 
    .i_sq_tail(sq_tail_out),
    .i_cq_head(cq_head_out),
    .i_host_buf_addr(host_buf_addr_out),

    // .i_delay_cnt(delay_cnt_out),

    .i_update(update_out),
    .i_end_proc(end_proc_out),

    //to MC
    .nvme2iafu_to_mc_axi4(nvme2iafu_to_mc_axi4),
    .iafu2nvme_from_mc_axi4(iafu2nvme_from_mc_axi4),

    //to IAFU
    .iafu2mc_to_nvme_axi4(iafu2mc_to_nvme_axi4),
    .mc2iafu_from_nvme_axi4(mc2iafu_from_nvme_axi4),

    //to PIO
    .pio_sqdb_valid (pio_sqdb_valid),
    .pio_sqdb_tail  (pio_sqdb_tail),
    .pio_sqdb_ready (pio_sqdb_ready),

    .pio_cqdb_valid (pio_cqdb_valid),
    .pio_cqdb_head  (pio_cqdb_head),
    .pio_cqdb_ready (pio_cqdb_ready),


    //to AXI
    .rvalid(rvalid),
    .rready(rready),
    .rlast(rlast),
    .rdata(rdata),
    .rresp(rresp),
    .rid(rid),

    .araddr(araddr_ch   [1:2*Q_CH]),
    .arready(arready_ch [1:2*Q_CH]),
    .arvalid(arvalid_ch [1:2*Q_CH]),
    .arid(arid_ch       [1:2*Q_CH]),
    .aruser(aruser_ch   [1:2*Q_CH]),
    
    .wready(wready_ch   [1:2*Q_CH]),
    .wvalid(wvalid_ch   [1:2*Q_CH]),
    .wdata(wdata_ch     [1:2*Q_CH]),
    .wlast(wlast_ch     [1:2*Q_CH]),
    .wstrb(wstrb_ch     [1:2*Q_CH]),

    .awaddr(awaddr_ch   [1:2*Q_CH]),
    .awready(awready_ch [1:2*Q_CH]),
    .awvalid(awvalid_ch [1:2*Q_CH]),
    .awid(awid_ch       [1:2*Q_CH]),
    .awuser(awuser_ch   [1:2*Q_CH]),
    
    .bvalid(bvalid),
    .bresp(bresp),
    .bready(bready),
    .bid(bid)
);


cafu_fifo #(
    .RD_CH(CH_READ),
    .WR_CH(CH_WRITE)
)
cafu_fifo_inst(
    .axi4_mm_clk(axi4_mm_clk),
    .axi4_mm_rst_n(axi4_mm_rst_n),

    .arready_ch(arready_ch),
    .arvalid_ch(arvalid_ch),
    .arid_ch(arid_ch),
    .araddr_ch(araddr_ch),
    .aruser_ch(aruser_ch),

    .wready_ch(wready_ch),
    .wvalid_ch(wvalid_ch),
    .wdata_ch(wdata_ch),
    .wlast_ch(wlast_ch),
    .wstrb_ch(wstrb_ch),

    .awready_ch(awready_ch),
    .awvalid_ch(awvalid_ch),
    .awid_ch(awid_ch),
    .awuser_ch(awuser_ch),
    .awaddr_ch(awaddr_ch),

    .rvalid(rvalid),
    .rid(rid),
    .rlast(rlast),
    .rresp(rresp),
    .rdata(rdata),
    .rready(rready),

    .arready(arready),
    .arvalid(arvalid),
    .arid(arid),
    .aruser(aruser),
    .araddr(araddr),

    .wready(wready),
    .wvalid(wvalid),
    .wdata(wdata),
    .wlast(wlast),
    .wstrb(wstrb),

    .awready(awready),
    .awvalid(awvalid),
    .awid(awid),
    .awuser(awuser),
    .awaddr(awaddr),

    .bvalid(bvalid),
    .bid(bid),
    .bresp(bresp),
    .bready(bready)
);


// read_fifo #(.CH(CH_READ)) read_fifo_inst (
//     .axi4_mm_clk(axi4_mm_clk),
//     .axi4_mm_rst_n(axi4_mm_rst_n),
    
//     .arready_ch(arready_ch),
//     .arvalid_ch(arvalid_ch),
//     .arid_ch(arid_ch),
//     .araddr_ch(araddr_ch),
//     .aruser_ch(aruser_ch),

//     .rvalid(rvalid),
//     .rlast(rlast),
//     .rresp(rresp),
//     .rdata(rdata),
//     .rready(rready),

//     .arready(arready),
//     .arvalid(arvalid),
//     .arid(arid),
//     .aruser(aruser),
//     .araddr(araddr)
// );

// write_fifo #(.CH(CH_WRITE)) write_fifo_inst (
//     .axi4_mm_clk(axi4_mm_clk),
//     .axi4_mm_rst_n(axi4_mm_rst_n),

//     .wready_ch(wready_ch),
//     .wvalid_ch(wvalid_ch),
//     .wdata_ch(wdata_ch),
//     .wlast_ch(wlast_ch),
//     .wstrb_ch(wstrb_ch),

//     .awready_ch(awready_ch),
//     .awvalid_ch(awvalid_ch),
//     .awid_ch(awid_ch),
//     .awuser_ch(awuser_ch),
//     .awaddr_ch(awaddr_ch),

//     .wready(wready),
//     .wvalid(wvalid),
//     .wdata(wdata),
//     .wlast(wlast),
//     .wstrb(wstrb),

//     .awready(awready),
//     .awvalid(awvalid),
//     .awid(awid),
//     .awuser(awuser),
//     .awaddr(awaddr),

//     .bvalid(bvalid),
//     .bid(bid),
//     .bresp(bresp),
//     .bready(bready)
// );

endmodule


`ifdef QUESTA_INTEL_OEM
`pragma questa_oem_00 "EtAh8aN7m2BPKOTfO5tEAbNSD19BnNEklF4xQRY7YZ2oRe/8wDIRx8XCKuwkXQtjYcM5gRXSD6c+oGX77mfnvlAGw9KTmnXPBu3GU7e3qFjUTrXWlEAN76gMqJTePk91Iv2qtpAKuY2LJHLiowUVDoSuAt1Csh1O2u7qDzQRIaeVL/AJWYDMfWERE2K26wZcHHB8eTbMnhSND4m01aQODfKXixyUFYBUVJCy/gZrUwC/COVkHU40sJ5GuE1N0VE9aSSfgrrrGktfkSpPjVt+6vh4HQWnJKN/Lzk9oLSt1YLysf4dnGsynk5SDuZ6x0/ML5ubbSJVc2tgfUQwmLerlUi4bx1nUsqrq/XH3R3dANFxbqzbmpKGXMvqgb46n9Sm37rY4V/TYZFd4PzsLiyNDHYKdmnJvewxrFm/uLgERXzkW7lcD8KAcvUUAaz4Z4C2zY5+qyc9GNCb7RltAE5tYC7liWkMk4z8BnG2dlufPlefmUQxzKaSCbT//Vli6sDXBFM3D9suAASp02oo2BhDWdvFyy4pq0iWjukOdB3EikBjEhsO21PYCzWzqbJIdlJFSDW6SRUfFXdGUxxEFI+6M1p5Xv62vo3vJ8NGZFEbvOvExF+4yuN0UKpuJHAGlNGe+PmM5t8B7Zg42sjnL6BO9coYVmwaZpVMsVG4a6Bih2wyQyUDM+Cd8emewQyVnoM+mgxnFNl6CQj95XQajtj1yByTKjuKxokeGiPq3NCQ3hgOWESoSoYZwtb+gE86VbYMp8zzZY5D48aITm6wffPYQOy8ptHbOOYX2cTrFQtnKNtC9aTyiZcsumTRcqRrY9wXfEIEawlIhNSxaZccRwMmgp0LlsIrB/C7bfyOUM0KhlX08n+4+cYFeqB2nJS12LfMBaiOVRDLMpND1lHDDJpNtAd3by3ADzjZ563qTDTG1aJ14tfktADcuFUKjTsy9ZM74qHlAxxESSLyJORVAqqQ5533UJBV6W0BVXBwKWPJbT2NineVOGPZKKx4ewKvcIUu"
`endif