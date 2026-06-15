module cust_afu_top_tb 
import ed_mc_axi_if_pkg::*;
(

);

localparam CH = 2;

logic axi4_mm_clk, axi4_mm_rst_n;
logic        csr_avmm_clk;
always #1 axi4_mm_clk = ~axi4_mm_clk;
always #1 csr_avmm_clk = ~csr_avmm_clk;
logic        csr_avmm_rstn;  
logic        csr_avmm_waitrequest;            
logic [63:0] csr_avmm_readdata;            
logic        csr_avmm_readdatavalid;          
logic [63:0] csr_avmm_writedata;          
logic [21:0] csr_avmm_address;              
logic        csr_avmm_write;                
logic        csr_avmm_read;                  
logic [7:0]  csr_avmm_byteenable;

logic [11:0]               arid;
logic [63:0]               araddr;  // Read addr
// logic [9:0]                arlen,
// logic [2:0]                arsize,
// logic [1:0]                arburst,
// logic [2:0]                arprot,
// logic [3:0]                arqos,
logic [5:0]                aruser;
logic                      arvalid; // Read addr valid indicator
// logic [3:0]                arcache,
// logic [1:0]                arlock,
// logic [3:0]                arregion,
logic                      arready; // IP ready to accept read address

logic [11:0]                rid;
logic [511:0]              rdata;  // Read data
logic [1:0]                rresp;  // 00 - OKAY, 10 - ERROR
logic                       rlast;
// logic                       ruser,
logic                      rvalid; // Read data valid indicator
logic                      rready;  // AFU ready to accept read data

logic [11:0]              awid;
logic [63:0]               awaddr;  // Write addr
logic                      awvalid;
logic                     awready;
logic [5:0]               awuser;
logic [511:0]              wdata;
logic [(512/8)-1:0]        wstrb;
logic                     wlast;
logic                       wvalid;
logic                     wready;

logic [11:0]                bid;
logic [1:0]               bresp;
logic                     bvalid;
logic                     bready;


logic [63:0] result; 
logic [11:0] id_buffer [16384];
logic [63:0] id_cnt;
logic [63:0] test_case;
logic [63:0] pre_test_case; 

logic [511:0] sub_queue [63:0];
logic init_set;
logic wready_0;
logic awready_0;
logic ttt = 0;


ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CHANNEL-1:0] cxlip2iafu_to_mc_axi4;
ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CHANNEL-1:0] iafu2cxlip_from_mc_axi4;

ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CHANNEL-1:0] iafu2mc_to_mc_axi4;
ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CHANNEL-1:0] mc2iafu_from_mc_axi4;

ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CHANNEL-1:0] iafu2mc_to_nvme_axi4;
ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CHANNEL-1:0] mc2iafu_from_nvme_axi4;


logic             pio_txc_eop        ;
logic [127:0]     pio_txc_header     ;
logic [255:0]     pio_txc_payload    ;
logic             pio_txc_sop        ;
logic             pio_txc_valid      ;
logic           	pio_to_send_cpl   ;
logic         	  pio_txc_ready	 = 1   ;

// to PIO
logic            o_sqdb_valid;
logic            o_sqdb_ready;
logic [63:0]     o_sqdb_tail;
logic            i_sqdb_valid;
logic            i_sqdb_ready;

logic            o_cqdb_valid;
logic            o_cqdb_ready;
logic [63:0]     o_cqdb_head;
logic            i_cqdb_valid;
logic            i_cqdb_ready;

// to CAFU
logic            rd_valid[CH-1:0];
logic            rd_return_ready[CH-1:0];
logic            rd_ready[CH-1:0];
logic            rd_return_valid[CH-1:0];
logic [63:0]     rd_araddr[CH-1:0];
logic [511:0]    rd_rdata[CH-1:0];

logic            wr_valid[CH-1:0];
logic            wr_return_ready[CH-1:0];
logic            wr_ready[CH-1:0];
logic            wr_return_valid[CH-1:0];
logic [63:0]     wr_awaddr[CH-1:0];
logic [511:0]    wr_wdata[CH-1:0];
logic [63:0]     wr_wstrb[CH-1:0];

