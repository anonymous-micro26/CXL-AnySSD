/*
Module: front_end
Purpose: control memory side state machine
Date: 12/17/24
*/

module front_end 
import ed_mc_axi_if_pkg::*;
#(
    parameter MC_CH = 2,
    parameter RW_CH = 1, //number of read/write channel to CAFU
    
    parameter logic [2:0] CH_ID = 0,

    parameter arid_rd_tag = 1,
    parameter arid_rd_data = 2,

    parameter awid_wr_tag = 1,
    parameter awid_wr_data = 2,

    parameter arid_rd_buf_cafu = 64,
    parameter awid_wr_buf_cafu = 64,

    parameter arid_rd_buf_mc = 64,
    parameter awid_wr_buf_mc = 64
)
(
    input logic axi4_mm_clk,
    input logic axi4_mm_rst_n,

    //from csr
    input logic         i_end_proc,

    //to MC
    output ed_mc_axi_if_pkg::t_to_mc_axi4 [1:0] nvme2iafu_to_mc_axi4,
    input ed_mc_axi_if_pkg::t_from_mc_axi4 [1:0] iafu2nvme_from_mc_axi4,

    //from afu_nvme
    input logic             i_rd_valid[MC_CH-1:0],
    input logic             i_rd_return_ready[MC_CH-1:0],
    output logic            o_rd_ready[MC_CH-1:0],
    output logic            o_rd_return_valid[MC_CH-1:0],
    input logic [63:0]      i_araddr[MC_CH-1:0],
    output logic [511:0]    o_rdata[MC_CH-1:0],

    input logic             i_wr_valid[MC_CH-1:0],
    input logic             i_wr_return_ready[MC_CH-1:0],
    output logic            o_wr_ready[MC_CH-1:0],
    output logic            o_wr_return_valid[MC_CH-1:0],
    input logic [63:0]      i_awaddr[MC_CH-1:0],
    input logic [511:0]     i_wdata[MC_CH-1:0],
    input logic [63:0]      i_wstrb[MC_CH-1:0],

    //to backend
    output  ed_mc_axi_if_pkg::t_to_nvme_axi4     fe_to_nvme_axi4,
    input   ed_mc_axi_if_pkg::t_from_nvme_axi4   nvme_to_fe_axi4,

    //to CAFU
    input logic             arready[RW_CH-1:0],
    output logic [63:0]     araddr[RW_CH-1:0],
    output logic            arvalid[RW_CH-1:0],
    output logic [11:0]     arid[RW_CH-1:0],
    output logic [5:0]      aruser[RW_CH-1:0],

    input logic             rready,
    input logic             rvalid,
    input logic             rlast,
    input logic [511:0]     rdata,
    input logic [1:0]       rresp,
    input logic [11:0]      rid,

    input logic             wready[RW_CH-1:0],
    output logic            wvalid[RW_CH-1:0],
    output logic [511:0]    wdata[RW_CH-1:0],
    output logic            wlast[RW_CH-1:0], 
    output logic [(512/8)-1:0] wstrb[RW_CH-1:0], 

    input logic             awready[RW_CH-1:0],
    output logic            awvalid[RW_CH-1:0],
    output logic [11:0]     awid[RW_CH-1:0],
    output logic [5:0]      awuser[RW_CH-1:0],
    output logic [63:0]     awaddr[RW_CH-1:0],
    
    input logic             bvalid,
    input logic [1:0]       bresp,
    input logic             bready,
    input logic [11:0]      bid
);

    localparam logic [MC_AXI_WAC_ADDR_BW-1:0] cxl_tag_addr  =       52'h4080000000; //Base address of CXL memory
    localparam logic [MC_AXI_WAC_ADDR_BW-1:0] cxl_data_addr =       52'h4180000000; //Base address of CXL memory

    enum logic [5:0] {  
        STATE_IDLE,
        STATE_RD_TAG,
        STATE_RD_TAG_DONE,
        STATE_RD_TAG_DONE_1,
        STATE_WR_TAG,
        STATE_WR_TAG_DONE,
        STATE_RD_SSD,
        STATE_RD_SSD_DONE,
        STATE_RD_SSD_RD_HOST,
        STATE_RD_SSD_RD_HOST_DONE,
        STATE_RD_SSD_WR_DEV,
        STATE_RD_SSD_WR_DEV_DONE,
        STATE_WR_SSD_ACK,
        STATE_WR_SSD_ACK_DONE,
        STATE_WR_SSD_RD_DEV,
        STATE_WR_SSD_RD_DEV_DONE,
        STATE_WR_SSD_WR_HOST,
        STATE_WR_SSD_WR_HOST_DONE,
        STATE_WR_SSD,
        STATE_WR_SSD_DONE,
        STATE_RD_DATA,
        STATE_RD_DATA_DONE,
        STATE_WR_DATA,
        STATE_WR_DATA_DONE,
        STATE_RD_SSD_RL,   //relase the backend SSD
        STATE_WR_SSD_RL,   //relase the backend SSD
        STATE_RESP
    } state, next_state;

    logic [3:0] channel_status;
    logic [63:0] addr_reg;
    logic [63:0] hash_reg;
    logic [511:0] tag_reg_full;
    logic [63:0] tag_reg;
    logic valid_match;
    logic [511:0] rdata_reg;

    logic [63:0] araddr_reg;
    logic [63:0] awaddr_reg;
    logic [511:0] wdata_reg;
    logic [63:0] wstrb_reg;

    logic [3:0] buf_rd_cnt;
    logic [3:0] buf_rd_rt_cnt;
    logic [3:0] buf_wr_cnt;
    logic [3:0] buf_wr_rt_cnt;
    logic [511:0] buf_reg;
    
    ed_mc_axi_if_pkg::t_from_nvme_axi4   nvme_to_fe_axi4_reg;

    assign o_rdata[0] = rdata_reg;
    assign o_rdata[1] = rdata_reg;
/*---------------------------------
Functions
-----------------------------------*/

