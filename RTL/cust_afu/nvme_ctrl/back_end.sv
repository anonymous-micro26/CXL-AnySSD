/*
Module: back_end
Purpose: control SSD side state machine
Date: 12/17/24
*/

module back_end
import ed_mc_axi_if_pkg::*;
#(
    parameter RW_CH = 1, //number of read/write channel to CAFU
    parameter logic [5:0] CH_ID = 0,

    parameter arid_rd_cq = 3,
    parameter awid_wr_sq = 3
)
(
    input logic axi4_mm_clk,
    input logic axi4_mm_rst_n,

    //from csr    
    input logic [63:0]  i_sq_addr,   //submission queue
    input logic [63:0]  i_cq_addr,   //completion queue
    input logic [63:0]  i_sq_tail,
    input logic [63:0]  i_cq_head,
    input logic         i_update,
    input logic         i_end_proc,

    input logic [63:0]  i_host_buf_addr,

    //to PIO
    output logic            pio_sqdb_valid,
    output logic [63:0]     pio_sqdb_tail,
    input logic             pio_sqdb_ready,

    output logic            pio_cqdb_valid,
    output logic [63:0]     pio_cqdb_head,
    input logic             pio_cqdb_ready,

    //from front_end
    input  ed_mc_axi_if_pkg::t_to_nvme_axi4         nvme_to_be_axi4,
    output ed_mc_axi_if_pkg::t_from_nvme_axi4       be_to_nvme_axi4,

    // output logic o_ssd_rq_ready     ,

    // input logic i_ssd_rq_valid      ,
    // input logic i_ssd_rq_type       ,
    // input logic [63:0] i_ssd_rq_addr,
    // input logic [63:0] i_ssd_rq_hash,
    // input logic [11:0] i_ssd_rq_id  ,

    // output logic o_ssd_comp_valid,
    // input logic i_ssd_comp_ready,

    //to CAFU
    input logic rready,
    input logic rvalid,
    input logic rlast,
    input logic [511:0] rdata,
    input logic [1:0] rresp,
    input logic [11:0] rid,

    input logic arready[RW_CH-1:0],
    output logic [63:0] araddr[RW_CH-1:0],
    output logic arvalid[RW_CH-1:0],
    output logic [11:0] arid[RW_CH-1:0],
    output logic [5:0] aruser[RW_CH-1:0],

    input logic wready[RW_CH-1:0],
    output logic wvalid[RW_CH-1:0],
    output logic [511:0] wdata[RW_CH-1:0],
    output logic wlast[RW_CH-1:0], 
    output logic [(512/8)-1:0] wstrb[RW_CH-1:0], 

    input logic awready[RW_CH-1:0],
    output logic awvalid[RW_CH-1:0],
    output logic [11:0] awid[RW_CH-1:0],
    output logic [5:0] awuser[RW_CH-1:0],
    output logic [63:0] awaddr[RW_CH-1:0],
    
    input logic bvalid,
    input logic [1:0] bresp,
    input logic bready,
    input logic [11:0] bid
);

    localparam logic [MC_AXI_WAC_ADDR_BW-1:0] cxl_data_addr =       52'h4180000000; //Base address of CXL memory

    enum logic [4:0] {
        STATE_IDLE,
        STATE_CHECK,
        STATE_CHECK_DONE,
        STATE_WRITE_SQ,
        STATE_WRITE_SQ_DONE,
        STATE_READ_CQ,
        STATE_READ_CQ_DONE,
        STATE_WAIT_SQDB,
        STATE_WAIT_SQDB_DONE,
        STATE_WAIT_CQDB,
        STATE_WAIT_CQDB_DONE,
        STATE_FINISH,
        STATE_STALL
    } state, next_state;

    logic [63:0] sq_tail;
    logic [63:0] cq_head;
    logic [63:0] sq_addr;
    logic [63:0] cq_addr;

    // logic [63:0] hash_reg;
    // logic [63:0] addr_reg;
    // logic type_reg;
    ed_mc_axi_if_pkg::t_to_nvme_axi4 nvme_to_be_axi4_reg;

    logic [15:0] sq_cid;
    logic [8:0] cq_end_index;

    logic [63:0] cxl_data_ptr;

    logic [1:0] channel_id;

    // assign cxl_data_ptr = cxl_data_addr + {hash_reg[54:0], 9'd0};
    assign cxl_data_ptr = i_host_buf_addr;

    assign pio_sqdb_tail = {54'b0, sq_tail[9:0]};
    assign pio_cqdb_head = {54'b0, cq_head[9:0]};

    assign cq_end_index = {cq_head[1:0],7'b01101111};


/*---------------------------------
functions
-----------------------------------*/


/*---------------------------------
Logic
-----------------------------------*/   
    always_ff @(posedge axi4_mm_clk) begin
        if (!axi4_mm_rst_n) begin
            state <= STATE_IDLE;
            sq_tail <= '0;
            cq_head <= '0;
            sq_addr <= '0;
            cq_addr <= '0;

            sq_cid <= 16'h1001;
        end
        else if (i_end_proc) begin
            state <= STATE_IDLE;
            sq_tail <= '0;
            cq_head <= '0;
            sq_addr <= '0;
            cq_addr <= '0;

            sq_cid <= 16'h1001;
        end
        else begin
            state <= next_state;

            if (i_update) begin
                sq_tail <= i_sq_tail;
                cq_head <= i_cq_head;
                sq_addr <= i_sq_addr;
                cq_addr <= i_cq_addr;
            end

            unique case (state)
                STATE_IDLE: begin
                    if (nvme_to_be_axi4.ssd_rq_valid && be_to_nvme_axi4.ssd_rq_ready) begin
                        // hash_reg <= i_ssd_rq_hash;
                        // addr_reg <= i_ssd_rq_addr;
                        // type_reg <= i_ssd_rq_type;
                        nvme_to_be_axi4_reg <= nvme_to_be_axi4;
                    end
                end
                STATE_CHECK: begin

                end
                STATE_CHECK_DONE: begin

                end
                STATE_WRITE_SQ: begin
                    if (awvalid[0] & awready[0]) begin
                        sq_tail <= sq_tail + 64'd1;
                    end
                end
                STATE_WRITE_SQ_DONE: begin

                end
                STATE_READ_CQ: begin

                end
                STATE_READ_CQ_DONE: begin
                    if (rvalid & rready) begin
                        if (rid == arid_rd_cq) begin
                            if (rdata[cq_end_index-:16] == sq_cid) begin  //cid match, cq completed 
                                cq_head <= cq_head + 64'd1;
                                sq_cid <= sq_cid + 64'd1;
                            end
                        end
                    end
                end
                STATE_WAIT_SQDB: begin

                end
                STATE_WAIT_SQDB_DONE: begin

                end
                STATE_WAIT_CQDB: begin

                end
                STATE_WAIT_CQDB_DONE: begin

                end
                STATE_FINISH: begin

                end
                default: begin

                end
            endcase

        end
    end

    always_comb begin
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

        pio_sqdb_valid = 1'b0;
        pio_cqdb_valid = 1'b0;

        // o_ssd_rq_ready = 1'b0;
        // o_ssd_comp_valid = 1'b0;
        
        be_to_nvme_axi4.ssd_rq_ready = 1'b0;
        
        be_to_nvme_axi4.ssd_cp_valid = 1'b0;
        be_to_nvme_axi4.ssd_cp_addr  = 64'b0;
        be_to_nvme_axi4.ssd_cp_fe_id = 12'b0;
        be_to_nvme_axi4.ssd_cp_be_id = 12'b0;
        
        be_to_nvme_axi4.ssd_bf_valid = 1'b0;
        be_to_nvme_axi4.ssd_bf_addr  = 64'b0;
        be_to_nvme_axi4.ssd_bf_be_id = 12'b0;
        be_to_nvme_axi4.ssd_bf_fe_id = 12'b0;

        be_to_nvme_axi4.ssd_ack_ready = 1'b0;
        
        be_to_nvme_axi4.ssd_rl_ready = 1'b0;

        unique case (state)
            STATE_IDLE: begin
                // o_ssd_rq_ready = 1'b1;
                be_to_nvme_axi4.ssd_rq_ready = 1'b1;
            end
            STATE_CHECK: begin
                if (nvme_to_be_axi4_reg.ssd_rq_type == 1'b0) begin //read request, skip check

                end
                else begin  //write request, send bf signal 
                    be_to_nvme_axi4.ssd_bf_valid = 1'b1;
                    be_to_nvme_axi4.ssd_bf_addr  = cxl_data_ptr;
                    be_to_nvme_axi4.ssd_bf_be_id = {9'd0, CH_ID[2:0]};
                    be_to_nvme_axi4.ssd_bf_fe_id = nvme_to_be_axi4_reg.ssd_rq_fe_id;
                end
            end
            STATE_CHECK_DONE: begin
                if (nvme_to_be_axi4_reg.ssd_rq_type == 1'b0) begin //read request, skip check

                end
                else begin //write request, wait ack signal 
                    be_to_nvme_axi4.ssd_ack_ready = 1'b1;
                end
            end
            STATE_WRITE_SQ: begin
                awaddr[0] = sq_addr + {48'b0,sq_tail[9:0],6'b0};
                awvalid[0] = 1'b1;
                awid[0] = awid_wr_sq;
                //awuser[0] = 6'b100000; //non cacheable, host bias, D2D write
                awuser[0] = 6'b000000; //non cacheable, host bias, D2H write

                wvalid[0] = 1'b1;
                if (nvme_to_be_axi4_reg.ssd_rq_type == 1'b0) begin //read request
                    wdata[0] = {64'h0,
                            64'h0000000000000000,
                            {32'h0,nvme_to_be_axi4_reg.ssd_rq_addr[40:9]},             //TODO: change SLBA
                            64'h0,
                            cxl_data_ptr,
                            64'h0,
                            64'h0,
                            {16'h0000,16'h0001,sq_cid,16'h0002}};  //TODO: change CID
                end
                else begin  //write request
                    wdata[0] = {64'h0,
                            64'h0000000000000000,
                            {32'h0,nvme_to_be_axi4_reg.ssd_rq_addr[40:9]},             //TODO: change SLBA
                            64'h0,
                            cxl_data_ptr,
                            64'h0,
                            64'h0,
                            {16'h0000,16'h0001,sq_cid, 16'h0001}};  //TODO: change CID
                end
                wstrb[0] = 64'hffffffffffffffff;
                wlast[0] = 1'b1;
            end
            STATE_WRITE_SQ_DONE: begin

            end
            STATE_READ_CQ: begin
                arvalid[0] = 1'b1;
                araddr[0] = cq_addr + {50'b0,cq_head[9:2],6'b0};
                arid[0] = arid_rd_cq;
                aruser[0] = 6'b000000; //non cachenable, D2H read
            end
            STATE_READ_CQ_DONE: begin

            end
            STATE_WAIT_SQDB: begin
                pio_sqdb_valid = 1'b1;
            end
            STATE_WAIT_SQDB_DONE: begin

            end
            STATE_WAIT_CQDB: begin
                pio_cqdb_valid = 1'b1;
            end
            STATE_WAIT_CQDB_DONE: begin

            end
            STATE_FINISH: begin
                // o_ssd_comp_valid = 1'b1;
                be_to_nvme_axi4.ssd_cp_valid = 1'b1;
                be_to_nvme_axi4.ssd_cp_addr = cxl_data_ptr;
                be_to_nvme_axi4.ssd_cp_fe_id = nvme_to_be_axi4_reg.ssd_rq_fe_id;
                be_to_nvme_axi4.ssd_cp_be_id = {9'd0, CH_ID[2:0]};
            end
            STATE_STALL: begin
                be_to_nvme_axi4.ssd_rl_ready = 1'b1;
            end
            default: begin

            end
        endcase
    end

/*---------------------------------
state machine
-----------------------------------*/
    always_comb begin
        unique case (state)
            STATE_IDLE: begin
                if (nvme_to_be_axi4.ssd_rq_valid && be_to_nvme_axi4.ssd_rq_ready) begin
                    next_state = STATE_CHECK;
                end
                else begin
                    next_state = STATE_IDLE;
                end
            end
            STATE_CHECK: begin
                if (nvme_to_be_axi4_reg.ssd_rq_type == 1'b0) begin
                    next_state = STATE_CHECK_DONE;
                end
                else begin
                    if (be_to_nvme_axi4.ssd_bf_valid && nvme_to_be_axi4.ssd_bf_ready) begin
                        next_state = STATE_CHECK_DONE;
                    end
                    else begin
                        next_state = STATE_CHECK;
                    end
                end
            end
            STATE_CHECK_DONE: begin
                if (nvme_to_be_axi4_reg.ssd_rq_type == 1'b0) begin
                    next_state = STATE_WRITE_SQ;
                end
                else begin
                    if (nvme_to_be_axi4.ssd_ack_valid && be_to_nvme_axi4.ssd_ack_ready) begin
                        next_state = STATE_WRITE_SQ;
                    end
                    else begin
                        next_state = STATE_CHECK_DONE;
                    end
                end
            end
            STATE_WRITE_SQ: begin
                if (awvalid[0] && awready[0]) begin
                    next_state = STATE_WRITE_SQ_DONE;
                end 
                else begin
                    next_state = STATE_WRITE_SQ;
                end
            end
            STATE_WRITE_SQ_DONE: begin
                if (bvalid && bready) begin
                    if (bid == awid_wr_sq) begin
                        next_state = STATE_WAIT_SQDB;
                    end
                    else begin
                        next_state = STATE_WRITE_SQ_DONE;
                    end
                end
                else begin
                    next_state = STATE_WRITE_SQ_DONE;
                end
            end
            STATE_READ_CQ: begin
                if (arvalid[0] & arready[0]) begin
                    next_state = STATE_READ_CQ_DONE;
                end
                else begin
                    next_state = STATE_READ_CQ;
                end
            end
            STATE_READ_CQ_DONE: begin
                if (rvalid & rready) begin
                    if (rid == arid_rd_cq) begin
                        if (rdata[cq_end_index-:16] == sq_cid) begin  //cid match, cq completed 
                            next_state = STATE_WAIT_CQDB;
                        end
                        else begin  //have not finished, continue poll
                            next_state = STATE_READ_CQ;
                        end
                    end
                    else begin
                        next_state = STATE_READ_CQ_DONE;
                    end
                end
                else begin
                    next_state = STATE_READ_CQ_DONE;
                end
            end
            STATE_WAIT_SQDB: begin
                if (pio_sqdb_valid & pio_sqdb_ready) begin
                    next_state = STATE_WAIT_SQDB_DONE;
                end
                else begin
                    next_state = STATE_WAIT_SQDB;
                end
            end
            STATE_WAIT_SQDB_DONE: begin
                if (!pio_sqdb_ready) begin
                    next_state = STATE_READ_CQ;
                end
                else begin
                    next_state = STATE_WAIT_SQDB_DONE;
                end
            end
            STATE_WAIT_CQDB: begin
                if (pio_cqdb_valid & pio_cqdb_ready) begin
                    next_state = STATE_WAIT_CQDB_DONE;
                end
                else begin
                    next_state = STATE_WAIT_CQDB;
                end
            end
            STATE_WAIT_CQDB_DONE: begin
                if (!pio_cqdb_ready) begin
                    next_state = STATE_FINISH;
                end
                else begin
                    next_state = STATE_WAIT_CQDB_DONE;
                end
            end
            STATE_FINISH: begin
                if (be_to_nvme_axi4.ssd_cp_valid && nvme_to_be_axi4.ssd_cp_ready) begin
                    next_state = STATE_STALL;
                end
                else begin
                    next_state = STATE_FINISH;
                end
            end
            STATE_STALL: begin
                if (nvme_to_be_axi4.ssd_rl_valid && be_to_nvme_axi4.ssd_rl_ready) begin
                    next_state = STATE_IDLE;
                end
                else begin
                    next_state = STATE_STALL;
                end
            end
            default: begin
                next_state = STATE_IDLE;
            end
        endcase
    end       

/*---------------------------------
Performance Counter
-----------------------------------*/
    // (* preserve_for_debug *) logic [31:0] STATE_WRITE_SQ_NUM        ;  
    // (* preserve_for_debug *) logic [31:0] STATE_WRITE_SQ_DONE_NUM   ;      
    // (* preserve_for_debug *) logic [31:0] STATE_READ_CQ_NUM         ;  
    // (* preserve_for_debug *) logic [31:0] STATE_READ_CQ_DONE_NUM    ;      
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_SQDB_NUM       ;  
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_SQDB_DONE_NUM  ;          
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_CQDB_NUM       ;  
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_CQDB_DONE_NUM  ;          
    // (* preserve_for_debug *) logic [31:0] STATE_FINISH_NUM          ;  
    
    // (* preserve_for_debug *) logic [31:0] STATE_WRITE_SQ_CNT        ;  
    // (* preserve_for_debug *) logic [31:0] STATE_WRITE_SQ_DONE_CNT   ;      
    // (* preserve_for_debug *) logic [31:0] STATE_READ_CQ_CNT         ;  
    // (* preserve_for_debug *) logic [31:0] STATE_READ_CQ_DONE_CNT    ;      
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_SQDB_CNT       ;  
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_SQDB_DONE_CNT  ;          
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_CQDB_CNT       ;  
    // (* preserve_for_debug *) logic [31:0] STATE_WAIT_CQDB_DONE_CNT  ;          
    // (* preserve_for_debug *) logic [31:0] STATE_FINISH_CNT          ;  


    // always_ff @(posedge axi4_mm_clk) begin
    //     if (!axi4_mm_rst_n) begin
    //         STATE_WRITE_SQ_NUM        <= '0;
    //         STATE_WRITE_SQ_DONE_NUM   <= '0;
    //         STATE_READ_CQ_NUM         <= '0;
    //         STATE_READ_CQ_DONE_NUM    <= '0;
    //         STATE_WAIT_SQDB_NUM       <= '0;
    //         STATE_WAIT_SQDB_DONE_NUM  <= '0;
    //         STATE_WAIT_CQDB_NUM       <= '0;
    //         STATE_WAIT_CQDB_DONE_NUM  <= '0;
    //         STATE_FINISH_NUM          <= '0;

    //         STATE_WRITE_SQ_CNT        <= '0;
    //         STATE_WRITE_SQ_DONE_CNT   <= '0;
    //         STATE_READ_CQ_CNT         <= '0;
    //         STATE_READ_CQ_DONE_CNT    <= '0;
    //         STATE_WAIT_SQDB_CNT       <= '0;
    //         STATE_WAIT_SQDB_DONE_CNT  <= '0;
    //         STATE_WAIT_CQDB_CNT       <= '0;
    //         STATE_WAIT_CQDB_DONE_CNT  <= '0;
    //         STATE_FINISH_CNT          <= '0;
    //     end
    //     else begin
    //         unique case(state)
    //             STATE_WRITE_SQ: begin
    //                 if (next_state != state) begin
    //                     STATE_WRITE_SQ_NUM <= STATE_WRITE_SQ_NUM + 1;
    //                 end
    //                 STATE_WRITE_SQ_CNT <= STATE_WRITE_SQ_CNT + 1;
    //             end
    //             STATE_WRITE_SQ_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_WRITE_SQ_DONE_NUM <= STATE_WRITE_SQ_DONE_NUM + 1;
    //                 end
    //                 STATE_WRITE_SQ_DONE_CNT <= STATE_WRITE_SQ_DONE_CNT + 1;
    //             end
    //             STATE_READ_CQ: begin
    //                 if (next_state != state) begin
    //                     STATE_READ_CQ_NUM <= STATE_READ_CQ_NUM + 1;
    //                 end
    //                 STATE_READ_CQ_CNT <= STATE_READ_CQ_CNT + 1;
    //             end
    //             STATE_READ_CQ_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_READ_CQ_DONE_NUM <= STATE_READ_CQ_DONE_NUM + 1;
    //                 end
    //                 STATE_READ_CQ_DONE_CNT <= STATE_READ_CQ_DONE_CNT + 1;
    //             end
    //             STATE_WAIT_SQDB: begin
    //                 if (next_state != state) begin
    //                     STATE_WAIT_SQDB_NUM <= STATE_WAIT_SQDB_NUM + 1;
    //                 end
    //                 STATE_WAIT_SQDB_CNT <= STATE_WAIT_SQDB_CNT + 1;
    //             end
    //             STATE_WAIT_SQDB_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_WAIT_SQDB_DONE_NUM <= STATE_WAIT_SQDB_DONE_NUM + 1;
    //                 end
    //                 STATE_WAIT_SQDB_DONE_CNT <= STATE_WAIT_SQDB_DONE_CNT + 1;
    //             end
    //             STATE_WAIT_CQDB: begin
    //                 if (next_state != state) begin
    //                     STATE_WAIT_CQDB_NUM <= STATE_WAIT_CQDB_NUM + 1;
    //                 end
    //                 STATE_WAIT_CQDB_CNT <= STATE_WAIT_CQDB_CNT + 1;
    //             end
    //             STATE_WAIT_CQDB_DONE: begin
    //                 if (next_state != state) begin
    //                     STATE_WAIT_CQDB_DONE_NUM <= STATE_WAIT_CQDB_DONE_NUM + 1;
    //                 end
    //                 STATE_WAIT_CQDB_DONE_CNT <= STATE_WAIT_CQDB_DONE_CNT + 1;
    //             end
    //             STATE_FINISH: begin
    //                 if (next_state != state) begin
    //                     STATE_FINISH_NUM <= STATE_FINISH_NUM + 1;
    //                 end
    //                 STATE_FINISH_CNT <= STATE_FINISH_CNT + 1;
    //             end
    //             default: begin

    //             end
    //         endcase
    //     end
    // end


endmodule


// unique case (state)
//     STATE_IDLE: begin

//     end
//     STATE_WRITE_SQ: begin

//     end
//     STATE_WRITE_SQ_DONE: begin

//     end
//     STATE_READ_CQ: begin

//     end
//     STATE_READ_CQ_DONE: begin

//     end
//     STATE_WAIT_SQDB: begin

//     end
//     STATE_WAIT_SQDB_DONE: begin

//     end
//     STATE_WAIT_CQDB: begin

//     end
//     STATE_WAIT_CQDB_DONE: begin

//     end
//     STATE_FINISH: begin

//     end
//     default: begin

//     end
// endcase