logic end_proc;
logic [15:0] sq_cid;
logic [63:0] sq_tail;

logic [511:0] cxl_tag [1023:0]; //fake cxl memory module 
logic [511:0] cxl_data [1023:0]; //fake cxl memory module 

logic [4095:0] ssd_data [1023:0];
logic [511:0] ssd_cmd;

logic [63:0] ssd_index;
logic [63:0] cxl_index;
logic [63:0] cxl_index_1;
logic copy_to_ssd;
logic copy_from_ssd;

logic [511:0] ssd_data_dump;
assign ssd_data_dump = ssd_data[ssd_cmd[349:340]][511:0];
assign cxl_index = {ssd_cmd[207:201],3'd0};
assign ssd_index = ssd_cmd[349:340]; 

logic [63:0] pio_tx_header_low;
logic [63:0] pio_tx_header_high;
logic [63:0] pio_tx_start;
logic [63:0] pio_tx_payload;
/*---------------
Instance
---------------*/
afu_top afu_top_inst(
    .afu_clk(axi4_mm_clk),
    .afu_rstn(axi4_mm_rst_n),
    .cxlip2iafu_to_mc_axi4(cxlip2iafu_to_mc_axi4),
    .iafu2mc_to_mc_axi4(iafu2mc_to_mc_axi4),

    .afu_init(64'd1),

    .mc2iafu_from_mc_axi4(mc2iafu_from_mc_axi4),
    .iafu2cxlip_from_mc_axi4(iafu2cxlip_from_mc_axi4),
    
    .iafu2mc_to_nvme_axi4(iafu2mc_to_nvme_axi4),
    .mc2iafu_from_nvme_axi4(mc2iafu_from_nvme_axi4)
);

afu_mc afu_mc_inst(
    .afu_clk(axi4_mm_clk),
    .afu_rstn(axi4_mm_rst_n),
    .iafu2mc_to_nvme_axi4(iafu2mc_to_mc_axi4),
    .mc2iafu_from_nvme_axi4(mc2iafu_from_mc_axi4)
);

afu_nvme afu_nvme_inst(
    .afu_clk(axi4_mm_clk),
    .afu_rstn(axi4_mm_rst_n),
    .iafu2mc_to_nvme_axi4(iafu2mc_to_nvme_axi4),
    .mc2iafu_from_nvme_axi4(mc2iafu_from_nvme_axi4),

    .i_end_proc(end_proc),

    .rd_valid(rd_valid),
    .rd_return_ready(rd_return_ready),
    .rd_ready(rd_ready),
    .rd_return_valid(rd_return_valid),
    .rd_araddr(rd_araddr),
    .rd_rdata(rd_rdata),

    .wr_valid(wr_valid),
    .wr_return_ready(wr_return_ready),
    .wr_ready(wr_ready),
    .wr_return_valid(wr_return_valid),
    .wr_awaddr(wr_awaddr),
    .wr_wdata(wr_wdata),
    .wr_wstrb(wr_wstrb)
);

intel_cxl_pio_ed_top intel_cxl_pio_ed_top_inst(
  .Clk_i(axi4_mm_clk)		     ,
  .Rstn_i(axi4_mm_rst_n)	     ,
  .pio_txc_eop(pio_txc_eop)         ,
  .pio_txc_header(pio_txc_header)      ,
  .pio_txc_payload(pio_txc_payload)     ,
  .pio_txc_sop(pio_txc_sop)         ,
  .pio_txc_valid(pio_txc_valid)       ,
  .pio_to_send_cpl(pio_to_send_cpl)    ,
  .pio_txc_ready(pio_txc_ready)	     ,
  
  .tx_start(pio_tx_start),
  .tx_header_low(pio_tx_header_low),
  .tx_header_high(pio_tx_header_high),
  .tx_payload(pio_tx_payload),

  .o_sqdb_valid(o_sqdb_valid),
  .o_sqdb_ready(o_sqdb_ready),
  .o_sqdb_tail(o_sqdb_tail),
  .i_sqdb_valid(i_sqdb_valid),
  .i_sqdb_ready(i_sqdb_ready),

  .o_cqdb_valid(o_cqdb_valid),
  .o_cqdb_ready(o_cqdb_ready),
  .o_cqdb_head(o_cqdb_head),
  .i_cqdb_valid(i_cqdb_valid),
  .i_cqdb_ready(i_cqdb_ready)
);

cust_afu_wrapper cust_afu_wrapper_inst
(
      // Clocks
  .axi4_mm_clk(axi4_mm_clk), 

    // Resets
  .axi4_mm_rst_n(axi4_mm_rst_n),
  
  // [harry] AVMM interface - imported from ex_default_csr_top
  .csr_avmm_clk(csr_avmm_clk),
  .csr_avmm_rstn(csr_avmm_rstn),  
  // .csr_avmm_waitrequest,  
  .csr_avmm_readdata(csr_avmm_readdata),
  .csr_avmm_readdatavalid(csr_avmm_readdatavalid),
  .csr_avmm_writedata(csr_avmm_writedata),
  .csr_avmm_address(csr_avmm_address),
  .csr_avmm_write(csr_avmm_write),
  .csr_avmm_read(csr_avmm_read), 
  .csr_avmm_byteenable(csr_avmm_byteenable),
  
  .pio_tx_header_low (pio_tx_header_low),
  .pio_tx_header_high (pio_tx_header_high),
  .pio_tx_start(pio_tx_start),
  .pio_tx_payload(pio_tx_payload),

  .o_end_proc(end_proc),

  .o_sqdb_valid(o_sqdb_valid),
  .o_sqdb_ready(o_sqdb_ready),
  .o_sqdb_tail(o_sqdb_tail),
  .i_sqdb_valid(i_sqdb_valid),
  .i_sqdb_ready(i_sqdb_ready),

  .o_cqdb_valid(o_cqdb_valid),
  .o_cqdb_ready(o_cqdb_ready),
  .o_cqdb_head(o_cqdb_head),
  .i_cqdb_valid(i_cqdb_valid),
  .i_cqdb_ready(i_cqdb_ready),

  .rd_valid(rd_valid),
  .rd_return_ready(rd_return_ready),
  .rd_ready(rd_ready),
  .rd_return_valid(rd_return_valid),
  .rd_araddr(rd_araddr),
  .rd_rdata(rd_rdata),

  .wr_valid(wr_valid),
  .wr_return_ready(wr_return_ready),
  .wr_ready(wr_ready),
  .wr_return_valid(wr_return_valid),
  .wr_awaddr(wr_awaddr),
  .wr_wdata(wr_wdata),
  .wr_wstrb(wr_wstrb),

  /*
    AXI-MM interface - write address channel
  */
  .awid(awid),
  .awaddr(awaddr), 
  // .awlen,
  // .awsize,
  // .awburst,
  // .awprot,
  // .awqos,
  .awuser(awuser),
  .awvalid(awvalid),
  // .awcache,
  // .awlock,
  // .awregion,
  .awready(awready),
  
  /*
    AXI-MM interface - write data channel
  */
  .wdata(wdata),
  .wstrb(wstrb),
  .wlast(wlast),
  // .wuser,
  .wvalid(wvalid),
  .wready(wready),
  
  /*
    AXI-MM interface - write response channel
  */ 
  .bid(bid),
  .bresp(bresp),
  //  .buser,
  .bvalid(bvalid),
  .bready(bready),
  
  /*
    AXI-MM interface - read address channel
  */
  .arid(arid),
  .araddr(araddr),
  // .arlen,
  // .arsize,
  // .arburst,
  // .arprot,
  // .arqos,
  .aruser(aruser),
  .arvalid(arvalid),
  // .arcache,
  // .arlock,
  // .arregion,
  .arready(arready),

  /*
    AXI-MM interface - read response channel
  */ 
  .rid(rid),
  .rdata(rdata),
  .rresp(rresp),
  .rlast(rlast),
  //  .ruser,
  .rvalid(rvalid),
  .rready(rready)
);

task start_function_tx;
  input logic [63:0] in_value;
  begin
    /*
    change testcase
    */
    #2 
    init_set = 0;
    #2 
    init_set = 1;

    #2	csr_avmm_address = 22'h10; //write to testcase
        csr_avmm_writedata = in_value;
    #2  csr_avmm_write = 1;
    #2	csr_avmm_write = 0;

    #2	csr_avmm_address = 22'h8; //write to sub_addr_0_reg
        csr_avmm_writedata = 64'd128;
    #2  csr_avmm_write = 1;
    #2	csr_avmm_write = 0;

    #50000


    #50000
    #2	csr_avmm_address = 22'h0; //write to end_proc
        csr_avmm_writedata = 64'd1;
    #2  csr_avmm_write = 1;
    #2	csr_avmm_write = 0;

    #5000

    #20	csr_avmm_address = 22'h30; //read from read-data
    #2  csr_avmm_read = 1;
    #2	csr_avmm_read = 0;
    @(negedge csr_avmm_clk iff csr_avmm_readdatavalid);
    result = csr_avmm_readdata;
    $display("the read_data is %d", result);

    #20	csr_avmm_address = 22'h70; //read from write_data
    #2  csr_avmm_read = 1;
    #2	csr_avmm_read = 0;
    @(negedge csr_avmm_clk iff csr_avmm_readdatavalid);
    result = csr_avmm_readdata;
    $display("the write_data is %d", result);
  end
endtask

task send_read;
  input logic channel;
  input logic [51:0] addr;
  input logic [7:0] arid;
  begin
        /*
    change testcase
    */
    #2 
    init_set = 0;
    #2 
    init_set = 1;

    #2
    cxlip2iafu_to_mc_axi4[channel].arvalid = 1'b1;
    cxlip2iafu_to_mc_axi4[channel].araddr = addr;
    cxlip2iafu_to_mc_axi4[channel].arid = arid;
    #2
    cxlip2iafu_to_mc_axi4[channel].arvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[channel].araddr = '0;
    cxlip2iafu_to_mc_axi4[channel].arid = '0;


    #50000
    // #20	csr_avmm_address = 22'h30; //write to end_proc_reg
    //     csr_avmm_writedata = 64'd0;
    // #2  csr_avmm_write = 1;
    #2	csr_avmm_write = 0;
  end
endtask

task send_write;
  input logic [7:0] awid;
  input logic [51:0] addr;
  input logic channel;
  input logic [511:0] wdata;
  begin
        /*
    change testcase
    */
    #2 
    init_set = 0;
    #2 
    init_set = 1;

    #2
    cxlip2iafu_to_mc_axi4[channel].awvalid = 1'b1;
    cxlip2iafu_to_mc_axi4[channel].awaddr = addr;
    cxlip2iafu_to_mc_axi4[channel].awid = awid;

    cxlip2iafu_to_mc_axi4[channel].wdata = wdata;
    cxlip2iafu_to_mc_axi4[channel].wvalid = 1'b1;
    cxlip2iafu_to_mc_axi4[channel].wlast = 1'b1;
    cxlip2iafu_to_mc_axi4[channel].wstrb = '1;
    cxlip2iafu_to_mc_axi4[channel].wuser = '0;
    #2
    cxlip2iafu_to_mc_axi4[channel].awvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[channel].awaddr = '0;
    cxlip2iafu_to_mc_axi4[channel].awid = '0;

    cxlip2iafu_to_mc_axi4[channel].wdata = '0;
    cxlip2iafu_to_mc_axi4[channel].wvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[channel].wlast = 1'b0;
    cxlip2iafu_to_mc_axi4[channel].wstrb = '0;
    cxlip2iafu_to_mc_axi4[channel].wuser = '0;


    #50000
    // #20	csr_avmm_address = 22'h30; //write to end_proc_reg
    //     csr_avmm_writedata = 64'd0;
    // #2  csr_avmm_write = 1;
    #2	csr_avmm_write = 0;
  end
endtask


initial begin
    bresp = 2'b01; //OK signal 
	  rresp = 2'b00;
    axi4_mm_clk = 0;
    csr_avmm_clk = 0;
    axi4_mm_rst_n = 0;
    csr_avmm_rstn = 0;
    
#2  axi4_mm_rst_n = 1;
    csr_avmm_rstn = 1;
    csr_avmm_byteenable = '1;
    csr_avmm_read = 0;
    csr_avmm_write = 0;
    cxlip2iafu_to_mc_axi4[0].arvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[1].arvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[0].awvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[1].awvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[0].wvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[1].wvalid = 1'b0;
    cxlip2iafu_to_mc_axi4[0].bready = 1'b1;
    cxlip2iafu_to_mc_axi4[1].bready = 1'b1;
    cxlip2iafu_to_mc_axi4[0].rready = 1'b1;
    cxlip2iafu_to_mc_axi4[1].rready = 1'b1;
#2
    init_set = 0;
#2
    init_set = 1;

    // for (int i = 0; i<64; i++) begin
    //   sub_queue[i] = '0;
    // end
/*###################################
Poll test
########################################*/
$display("-----------Poll test");

#20	csr_avmm_address = 22'hD0; //write to sq_addr_reg
	  // csr_avmm_writedata = 64'd12288;
    csr_avmm_writedata = 64'd65536;
#2  csr_avmm_write = 1;
#2	csr_avmm_write = 0;

#20	csr_avmm_address = 22'hD8; //write to cq_addr_reg [0, 32768]
	  csr_avmm_writedata = 64'd0;
#2  csr_avmm_write = 1;
#2	csr_avmm_write = 0;

#20	csr_avmm_address = 22'hE0; //write to db_addr_reg
	  csr_avmm_writedata = 64'd32768;
#2  csr_avmm_write = 1;
#2	csr_avmm_write = 0;

#20	csr_avmm_address = 22'hF0; //write to cq_head_reg
	  csr_avmm_writedata = 64'd0;
#2  csr_avmm_write = 1;
#2	csr_avmm_write = 0;

#20	csr_avmm_address = 22'hE8; //write to sq_tail_reg
	  csr_avmm_writedata = 64'd0;
#2  csr_avmm_write = 1;
#2	csr_avmm_write = 0;

// #10
// send_read(.arid(1), .addr(52'h6070001800), .channel(0));

// #10
// send_read(.arid(2), .addr(52'h6070001805), .channel(1));

// #10
// send_write(.awid(5), .addr(52'h607fffffff), .channel(0), .wdata(15));


// /*
// read write same address
// */

// #10
// send_read(.arid(1), .addr(52'h6070000000), .channel(0));

// #10
// send_write(.awid(7), .addr(52'h6070001800), .channel(1), .wdata(15));

// #10
// send_read(.arid(3), .addr(52'h6070001800), .channel(1));

//cache conflict
#10
send_write(.awid(7), .addr(52'h6070000000 + 52'h1810000000 + 512), .channel(1), .wdata(15));

#10
send_write(.awid(7), .addr(52'h6070000000 + 52'h1a10000000 + 512), .channel(1), .wdata(10));

#10
send_read(.arid(3), .addr(52'h6070000000 + 52'h1810000000 + 512), .channel(1));

//cache conflict
#10
send_write(.awid(7), .addr(52'h6070000000 + 52'h1810000000 + 512 + 512), .channel(1), .wdata(14));

#10
send_write(.awid(7), .addr(52'h6070000000 + 52'h1a10000000 + 512 + 512), .channel(1), .wdata(11));

#10
send_read(.arid(3), .addr(52'h6070000000 + 52'h1810000000 + 512 + 512), .channel(1));


#20
$stop;

end

logic [63:0] data_size;
int i;

always_ff @(posedge axi4_mm_clk) begin
  if (!axi4_mm_rst_n) begin
    arready <= 1'b0;
    rvalid <= 1'b0;
    // init_set<= 1'b0;
    for (int i = 0; i<1024; i++) begin
      cxl_tag[i] <= '0;
      cxl_data[i] <= '0;
      ssd_data[i] <= '0;
    end

    awready <= 1'b0;
    wready <= 1'b0;
    bvalid <= 1'b0;
    sq_cid <= 16'h1001; //same as hard coded in front end
    sq_tail <= 64'h0;
  end
  else begin
    //write doorbell
    if (pio_txc_valid & pio_txc_ready) begin
      if (pio_txc_header[127:96] == 64'hE2210000 + 4096 + 12) begin  //write to sq_db
        if (ssd_cmd[15:0] == 16'h0002) begin  //ssd read request
          copy_from_ssd <= 1'b1;
          cxl_data[{ssd_cmd[207:201],3'd0}] <= ssd_data[ssd_cmd[349:340]][511:0]      ;
          cxl_data[{ssd_cmd[207:201],3'd1}] <= ssd_data[ssd_cmd[349:340]][1023:512]   ;
          cxl_data[{ssd_cmd[207:201],3'd2}] <= ssd_data[ssd_cmd[349:340]][1535:1024]  ;
          cxl_data[{ssd_cmd[207:201],3'd3}] <= ssd_data[ssd_cmd[349:340]][2047:1536]  ;
          cxl_data[{ssd_cmd[207:201],3'd4}] <= ssd_data[ssd_cmd[349:340]][2559:2048]  ;
          cxl_data[{ssd_cmd[207:201],3'd5}] <= ssd_data[ssd_cmd[349:340]][3071:2560]  ;
          cxl_data[{ssd_cmd[207:201],3'd6}] <= ssd_data[ssd_cmd[349:340]][3583:3072]  ;
          cxl_data[{ssd_cmd[207:201],3'd7}] <= ssd_data[ssd_cmd[349:340]][4095:3584]  ;
        end
        else begin  //ssd write request
          copy_to_ssd <= 1'b1;
          ssd_data[ssd_cmd[349:340]][511:0]       <= cxl_data[{ssd_cmd[207:201],3'd0}]  ;
          ssd_data[ssd_cmd[349:340]][1023:512]    <= cxl_data[{ssd_cmd[207:201],3'd1}]  ;
          ssd_data[ssd_cmd[349:340]][1535:1024]   <= cxl_data[{ssd_cmd[207:201],3'd2}]  ;
          ssd_data[ssd_cmd[349:340]][2047:1536]   <= cxl_data[{ssd_cmd[207:201],3'd3}]  ;
          ssd_data[ssd_cmd[349:340]][2559:2048]   <= cxl_data[{ssd_cmd[207:201],3'd4}]  ;
          ssd_data[ssd_cmd[349:340]][3071:2560]   <= cxl_data[{ssd_cmd[207:201],3'd5}]  ;
          ssd_data[ssd_cmd[349:340]][3583:3072]   <= cxl_data[{ssd_cmd[207:201],3'd6}]  ;
          ssd_data[ssd_cmd[349:340]][4095:3584]   <= cxl_data[{ssd_cmd[207:201],3'd7}]  ;
        end
        sq_tail <= sq_tail + 1;
        sq_cid <= sq_cid + 1;
      end
    end
    else begin
      copy_to_ssd <= 1'b0;
      copy_from_ssd <= 1'b0;
    end

    if (arvalid & arready) begin
      arready <= 1'b0;
      if (araddr < 64'd32768) begin   //completion queue entry
        rvalid <= 1'b1;
        unique case (sq_tail[1:0])
          2'b00: rdata <= {128'h0, 128'h0, 128'h0, {16'h0, sq_cid, 96'h0}};
          2'b01: rdata <= {128'h0, 128'h0, {16'h0, sq_cid, 96'h0}, 128'h0}; 
          2'b10: rdata <= {128'h0, {16'h0, sq_cid, 96'h0}, 128'h0, 128'h0};
          2'b11: rdata <= {{16'h0, sq_cid, 96'h0}, 128'h0, 128'h0, 128'h0};
        endcase
        rlast <= 1'b1;
        rid <= arid;
      end
      else if ((araddr >= 64'h4080000000) && (araddr < 64'h4180000000)) begin //read tag addr
        rvalid <= 1'b1;
        rdata <= cxl_tag[araddr[15:6]];
        rlast <= 1'b1;
        rid <= arid;
        $display("read tag");
      end
      else if (araddr >= 64'h4180000000) begin  //read data
        rvalid <= 1'b1;
        rdata <= cxl_data[araddr[15:6]];
        rlast <= 1'b1;
        rid <= arid;
        cxl_index_1 <= araddr[15:6];
      end
      else begin
        rvalid <= 1'b1;
        rdata <= 64'd100;
        rlast <= 1'b1;
        rid <= arid;
      end
    end
    else if (arvalid) begin
      arready <= 1'b1;
    end

    if (rready & rvalid) begin
      rvalid <= 1'b0;
    end

    if (awready & awvalid) begin
      awready <= 1'b0;
    end
    else if (awvalid) begin
      awready <= 1'b1;
    end

    if (wready & wvalid) begin
      if ((awaddr >= 64'd65536) && (awaddr <64'h4080000000)) begin //write to submission queue
        ssd_cmd <= wdata;
      end
      else if ((awaddr >= 64'h4080000000) && (awaddr < 64'h4180000000)) begin  //write to tag
        cxl_tag[awaddr[15:6]] <= wdata;
      end
      else if (awaddr >= 64'h4180000000) begin  //write to data
        cxl_data[awaddr[15:6]] <= wdata;
        cxl_index_1 <= araddr[15:6];
      end
      wready <= 1'b0;
      bvalid <= 1'b1;
      bid <= awid;
    end
    else if (wvalid) begin
      wready <= 1'b1;
    end

    if (bvalid & bready) begin
      bvalid <= 1'b0;
    end
  end
end


always_ff @(posedge axi4_mm_clk) begin
  //write signal
  if (awready & awvalid) begin
    $display("write adress");
    $display("awuser: %b", awuser);
    $display("awid: %d", awid);
    $display("--------------");
  end

  if (wready & wvalid) begin
      $display("write data %h at addr %h, wstrb: %h", wdata, awaddr, wstrb);
      if (wlast) begin
        $display("write last");
      end
      $display("--------------");
  end

  if (bready & bvalid) begin
    $display("write response");
    $display("b id: %d", bid);
    $display("--------------");
  end


  //read signal
  if (arready & arvalid) begin
      $display("read address");
      $display("araddr: %h", araddr);
      $display("aruser: %b", aruser);
      $display("arid: %d", arid);
      $display("--------------");
    // end
  end

  if (rready & rvalid) begin
    $display("read data: %h", rdata);
    $display("read id: %d", rid);
    if (rlast) begin
      $display("read last");
    end
    $display("--------------");
  end

  if (pio_txc_valid & pio_txc_ready) begin
    $display("send pio packet: %h, %d", pio_txc_header, pio_txc_payload);
    $display("--------------");
  end

  if (cxlip2iafu_to_mc_axi4[0].arvalid && iafu2cxlip_from_mc_axi4[0].arready) begin
      $display("ar[0] handshake");
      $display("arid is %d, araddr is %h", cxlip2iafu_to_mc_axi4[0].arid, cxlip2iafu_to_mc_axi4[0].araddr);
  end
  if (cxlip2iafu_to_mc_axi4[1].arvalid && iafu2cxlip_from_mc_axi4[1].arready) begin
      $display("ar[1] handshake");
      $display("arid is %d, araddr is %h", cxlip2iafu_to_mc_axi4[1].arid, cxlip2iafu_to_mc_axi4[1].araddr);
  end
  if (cxlip2iafu_to_mc_axi4[0].rready && iafu2cxlip_from_mc_axi4[0].rvalid) begin
      $display("r[0] handshake");
      $display("rid is %d, rdata is %h", iafu2cxlip_from_mc_axi4[0].rid, iafu2cxlip_from_mc_axi4[0].rdata);
  end
  if (cxlip2iafu_to_mc_axi4[1].rready && iafu2cxlip_from_mc_axi4[1].rvalid) begin
      $display("r[1] handshake");
      $display("rid is %d, rdata is %h", iafu2cxlip_from_mc_axi4[1].rid, iafu2cxlip_from_mc_axi4[1].rdata);
  end
  if (cxlip2iafu_to_mc_axi4[0].awvalid && iafu2cxlip_from_mc_axi4[0].awready) begin
      $display("aw[0] handshake");
      $display("awid is %d, awaddr is %h", cxlip2iafu_to_mc_axi4[0].awid, cxlip2iafu_to_mc_axi4[0].awaddr);
  end
  if (cxlip2iafu_to_mc_axi4[1].awvalid && iafu2cxlip_from_mc_axi4[1].awready) begin
      $display("aw[1] handshake");
      $display("awid is %d, awaddr is %h", cxlip2iafu_to_mc_axi4[1].awid, cxlip2iafu_to_mc_axi4[1].awaddr);
  end
  if (cxlip2iafu_to_mc_axi4[0].wvalid && iafu2cxlip_from_mc_axi4[0].wready) begin
      $display("w[0] handshake");
  end
  if (cxlip2iafu_to_mc_axi4[1].wvalid && iafu2cxlip_from_mc_axi4[1].wready) begin
      $display("w[1] handshake");
  end
  if (cxlip2iafu_to_mc_axi4[0].bready && iafu2cxlip_from_mc_axi4[0].bvalid) begin
      $display("b[0] handshake");
      $display("bid is %d", iafu2cxlip_from_mc_axi4[0].bid);
  end
  if (cxlip2iafu_to_mc_axi4[1].bready && iafu2cxlip_from_mc_axi4[1].bvalid) begin
      $display("b[1] handshake");
      $display("bid is %d", iafu2cxlip_from_mc_axi4[1].bid);
  end
end

endmodule



module fifo (
  input logic [63:0] data,
  input logic wrreq,
  input logic rdreq,
  input logic wrclk,
  input logic rdclk,
  output logic [63:0] q,
  output logic rdempty,
  output logic wrfull
);

assign q = data;

endmodule

module nvme_rfifo (
  input logic [59:0] data,
  input logic wrreq,
  input logic rdreq,
  input logic wrclk,
  input logic rdclk,
  output logic [59:0] q,
  output logic rdempty,
  output logic wrfull
);



logic [59:0] q_reg;
logic init;  // Internal signals to drive wrfull and rdempty

initial begin
  init = 1'b0;
  #100
  init = 1'b1;
end

// Write logic (on wrclk)
always_ff @(posedge wrclk) begin
  if (!init) begin
    wrfull <= 1'b0;
    rdempty <= 1'b1;
  end
  else begin
    if (wrreq & !wrfull) begin
      wrfull <= 1'b1;      // FIFO is now full after writing
      rdempty <= 1'b0;     // FIFO is not empty after writing
      q_reg <= data;           // Store the input data in q_reg
    end
    else if (rdreq & !rdempty) begin
      wrfull <= 1'b0;      // FIFO is not full after reading
      rdempty <= 1'b1;     // FIFO is empty after reading
      q <= q_reg;              // Output the stored data
    end
  end
end

endmodule

module nvme_wfifo (
  input logic [635:0] data,
  input logic wrreq,
  input logic rdreq,
  input logic wrclk,
  input logic rdclk,
  output logic [635:0] q,
  output logic rdempty,
  output logic wrfull
);

logic [635:0] q_reg;
logic init;  // Internal signals to drive wrfull and rdempty

initial begin
  init = 1'b0;
  #100
  init = 1'b1;
end
// Write logic (on wrclk)
always_ff @(posedge wrclk) begin
  if (!init) begin
    wrfull <= 1'b0;
    rdempty <= 1'b1;
  end
  else begin
    if (wrreq & !wrfull) begin
      wrfull <= 1'b1;      // FIFO is now full after writing
      rdempty <= 1'b0;     // FIFO is not empty after writing
      q_reg <= data;           // Store the input data in q_reg
    end
    else if (rdreq & !rdempty) begin
      wrfull <= 1'b0;      // FIFO is not full after reading
      rdempty <= 1'b1;     // FIFO is empty after reading
      q <= q_reg;              // Output the stored data
    end
  end
end

endmodule