/*---------------------------------
Logic
-----------------------------------*/
    always_ff @(posedge axi4_mm_clk) begin
        if (!axi4_mm_rst_n) begin
            state <= STATE_IDLE;
            addr_reg            <= 64'd0;
            hash_reg            <= 64'd0;
            wdata_reg           <= 512'd0;
            wstrb_reg           <= 64'd0;
            rdata_reg           <= 512'd0;
            valid_match         <= 1'b0;
            buf_rd_cnt          <= 4'd0;
            buf_rd_rt_cnt       <= 4'd0;       
            buf_wr_cnt          <= 4'd0;   
            buf_wr_rt_cnt       <= 4'd0; 

            tag_reg             <= 64'd0;
            tag_reg_full        <= 512'd0;      
        end
        else if (i_end_proc) begin
            state <= STATE_IDLE;
            addr_reg <= 64'd0;
            hash_reg <= 64'd0;
            wdata_reg <= 512'd0;
            wstrb_reg <= 64'd0;
            rdata_reg <= 512'd0;
            valid_match <= 1'b0;
            buf_rd_cnt      <= 4'd0;
            buf_rd_rt_cnt   <= 4'd0;       
            buf_wr_cnt      <= 4'd0;   
            buf_wr_rt_cnt   <= 4'd0;     
        end
        else begin
            state <= next_state;

            unique case(state)
                STATE_IDLE: begin
                    buf_rd_cnt      <= 4'd0;
                    buf_rd_rt_cnt   <= 4'd0;       
                    buf_wr_cnt      <= 4'd0;   
                    buf_wr_rt_cnt   <= 4'd0;  
                    //TODO: replace hash with real hash function
                    if (i_wr_valid [0]) begin
                        channel_status <= 4'b0100;
                        addr_reg <= i_awaddr[0];
                        hash_reg <= {40'd0, i_awaddr[0][32:9]};
                        wdata_reg <= i_wdata[0];
                        wstrb_reg <= i_wstrb[0];
                        
                        if (tag_reg[52] == 1'b1) begin //valid bit is 1
                            if (tag_reg[51:9] == i_awaddr[0][51:9]) begin //addr match
                                valid_match <= 1'b1;
                            end
                        end
                    end
                    else if (i_wr_valid[1]) begin
                        channel_status <= 4'b1000;
                        addr_reg <= i_awaddr[1];
                        hash_reg <= {40'd0, i_awaddr[1][32:9]};
                        wdata_reg <= i_wdata[1];
                        wstrb_reg <= i_wstrb[1];
                        
                        if (tag_reg[52] == 1'b1) begin //valid bit is 1
                            if (tag_reg[51:9] == i_awaddr[1][51:9]) begin //addr match
                                valid_match <= 1'b1;
                            end
                        end
                    end
                    else if (i_rd_valid[0]) begin
                        channel_status <= 4'b0001;
                        addr_reg <= i_araddr[0];
                        hash_reg <= {40'd0, i_araddr[0][32:9]};
                        
                        if (tag_reg[52] == 1'b1) begin //valid bit is 1
                            if (tag_reg[51:9] == i_araddr[0][51:9]) begin //addr match
                                valid_match <= 1'b1;
                            end
                        end
                    end
                    else if (i_rd_valid[1]) begin
                        channel_status <= 4'b0010;
                        addr_reg <= i_araddr[1];
                        hash_reg <= {40'd0, i_araddr[1][32:9]};
                        
                        //tag match
                        if (tag_reg[52] == 1'b1) begin //valid bit is 1
                            if (tag_reg[51:9] == i_araddr[1][51:9]) begin //addr match
                                valid_match <= 1'b1;
                            end
                        end
                    end
                end
                STATE_RD_TAG: begin
                    
                end
                STATE_RD_TAG_DONE: begin
                    if (iafu2nvme_from_mc_axi4[hash_reg[3]].rvalid && nvme2iafu_to_mc_axi4[hash_reg[3]].rready) begin
                        if (iafu2nvme_from_mc_axi4[hash_reg[3]].rid == arid_rd_tag) begin
                            tag_reg <= iafu2nvme_from_mc_axi4[hash_reg[3]].rdata[63+64*hash_reg[2:0]-:64];
                            tag_reg_full <= iafu2nvme_from_mc_axi4[hash_reg[3]].rdata;
                        end
                    end
                end
                STATE_RD_TAG_DONE_1: begin
                    if (tag_reg[52] == 1'b1) begin //valid bit is 1
                        if (tag_reg[51:9] == addr_reg[51:9]) begin //addr match
                            valid_match <= 1'b1;
                        end
                        else begin
                            valid_match <= 1'b0;
                        end
                    end
                    else begin
                        valid_match <= 1'b0;
                    end
                end
                STATE_WR_TAG: begin
                    if (channel_status[1:0] != 2'b0) begin
                        tag_reg <= {10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0};
                    end
                    else begin
                        tag_reg <= {10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0};
                    end
                end
                STATE_WR_TAG_DONE: begin

                end
                STATE_RD_SSD: begin
                
                end
                STATE_RD_SSD_DONE: begin
                    if (nvme_to_fe_axi4.ssd_cp_valid) begin
                        nvme_to_fe_axi4_reg <= nvme_to_fe_axi4;
                    end
                end
                STATE_RD_SSD_RD_HOST: begin
                    if (arvalid[0] && arready[0]) begin
                        buf_rd_cnt <= buf_rd_cnt + 4'd1;
                    end
                end
                STATE_RD_SSD_RD_HOST_DONE: begin
                    if (rvalid && rready) begin
                        if (rid == arid_rd_buf_cafu) begin
                            buf_reg <= rdata;
                            buf_rd_rt_cnt <= buf_rd_rt_cnt + 4'd1;
                        end
                    end
                end
                STATE_RD_SSD_WR_DEV: begin
                    if (nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].awvalid && iafu2nvme_from_mc_axi4[buf_wr_cnt[0]].awready) begin
                        buf_wr_cnt <= buf_wr_cnt + 4'd1;
                    end
                end
                STATE_RD_SSD_WR_DEV_DONE: begin
                    if (iafu2nvme_from_mc_axi4[buf_wr_rt_cnt[0]].bvalid && nvme2iafu_to_mc_axi4[buf_wr_rt_cnt[0]].bready) begin
                        if (iafu2nvme_from_mc_axi4[buf_wr_rt_cnt[0]].bid == awid_wr_buf_mc) begin
                            buf_wr_rt_cnt <= buf_wr_rt_cnt + 4'd1;
                        end
                    end
                end
                STATE_WR_SSD_ACK: begin

                end
                STATE_WR_SSD_ACK_DONE: begin
                    if (nvme_to_fe_axi4.ssd_bf_valid) begin
                        nvme_to_fe_axi4_reg <= nvme_to_fe_axi4;
                    end
                end
                STATE_WR_SSD_RD_DEV: begin
                    if (nvme2iafu_to_mc_axi4[buf_rd_cnt[0]].arvalid && iafu2nvme_from_mc_axi4[buf_rd_cnt[0]].arready) begin
                        buf_rd_cnt <= buf_rd_cnt + 4'd1;
                    end
                end
                STATE_WR_SSD_RD_DEV_DONE: begin
                    if (iafu2nvme_from_mc_axi4[buf_rd_rt_cnt[0]].rvalid && nvme2iafu_to_mc_axi4[buf_rd_rt_cnt[0]].rready) begin
                        if (iafu2nvme_from_mc_axi4[buf_rd_rt_cnt[0]].rid == arid_rd_buf_mc) begin
                            buf_rd_rt_cnt <= buf_rd_rt_cnt + 4'd1;
                            buf_reg <=  iafu2nvme_from_mc_axi4[buf_rd_rt_cnt[0]].rdata;
                        end
                    end
                end
                STATE_WR_SSD_WR_HOST: begin
                    if (awvalid[0] && awready[0]) begin
                        buf_wr_cnt <= buf_wr_cnt + 4'd1;
                    end
                    
                    if (bvalid && bready) begin
                        if (bid == awid_wr_buf_cafu) begin
                            buf_wr_rt_cnt <= buf_wr_rt_cnt + 4'd1;
                        end
                    end
                end
                STATE_WR_SSD_WR_HOST_DONE: begin
                    if (bvalid && bready) begin
                        if (bid == awid_wr_buf_cafu) begin
                            buf_wr_rt_cnt <= buf_wr_rt_cnt + 4'd1;
                        end
                    end
                end
                STATE_WR_SSD: begin
                    buf_rd_cnt      <= 4'd0;
                    buf_rd_rt_cnt   <= 4'd0;       
                    buf_wr_cnt      <= 4'd0;   
                    buf_wr_rt_cnt   <= 4'd0;  
                end
                STATE_WR_SSD_DONE: begin
                    if (nvme_to_fe_axi4.ssd_cp_valid) begin
                        nvme_to_fe_axi4_reg <= nvme_to_fe_axi4;
                    end
                end
                STATE_RD_DATA: begin
                
                end
                STATE_RD_DATA_DONE: begin
                    if (iafu2nvme_from_mc_axi4[addr_reg[6]].rvalid && nvme2iafu_to_mc_axi4[addr_reg[6]].rready) begin
                        if (iafu2nvme_from_mc_axi4[addr_reg[6]].rid == arid_rd_data) begin
                            rdata_reg <= iafu2nvme_from_mc_axi4[addr_reg[6]].rdata;    
                        end
                    end
                end
                STATE_WR_DATA: begin
                
                end
                STATE_WR_DATA_DONE: begin

                end
                STATE_RESP: begin

                end
            endcase
        end
    end

    always_comb begin
        //default
        for (int i=0; i<RW_CH; i++) begin
            arvalid[i] = 1'b0;
            araddr[i] = 64'b0;
            arid[i] = 12'b0;
            aruser[i] = 6'b0;

            awvalid[i] = 1'b0;
            awaddr[i] = 64'b0;
            awid[i] = 12'b0;
            awuser[i] = 6'b0;

            wvalid[i] = 1'b0;
            wdata[i] = 512'b0;
            wstrb[i] = 64'b0;
            wlast[i] = 1'b0;
        end

        for (int i=0; i<2; i++) begin
            nvme2iafu_to_mc_axi4[i].bready  = 1'b1;
            nvme2iafu_to_mc_axi4[i].rready  = 1'b1;
            
            nvme2iafu_to_mc_axi4[i].awid    = 8'd0;
            nvme2iafu_to_mc_axi4[i].awaddr  = 52'd0;
            nvme2iafu_to_mc_axi4[i].awlen   = 10'd0;
            nvme2iafu_to_mc_axi4[i].awsize  = cafu_common_pkg::esize_CAFU_512;
            nvme2iafu_to_mc_axi4[i].awburst = cafu_common_pkg::eburst_CAFU_FIXED;
            nvme2iafu_to_mc_axi4[i].awprot  = cafu_common_pkg::eprot_CAFU_UNPRIV_SECURE_DATA;
            nvme2iafu_to_mc_axi4[i].awqos   = cafu_common_pkg::eqos_CAFU_BEST_EFFORT;
            nvme2iafu_to_mc_axi4[i].awvalid = 1'b0;
            nvme2iafu_to_mc_axi4[i].awcache = cafu_common_pkg::ecache_aw_CAFU_DEVICE_NON_BUFFERABLE;
            nvme2iafu_to_mc_axi4[i].awlock  = cafu_common_pkg::elock_CAFU_NORMAL;
            nvme2iafu_to_mc_axi4[i].awregion    = 4'b0000;
            nvme2iafu_to_mc_axi4[i].awuser  = 1'b0;

            nvme2iafu_to_mc_axi4[i].wdata   = 512'd0;
            nvme2iafu_to_mc_axi4[i].wstrb   = 64'd0;
            nvme2iafu_to_mc_axi4[i].wlast   = 1'b0;
            nvme2iafu_to_mc_axi4[i].wvalid  = 1'b0;
            nvme2iafu_to_mc_axi4[i].wuser   = 1'b0;
            
            nvme2iafu_to_mc_axi4[i].arid    = 8'd0;
            nvme2iafu_to_mc_axi4[i].araddr  = 64'd0;
            nvme2iafu_to_mc_axi4[i].arlen   = 10'd0;
            nvme2iafu_to_mc_axi4[i].arsize  = cafu_common_pkg::esize_CAFU_512; 
            nvme2iafu_to_mc_axi4[i].arburst = cafu_common_pkg::eburst_CAFU_FIXED;
            nvme2iafu_to_mc_axi4[i].arprot  = cafu_common_pkg::eprot_CAFU_UNPRIV_SECURE_DATA;
            nvme2iafu_to_mc_axi4[i].arqos   = cafu_common_pkg::eqos_CAFU_BEST_EFFORT;
            nvme2iafu_to_mc_axi4[i].arvalid = 1'b0;
            nvme2iafu_to_mc_axi4[i].arcache = cafu_common_pkg::ecache_ar_CAFU_DEVICE_NON_BUFFERABLE;
            nvme2iafu_to_mc_axi4[i].arlock  = cafu_common_pkg::elock_CAFU_NORMAL;
            nvme2iafu_to_mc_axi4[i].arregion    =   4'b0000;
            nvme2iafu_to_mc_axi4[i].aruser  = 1'b0;
        end

        o_rd_return_valid[0] = 1'b0;
        o_rd_return_valid[1] = 1'b0;
        o_wr_return_valid[0] = 1'b0;
        o_wr_return_valid[1] = 1'b0;

        o_wr_ready[0] = 1'b0;
        o_wr_ready[1] = 1'b0;
        o_rd_ready[0] = 1'b0;
        o_rd_ready[1] = 1'b0;

        // o_ssd_rq_valid = 1'b0;
        // o_ssd_rq_type = 1'b0;   //0 is read, 1 is write
        // o_ssd_rq_addr = 64'd0;
        // o_ssd_rq_hash = 64'd0;
        // o_ssd_comp_ready = 1'b0;
        fe_to_nvme_axi4.ssd_rq_valid = 1'b0;
        fe_to_nvme_axi4.ssd_rq_type = 1'b0;   //0 is read, 1 is write
        fe_to_nvme_axi4.ssd_rq_addr = 64'd0;
        fe_to_nvme_axi4.ssd_rq_hash = 64'd0;
        fe_to_nvme_axi4.ssd_rq_fe_id  = 12'd0;
        fe_to_nvme_axi4.ssd_cp_ready = 1'b0;
        fe_to_nvme_axi4.ssd_bf_ready = 1'b0;
        fe_to_nvme_axi4.ssd_ack_valid = 1'b0;
        fe_to_nvme_axi4.ssd_ack_be_id = 12'd0;
        fe_to_nvme_axi4.ssd_rl_valid = 1'b0;
        fe_to_nvme_axi4.ssd_rl_be_id = 12'd0;

        unique case(state)
            STATE_IDLE: begin
                if (i_wr_valid [0]) begin
                    o_wr_ready[0] = 1'b1;
                end
                else if (i_wr_valid[1]) begin
                    o_wr_ready[1] = 1'b1;
                end
                else if (i_rd_valid[0]) begin
                    o_rd_ready[0] = 1'b1;
                end
                else if (i_rd_valid[1]) begin
                    o_rd_ready[1] = 1'b1;
                end
                else begin
                    o_wr_ready[0] = 1'b0;
                    o_wr_ready[1] = 1'b0;
                    o_rd_ready[0] = 1'b0;
                    o_rd_ready[1] = 1'b0;
                end
            end
            STATE_RD_TAG: begin
                nvme2iafu_to_mc_axi4[hash_reg[3]].arid    = arid_rd_tag;
                nvme2iafu_to_mc_axi4[hash_reg[3]].araddr  = cxl_tag_addr + {hash_reg[57:3], 3'd0, 3'd0};
                nvme2iafu_to_mc_axi4[hash_reg[3]].arvalid = 1'b1;
            end
            STATE_RD_TAG_DONE: begin
                
            end
            STATE_WR_TAG: begin
                nvme2iafu_to_mc_axi4[hash_reg[3]].awvalid = 1'b1;
                nvme2iafu_to_mc_axi4[hash_reg[3]].awaddr = cxl_tag_addr + {hash_reg[57:3], 3'd0, 3'd0}; //address must be 64B aligned
                nvme2iafu_to_mc_axi4[hash_reg[3]].awid = awid_wr_tag;
                // nvme2iafu_to_mc_axi4[hash_reg[3]].awuser = 6'b100000; //host bias, d2d nc write TODO: no need for awuser?

                if (channel_status[1:0] != 2'b0) begin //read request
                    unique case (hash_reg[2:0]) 
                        3'b000: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:64], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b001: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:128], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[63:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b010: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:192], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[127:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b011: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:256], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[191:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b100: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:320], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[255:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b101: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:384], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[319:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b110: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:448], 10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[383:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b111: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {10'b0, 1'b0, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[447:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                    endcase
                end
                else begin  //write request
                    unique case (hash_reg[2:0]) 
                        3'b000: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:64], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b001: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:128], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[63:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b010: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:192], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[127:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b011: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:256], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[191:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b100: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:320], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[255:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b101: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:384], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[319:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b110: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {tag_reg_full[511:448], 10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[383:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                        3'b111: begin
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wdata = {10'b0, 1'b1, 1'b1, addr_reg[51:9], 9'b0, tag_reg_full[447:0]}; 
                            nvme2iafu_to_mc_axi4[hash_reg[3]].wstrb = 64'hffffffffffffffff;    //only need to write 8B
                        end
                    endcase
                end
                nvme2iafu_to_mc_axi4[hash_reg[3]].wvalid = 1'b1;
                nvme2iafu_to_mc_axi4[hash_reg[3]].wlast = 1'b1;
            end
            STATE_WR_TAG_DONE: begin

            end
            STATE_RD_SSD: begin
                // o_ssd_rq_valid = 1'b1;
                // o_ssd_rq_type = 1'b0;
                // o_ssd_rq_addr = addr_reg;
                // o_ssd_rq_hash = hash_reg;
                fe_to_nvme_axi4.ssd_rq_valid = 1'b1;
                fe_to_nvme_axi4.ssd_rq_type = 1'b0;
                fe_to_nvme_axi4.ssd_rq_addr = addr_reg;
                fe_to_nvme_axi4.ssd_rq_hash = hash_reg;
                fe_to_nvme_axi4.ssd_rq_fe_id   = {9'd0, CH_ID[2:0]};
            end
            STATE_RD_SSD_DONE: begin
                // o_ssd_comp_ready = 1'b1;
                fe_to_nvme_axi4.ssd_cp_ready = 1'b1;
            end
            STATE_RD_SSD_RD_HOST: begin
                if (buf_rd_cnt != 4'd8) begin
                    arvalid[0] = 1'b1;
                end
                else begin
                    arvalid[0] = 1'b0;
                end

                araddr[0] = nvme_to_fe_axi4_reg.ssd_cp_addr + {buf_rd_cnt[3:0], 6'd0};
                aruser[0] = 6'b000000;  //d2h, nc read
                arid[0] = arid_rd_buf_cafu;
            end
            STATE_RD_SSD_RD_HOST_DONE: begin
                
            end
            STATE_RD_SSD_WR_DEV: begin
                if (buf_wr_cnt != 4'd8) begin
                    nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].awvalid = 1'b1;
                    nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].wvalid = 1'b1;
                end
                else begin
                    nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].awvalid = 1'b0;
                    nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].wvalid = 1'b0;
                end

                nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].awaddr = cxl_data_addr+ {hash_reg[54:0], buf_wr_cnt[2:0], 6'd0};
                nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].awid = awid_wr_buf_mc;

                nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].wdata = buf_reg;
                nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].wstrb = 64'hffffffffffffffff;
                nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].wlast = 1'b1;
            end
            STATE_RD_SSD_WR_DEV_DONE: begin
                
            end
            STATE_WR_SSD_ACK: begin
                fe_to_nvme_axi4.ssd_rq_valid = 1'b1;
                fe_to_nvme_axi4.ssd_rq_type = 1'b1;
                fe_to_nvme_axi4.ssd_rq_addr = tag_reg;
                fe_to_nvme_axi4.ssd_rq_hash = hash_reg;
                fe_to_nvme_axi4.ssd_rq_fe_id   = {9'd0, CH_ID[2:0]};
            end
            STATE_WR_SSD_ACK_DONE: begin
                fe_to_nvme_axi4.ssd_bf_ready = 1'b1;
            end
            STATE_WR_SSD_RD_DEV: begin
                if (buf_rd_cnt != 4'd8) begin
                    nvme2iafu_to_mc_axi4[buf_rd_cnt[0]].arvalid = 1'b1;
                end
                else begin
                    nvme2iafu_to_mc_axi4[buf_rd_cnt[0]].arvalid = 1'b0;
                end
                
                nvme2iafu_to_mc_axi4[buf_rd_cnt[0]].arid = arid_rd_buf_mc;
                nvme2iafu_to_mc_axi4[buf_rd_cnt[0]].araddr = cxl_data_addr+ {hash_reg[54:0], buf_rd_cnt[2:0], 6'd0};
            end
            STATE_WR_SSD_RD_DEV_DONE: begin
            
            end
            STATE_WR_SSD_WR_HOST: begin
                if (buf_wr_cnt != 4'd8) begin
                    awvalid[0] = 1'b1;
                    wvalid[0] = 1'b1;
                end
                else begin
                    awvalid[0] = 1'b0;
                    wvalid[0] = 1'b0;
                end

                awaddr[0] = nvme_to_fe_axi4_reg.ssd_bf_addr + {buf_wr_cnt[3:0], 6'd0};
                awid[0] = awid_wr_buf_cafu;
                awuser[0] = 6'b000000; //d2h, nc write

                wdata[0] = buf_reg;
                wstrb[0] = 64'hffffffffffffffff;
                wlast[0] = 1'b1;
            end
            STATE_WR_SSD_WR_HOST_DONE: begin
            
            end
            STATE_WR_SSD: begin
                fe_to_nvme_axi4.ssd_ack_valid = 1'b1;
                fe_to_nvme_axi4.ssd_ack_be_id = nvme_to_fe_axi4_reg.ssd_bf_be_id;
            end
            STATE_WR_SSD_DONE: begin
                // o_ssd_comp_ready = 1'b1;
                fe_to_nvme_axi4.ssd_cp_ready = 1'b1;
            end
            STATE_RD_DATA: begin
                nvme2iafu_to_mc_axi4[addr_reg[6]].arvalid = 1'b1;
                nvme2iafu_to_mc_axi4[addr_reg[6]].araddr = cxl_data_addr+ {hash_reg[54:0], addr_reg[8:6], 6'd0};
                nvme2iafu_to_mc_axi4[addr_reg[6]].arid = arid_rd_data;
            end
            STATE_RD_DATA_DONE: begin

            end
            STATE_WR_DATA: begin
                nvme2iafu_to_mc_axi4[addr_reg[6]].awvalid = 1'b1;
                nvme2iafu_to_mc_axi4[addr_reg[6]].awaddr = cxl_data_addr+ {hash_reg[54:0], addr_reg[8:6], 6'd0};
                nvme2iafu_to_mc_axi4[addr_reg[6]].awid = awid_wr_data;

                nvme2iafu_to_mc_axi4[addr_reg[6]].wdata = wdata_reg;
                nvme2iafu_to_mc_axi4[addr_reg[6]].wstrb = wstrb_reg;
                nvme2iafu_to_mc_axi4[addr_reg[6]].wvalid = 1'b1;
                nvme2iafu_to_mc_axi4[addr_reg[6]].wlast = 1'b1;
            end
            STATE_WR_DATA_DONE: begin

            end
            STATE_RESP: begin
                unique case (channel_status) 
                    4'b0001:    o_rd_return_valid[0] = 1'b1;
                    4'b0010:    o_rd_return_valid[1] = 1'b1;
                    4'b0100:    o_wr_return_valid[0] = 1'b1;
                    4'b1000:    o_wr_return_valid[1] = 1'b1;
                    default:    o_rd_return_valid[0] = 1'b0;
                endcase
            end
            default: ;
        endcase
    end
/*---------------------------------
state machine
-----------------------------------*/
    always_comb begin
        next_state = STATE_IDLE;
        unique case(state)
            STATE_IDLE: begin
                if (i_wr_valid [0]) begin
                    if (tag_reg[52] == 1'b1) begin //valid bit is 1
                        if (tag_reg[51:9] == i_awaddr[0][51:9]) begin //addr match
                            next_state = STATE_WR_DATA;
                        end
                        else begin
                            next_state = STATE_RD_TAG;
                        end
                    end
                    else begin
                        next_state = STATE_RD_TAG;
                    end
                end
                else if (i_wr_valid[1]) begin
                    if (tag_reg[52] == 1'b1) begin //valid bit is 1
                        if (tag_reg[51:9] == i_awaddr[1][51:9]) begin //addr match
                            next_state = STATE_WR_DATA;
                        end
                        else begin
                            next_state = STATE_RD_TAG;
                        end
                    end
                    else begin
                        next_state = STATE_RD_TAG;
                    end
                end
                else if (i_rd_valid[0]) begin
                    if (tag_reg[52] == 1'b1) begin //valid bit is 1
                        if (tag_reg[51:9] == i_araddr[0][51:9]) begin //addr match
                            next_state = STATE_RD_DATA;
                        end
                        else begin
                            next_state = STATE_RD_TAG;
                        end
                    end
                    else begin
                        next_state = STATE_RD_TAG;
                    end
                end
                else if (i_rd_valid[1]) begin
                    if (tag_reg[52] == 1'b1) begin //valid bit is 1
                        if (tag_reg[51:9] == i_araddr[1][51:9]) begin //addr match
                            next_state = STATE_RD_DATA;
                        end
                        else begin
                            next_state = STATE_RD_TAG;
                        end
                    end
                    else begin
                        next_state = STATE_RD_TAG;
                    end
                end
                else begin
                    next_state = STATE_IDLE;
                end
            end
            STATE_RD_TAG: begin
                if (nvme2iafu_to_mc_axi4[hash_reg[3]].arvalid && iafu2nvme_from_mc_axi4[hash_reg[3]].arready) begin
                    next_state = STATE_RD_TAG_DONE;
                end
                else begin
                    next_state = STATE_RD_TAG;
                end
            end
            STATE_RD_TAG_DONE: begin
                if (iafu2nvme_from_mc_axi4[hash_reg[3]].rvalid && nvme2iafu_to_mc_axi4[hash_reg[3]].rready) begin
                    if (iafu2nvme_from_mc_axi4[hash_reg[3]].rid == arid_rd_tag) begin
                        next_state = STATE_RD_TAG_DONE_1;
                    end
                    else begin
                        next_state = STATE_RD_TAG_DONE;
                    end
                end
                else begin
                    next_state = STATE_RD_TAG_DONE;
                end
            end
            STATE_RD_TAG_DONE_1: begin
                if (tag_reg[52] == 1'b1) begin //valid bit is 1
                    if (tag_reg[51:9] == addr_reg[51:9]) begin //addr match
                        if (channel_status[1:0] != 2'b0) begin  //read request
                            next_state = STATE_RD_DATA;
                        end
                        else begin
                            next_state = STATE_WR_DATA;
                        end
                    end
                    else begin
                        if (tag_reg[53] == 1'b1) begin//dirty bit is 1 but addr not the same
                            next_state = STATE_WR_SSD_ACK;
                        end
                        else begin  //not dirty
                            next_state = STATE_RD_SSD;
                        end
                    end
                end
                else begin //valid bit is 0
                    next_state = STATE_RD_SSD;
                end               
            end
            STATE_WR_TAG: begin
                if (nvme2iafu_to_mc_axi4[hash_reg[3]].awvalid && iafu2nvme_from_mc_axi4[hash_reg[3]].awready) begin
                    next_state = STATE_WR_TAG_DONE;
                end
                else begin
                    next_state = STATE_WR_TAG;
                end
            end
            STATE_WR_TAG_DONE: begin
                if (iafu2nvme_from_mc_axi4[hash_reg[3]].bvalid && nvme2iafu_to_mc_axi4[hash_reg[3]].bready) begin
                    if (iafu2nvme_from_mc_axi4[hash_reg[3]].bid == awid_wr_tag) begin
                        next_state = STATE_RESP;
                    end
                    else begin
                        next_state = STATE_WR_TAG_DONE;
                    end
                end
                else begin
                    next_state = STATE_WR_TAG_DONE;
                end
            end
            STATE_RD_SSD: begin
                // if (o_ssd_rq_valid && i_ssd_rq_ready) begin
                if (fe_to_nvme_axi4.ssd_rq_valid && nvme_to_fe_axi4.ssd_rq_ready) begin
                    next_state = STATE_RD_SSD_DONE;
                end
                else begin
                    next_state = STATE_RD_SSD;
                end
            end
            STATE_RD_SSD_DONE: begin
                // if (i_ssd_comp_valid && o_ssd_comp_ready) begin
                if (nvme_to_fe_axi4.ssd_cp_valid && fe_to_nvme_axi4.ssd_cp_ready) begin
                    next_state = STATE_RD_SSD_RD_HOST;
                end
                else begin
                    next_state = STATE_RD_SSD_DONE;
                end
            end
            STATE_RD_SSD_RD_HOST: begin
                if (arvalid[0] && arready[0]) begin
                    next_state = STATE_RD_SSD_RD_HOST_DONE;
                end
                else begin
                    next_state = STATE_RD_SSD_RD_HOST;
                end
            end
            STATE_RD_SSD_RD_HOST_DONE: begin
                if (rvalid && rready) begin
                    if (rid == arid_rd_buf_cafu) begin
                        next_state = STATE_RD_SSD_WR_DEV;
                    end
                    else begin
                        next_state = STATE_RD_SSD_RD_HOST_DONE;
                    end
                end
                else begin
                    next_state = STATE_RD_SSD_RD_HOST_DONE;
                end
            end
            STATE_RD_SSD_WR_DEV: begin
                if (nvme2iafu_to_mc_axi4[buf_wr_cnt[0]].awvalid && iafu2nvme_from_mc_axi4[buf_wr_cnt[0]].awready) begin
                    next_state = STATE_RD_SSD_WR_DEV_DONE;
                end
                else begin
                    next_state = STATE_RD_SSD_WR_DEV;
                end
            end
            STATE_RD_SSD_WR_DEV_DONE: begin
                if (iafu2nvme_from_mc_axi4[buf_wr_rt_cnt[0]].bvalid && nvme2iafu_to_mc_axi4[buf_wr_rt_cnt[0]].bready) begin
                    if (iafu2nvme_from_mc_axi4[buf_wr_rt_cnt[0]].bid == awid_wr_buf_mc) begin
                        if (buf_wr_rt_cnt == 4'd7) begin
                            if (channel_status[1:0] != 2'b0) begin
                                next_state = STATE_RD_SSD_RL;
                            end
                            else begin
                                next_state = STATE_WR_DATA;
                            end
                        end
                        else begin
                            next_state = STATE_RD_SSD_RD_HOST;
                            end
                    end
                    else begin
                        next_state = STATE_RD_SSD_WR_DEV_DONE;
                    end
                end
                else begin
                    next_state = STATE_RD_SSD_WR_DEV_DONE;
                end
            end
            STATE_RD_SSD_RL: begin
                if (fe_to_nvme_axi4.ssd_rl_valid && nvme_to_fe_axi4.ssd_rl_ready) begin
                    next_state[3] = STATE_RD_DATA;
                end
                else begin
                    next_state[3] = STATE_RD_SSD_RL;
                end
            end
            STATE_WR_SSD_ACK: begin
                if (fe_to_nvme_axi4.ssd_rq_valid && nvme_to_fe_axi4.ssd_rq_ready) begin
                    next_state = STATE_WR_SSD_ACK_DONE;
                end
                else begin
                    next_state = STATE_WR_SSD_ACK;
                end
            end
            STATE_WR_SSD_ACK_DONE: begin
                if (nvme_to_fe_axi4.ssd_bf_valid && fe_to_nvme_axi4.ssd_bf_ready) begin
                    next_state = STATE_WR_SSD_RD_DEV;
                end
                else begin
                    next_state = STATE_WR_SSD_ACK_DONE;
                end
            end
            STATE_WR_SSD_RD_DEV: begin
                if (nvme2iafu_to_mc_axi4[buf_rd_cnt[0]].arvalid && iafu2nvme_from_mc_axi4[buf_rd_cnt[0]].arready) begin
                    next_state = STATE_WR_SSD_RD_DEV_DONE;
                end
                else begin
                    next_state = STATE_WR_SSD_RD_DEV;
                end
            end
            STATE_WR_SSD_RD_DEV_DONE: begin
                if (iafu2nvme_from_mc_axi4[buf_rd_rt_cnt[0]].rvalid && nvme2iafu_to_mc_axi4[buf_rd_rt_cnt[0]].rready) begin
                    if (iafu2nvme_from_mc_axi4[buf_rd_rt_cnt[0]].rid == arid_rd_buf_mc) begin
                        next_state = STATE_WR_SSD_WR_HOST;
                    end
                    else begin
                        next_state = STATE_WR_SSD_RD_DEV_DONE;
                    end
                end
                else begin
                    next_state = STATE_WR_SSD_RD_DEV_DONE;
                end
            end
            STATE_WR_SSD_WR_HOST: begin
                if (awvalid[0] && awready[0]) begin
                    next_state = STATE_WR_SSD_WR_HOST_DONE;
                end
                else begin
                    next_state = STATE_WR_SSD_WR_HOST;
                end
            end
            STATE_WR_SSD_WR_HOST_DONE: begin
                if (bvalid && bready) begin
                    if (bid == awid_wr_buf_cafu) begin
                        if (buf_wr_rt_cnt == 4'd7) begin
                            next_state = STATE_WR_SSD;
                        end
                        else begin
                            next_state = STATE_WR_SSD_RD_DEV;
                        end
                    end
                    else begin
                        next_state = STATE_WR_SSD_WR_HOST_DONE;
                    end
                end
                else begin
                    next_state = STATE_WR_SSD_WR_HOST_DONE;
                end
            end
            STATE_WR_SSD: begin
                if (fe_to_nvme_axi4.ssd_ack_valid && nvme_to_fe_axi4.ssd_ack_ready) begin
                    next_state = STATE_WR_SSD_DONE;
                end
                else begin
                    next_state = STATE_WR_SSD;
                end
            end
            STATE_WR_SSD_DONE: begin
                if (nvme_to_fe_axi4.ssd_cp_valid && fe_to_nvme_axi4.ssd_cp_ready) begin
                    next_state = STATE_WR_SSD_RL;
                end
                else begin
                    next_state = STATE_WR_SSD_DONE;
                end
            end
            STATE_WR_SSD_RL: begin
                if (fe_to_nvme_axi4.ssd_rl_valid && nvme_to_fe_axi4.ssd_rl_ready) begin
                        next_state[3] = STATE_RD_SSD;
                    end
                    else begin
                        next_state[3] = STATE_WR_SSD_RL;
                    end
                end
            STATE_RD_DATA: begin
                if (nvme2iafu_to_mc_axi4[addr_reg[6]].arvalid && iafu2nvme_from_mc_axi4[addr_reg[6]].arready) begin
                    next_state = STATE_RD_DATA_DONE;
                end
                else begin
                    next_state = STATE_RD_DATA;
                end
            end
            STATE_RD_DATA_DONE: begin
                if (iafu2nvme_from_mc_axi4[addr_reg[6]].rvalid && nvme2iafu_to_mc_axi4[addr_reg[6]].rready) begin
                    if (iafu2nvme_from_mc_axi4[addr_reg[6]].rid == arid_rd_data) begin
                        if (valid_match) begin
                            next_state = STATE_RESP;
                        end
                        else begin
                            next_state = STATE_WR_TAG;
                        end
                    end
                    else begin
                        next_state = STATE_RD_DATA_DONE;
                    end
                end
                else begin
                    next_state = STATE_RD_DATA_DONE;
                end
            end
            STATE_WR_DATA: begin
                if (nvme2iafu_to_mc_axi4[addr_reg[6]].awvalid && iafu2nvme_from_mc_axi4[addr_reg[6]].awready) begin
                    next_state = STATE_WR_DATA_DONE;
                end
                else begin
                    next_state = STATE_WR_DATA;
                end
            end
            STATE_WR_DATA_DONE: begin
                if (iafu2nvme_from_mc_axi4[addr_reg[6]].bvalid && nvme2iafu_to_mc_axi4[addr_reg[6]].bready) begin
                    if (iafu2nvme_from_mc_axi4[addr_reg[6]].bid == awid_wr_data) begin
                        if (valid_match) begin
                            if (tag_reg[53] == 1'b1) begin  //dirty bit is 1, no need to write tag
                                next_state = STATE_RESP;
                            end
                            else begin
                                next_state = STATE_WR_TAG;
                            end
                        end
                        else begin
                            next_state = STATE_WR_TAG;
                        end
                    end
                    else begin
                        next_state = STATE_WR_DATA_DONE;
                    end
                end
                else begin
                    next_state = STATE_WR_DATA_DONE;
                end
            end
            STATE_RESP: begin
                unique case (channel_status) 
                    4'b0001: begin
                        if (o_rd_return_valid[0] & i_rd_return_ready[0]) begin
                            next_state = STATE_IDLE;
                        end
                        else begin
                            next_state = STATE_RESP;
                        end
                    end
                    4'b0010: begin
                        if (o_rd_return_valid[1] & i_rd_return_ready[1]) begin
                            next_state = STATE_IDLE;
                        end
                        else begin
                            next_state = STATE_RESP;
                        end
                    end
                    4'b0100: begin
                        if (o_wr_return_valid[0] & i_wr_return_ready[0]) begin
                            next_state = STATE_IDLE;
                        end
                        else begin
                            next_state = STATE_RESP;
                        end
                    end
                    4'b1000: begin
                        if (o_wr_return_valid[1] & i_wr_return_ready[1]) begin
                            next_state = STATE_IDLE;
                        end
                        else begin
                            next_state = STATE_RESP;
                        end
                    end
                    default: begin
                        if (o_rd_return_valid[0] & i_rd_return_ready[0]) begin
                            next_state = STATE_IDLE;
                        end
                        else begin
                            next_state = STATE_RESP;
                        end
                    end
                endcase
            end
            default: next_state = STATE_IDLE;
        endcase
    end


















/*---------------------------------
Performance Counter
-----------------------------------*/
    // (* preserve_for_debug *) logic [31:0] STATE_RD_TAG_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_TAG_DONE_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_TAG_DONE_1_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_TAG_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_TAG_DONE_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_SSD_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_SSD_DONE_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_SSD_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_SSD_DONE_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_DATA_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_DATA_DONE_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_DATA_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_DATA_DONE_CNT;
    // (* preserve_for_debug *) logic [31:0] STATE_RESP_CNT;

    // (* preserve_for_debug *) logic [31:0] STATE_RD_TAG_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_TAG_DONE_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_TAG_DONE_1_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_TAG_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_TAG_DONE_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_SSD_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_SSD_DONE_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_SSD_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_SSD_DONE_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_DATA_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RD_DATA_DONE_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_DATA_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_WR_DATA_DONE_NUM;
    // (* preserve_for_debug *) logic [31:0] STATE_RESP_NUM;

    // always_ff @(posedge axi4_mm_clk) begin
    //     if (!axi4_mm_rst_n) begin
    //         STATE_RD_TAG_CNT        <=  '0;
    //         STATE_RD_TAG_DONE_CNT   <=  '0;
    //         STATE_RD_TAG_DONE_1_CNT <=  '0;
    //         STATE_WR_TAG_CNT        <=  '0;
    //         STATE_WR_TAG_DONE_CNT   <=  '0;
    //         STATE_RD_SSD_CNT        <=  '0;
    //         STATE_RD_SSD_DONE_CNT   <=  '0;
    //         STATE_WR_SSD_CNT        <=  '0;
    //         STATE_WR_SSD_DONE_CNT   <=  '0;
    //         STATE_RD_DATA_CNT       <=  '0;
    //         STATE_RD_DATA_DONE_CNT  <=  '0;
    //         STATE_WR_DATA_CNT       <=  '0;
    //         STATE_WR_DATA_DONE_CNT  <=  '0;
    //         STATE_RESP_CNT          <=  '0;

    //         STATE_RD_TAG_NUM        <=  '0;        
    //         STATE_RD_TAG_DONE_NUM   <=  '0;            
    //         STATE_RD_TAG_DONE_1_NUM <=  '0;            
    //         STATE_WR_TAG_NUM        <=  '0;        
    //         STATE_WR_TAG_DONE_NUM   <=  '0;            
    //         STATE_RD_SSD_NUM        <=  '0;        
    //         STATE_RD_SSD_DONE_NUM   <=  '0;            
    //         STATE_WR_SSD_NUM        <=  '0;        
    //         STATE_WR_SSD_DONE_NUM   <=  '0;            
    //         STATE_RD_DATA_NUM       <=  '0;        
    //         STATE_RD_DATA_DONE_NUM  <=  '0;            
    //         STATE_WR_DATA_NUM       <=  '0;        
    //         STATE_WR_DATA_DONE_NUM  <=  '0;            
    //         STATE_RESP_NUM          <=  '0;    
    //     end
    //     else begin
    //         unique case(state)
    //             STATE_IDLE: begin

    //             end
    //             STATE_RD_TAG: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_TAG_NUM <= STATE_RD_TAG_NUM + 1;
    //                 end
    //                 STATE_RD_TAG_CNT <= STATE_RD_TAG_CNT + 1;
    //             end
    //             STATE_RD_TAG_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_TAG_DONE_NUM <= STATE_RD_TAG_DONE_NUM + 1;
    //                 end
    //                 STATE_RD_TAG_DONE_CNT <= STATE_RD_TAG_DONE_CNT + 1;
    //             end
    //             STATE_RD_TAG_DONE_1: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_TAG_DONE_1_NUM <= STATE_RD_TAG_DONE_1_NUM + 1;
    //                 end
    //                 STATE_RD_TAG_DONE_1_CNT <= STATE_RD_TAG_DONE_1_CNT + 1;
    //             end
    //             STATE_WR_TAG: begin
    //                 if (next_state != state) begin
    //                     STATE_WR_TAG_NUM <= STATE_WR_TAG_NUM + 1;
    //                 end
    //                 STATE_WR_TAG_CNT <= STATE_WR_TAG_CNT + 1;
    //             end
    //             STATE_WR_TAG_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_WR_TAG_DONE_NUM <= STATE_WR_TAG_DONE_NUM + 1;
    //                 end
    //                 STATE_WR_TAG_DONE_CNT <= STATE_WR_TAG_DONE_CNT + 1;
    //             end
    //             STATE_RD_SSD: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_SSD_NUM <= STATE_RD_SSD_NUM + 1;
    //                 end
    //                 STATE_RD_SSD_CNT <= STATE_RD_SSD_CNT + 1;
    //             end
    //             STATE_RD_SSD_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_SSD_DONE_NUM <= STATE_RD_SSD_DONE_NUM + 1;
    //                 end
    //                 STATE_RD_SSD_DONE_CNT <= STATE_RD_SSD_DONE_CNT + 1;
    //             end
    //             STATE_WR_SSD: begin
    //                 if (next_state != state) begin
    //                     STATE_WR_SSD_NUM <= STATE_WR_SSD_NUM + 1;
    //                 end
    //                 STATE_WR_SSD_CNT <= STATE_WR_SSD_CNT + 1;
    //             end
    //             STATE_WR_SSD_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_WR_SSD_DONE_NUM <= STATE_WR_SSD_DONE_NUM + 1;
    //                 end
    //                 STATE_WR_SSD_DONE_CNT <= STATE_WR_SSD_DONE_CNT + 1;
    //             end
    //             STATE_RD_DATA: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_DATA_NUM <= STATE_RD_DATA_NUM + 1;
    //                 end
    //                 STATE_RD_DATA_CNT <= STATE_RD_DATA_CNT + 1;
    //             end
    //             STATE_RD_DATA_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_RD_DATA_DONE_NUM <= STATE_RD_DATA_DONE_NUM + 1;
    //                 end
    //                 STATE_RD_DATA_DONE_CNT <= STATE_RD_DATA_DONE_CNT + 1;
    //             end
    //             STATE_WR_DATA: begin
    //                 if (next_state != state) begin
    //                     STATE_WR_DATA_NUM <= STATE_WR_DATA_NUM + 1;
    //                 end
    //                 STATE_WR_DATA_CNT <= STATE_WR_DATA_CNT + 1;
    //             end
    //             STATE_WR_DATA_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_WR_DATA_DONE_NUM <= STATE_WR_DATA_DONE_NUM + 1;
    //                 end
    //                 STATE_WR_DATA_DONE_CNT <= STATE_WR_DATA_DONE_CNT + 1;
    //             end
    //             STATE_RESP: begin
    //                 if (next_state != state) begin
    //                     STATE_RESP_NUM <= STATE_RESP_NUM + 1;
    //                 end
    //                 STATE_RESP_CNT <= STATE_RESP_CNT + 1;
    //             end

    //             default: begin

    //             end
    //         endcase
    //     end
    // end


endmodule



// unique case(state)
//     STATE_IDLE: begin

//     end
//     STATE_RD_TAG: begin
    
//     end
//     STATE_RD_TAG_DONE: begin

//     end
//     STATE_WR_TAG: begin
    
//     end
//     STATE_WR_TAG_DONE: begin

//     end
//     STATE_RD_SSD: begin
    
//     end
//     STATE_RD_SSD_DONE: begin

//     end
//     STATE_WR_SSD: begin
    
//     end
//     STATE_WR_SSD_DONE: begin

//     end
//     STATE_RD_DATA: begin
    
//     end
//     STATE_RD_DATA_DONE: begin

//     end
//     STATE_WR_DATA: begin
    
//     end
//     STATE_WR_DATA_DONE: begin

//     end
//     STATE_RESP: begin

//     end
// endcase