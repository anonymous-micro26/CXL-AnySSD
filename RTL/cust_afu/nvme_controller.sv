/*
Version: 1.0.1
Modified: 2/21/25
Purpose: control CXL.cache read/write
2/21/25: add Q_CH paramter
*/
module nvme_controller 
#(
    parameter MC_CH = 2, //number of memory channel (fiexed)
    parameter RW_CH = 4, //number of read/write channel to CAFU
    parameter Q_CH = 2  //number of front_inst, partition addr
)    
(
    input logic axi4_mm_clk,
    input logic axi4_mm_rst_n,

    //from csr    
    input logic [63:0]  i_sq_addr   [63:0],   //submission queue
    input logic [63:0]  i_cq_addr   [63:0],   //completion queue
    input logic [63:0]  i_sq_tail   [63:0],
    input logic [63:0]  i_cq_head   [63:0],
    input logic [63:0]  i_host_buf_addr [63:0],


    input logic         i_update,
    input logic         i_end_proc,

    //to mc_top
    output ed_mc_axi_if_pkg::t_to_mc_axi4 [1:0] nvme2iafu_to_mc_axi4,
    input ed_mc_axi_if_pkg::t_from_mc_axi4 [1:0] iafu2nvme_from_mc_axi4,

    //from afu_top
    input ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CH-1:0] iafu2mc_to_nvme_axi4,
    output ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CH-1:0] mc2iafu_from_nvme_axi4,

    //to PIO
    output logic            pio_sqdb_valid,
    output logic [63:0]     pio_sqdb_tail,
    input logic             pio_sqdb_ready,

    output logic            pio_cqdb_valid,
    output logic [63:0]     pio_cqdb_head,
    input logic             pio_cqdb_ready,

    //to CAFU
    input logic rready,
    input logic rvalid,
    input logic rlast,
    input logic [511:0] rdata,
    input logic [1:0] rresp,
    input logic [11:0] rid,

    input logic arready                 [RW_CH-1:0],
    output logic [63:0] araddr          [RW_CH-1:0],
    output logic arvalid                [RW_CH-1:0],
    output logic [11:0] arid            [RW_CH-1:0],
    output logic [5:0] aruser           [RW_CH-1:0],

    input logic wready                  [RW_CH-1:0],
    output logic wvalid                 [RW_CH-1:0],
    output logic [511:0] wdata          [RW_CH-1:0],
    output logic wlast                  [RW_CH-1:0], 
    output logic [(512/8)-1:0] wstrb    [RW_CH-1:0], 

    input logic awready                 [RW_CH-1:0],
    output logic awvalid                [RW_CH-1:0],
    output logic [11:0] awid            [RW_CH-1:0],
    output logic [5:0] awuser           [RW_CH-1:0],
    output logic [63:0] awaddr          [RW_CH-1:0],
    
    input logic bvalid,
    input logic [1:0] bresp,
    input logic bready,
    input logic [11:0] bid
);

// //from csr
// logic [63:0]    i_host_buf_addr     [Q_CH-1:0];
// logic [63:0]    i_sq_addr           [Q_CH-1:0];
// logic [63:0]    i_cq_addr           [Q_CH-1:0];
// logic [63:0]    i_sq_tail           [Q_CH-1:0];
// logic [63:0]    i_cq_head           [Q_CH-1:0];

// assign i_host_buf_addr[0]   = i_host_buf_addr_0;
// assign i_sq_addr[0]         = i_sq_addr_0;
// assign i_cq_addr[0]         = i_cq_addr_0;
// assign i_sq_tail[0]         = i_sq_tail_0;
// assign i_cq_head[0]         = i_cq_head_0;

// assign i_host_buf_addr[1]   = i_host_buf_addr_1;
// assign i_sq_addr[1]         = i_sq_addr_1;
// assign i_cq_addr[1]         = i_cq_addr_1;
// assign i_sq_tail[1]         = i_sq_tail_1;
// assign i_cq_head[1]         = i_cq_head_1;


//from pio_fifo
logic               sqdb_valid_ch     [Q_CH-1:0];
logic               sqdb_ready_ch     [Q_CH-1:0];
logic [63:0]        sqdb_tail_ch      [Q_CH-1:0];

logic               cqdb_valid_ch     [Q_CH-1:0];
logic               cqdb_ready_ch     [Q_CH-1:0];
logic [63:0]        cqdb_head_ch      [Q_CH-1:0];

//to mc_fifo
ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CH-1:0] mc2iafu_from_nvme_axi4_ch [Q_CH-1:0];
ed_mc_axi_if_pkg::t_to_mc_axi4  [MC_CH-1:0] iafu2mc_to_nvme_axi4_ch [Q_CH-1:0];

//connect to mc_top
ed_mc_axi_if_pkg::t_to_mc_axi4 [1:0] nvme2iafu_to_mc_axi4_ch [Q_CH-1:0];
ed_mc_axi_if_pkg::t_from_mc_axi4 [1:0] iafu2nvme_from_mc_axi4_ch [Q_CH-1:0];

//connect nvme_admin
ed_mc_axi_if_pkg::t_to_nvme_axi4    [Q_CH-1:0] fe_to_nvme_axi4;
ed_mc_axi_if_pkg::t_from_nvme_axi4  [Q_CH-1:0] nvme_to_fe_axi4;

ed_mc_axi_if_pkg::t_from_nvme_axi4    [Q_CH-1:0] be_to_nvme_axi4;
ed_mc_axi_if_pkg::t_to_nvme_axi4  [Q_CH-1:0] nvme_to_be_axi4;


logic [63:0] i_delay_cnt = '0;
/*-----------------------
Instances 
-----------------------*/
//between wrapper and afu_top
afu_fifo #(.MC_CH(MC_CH), .DQ_CH(Q_CH)) afu_fifo_inst(
    .axi4_mm_clk(axi4_mm_clk),
    .axi4_mm_rst_n(axi4_mm_rst_n),

    //to wrapper
    .mc2iafu_from_nvme_axi4_ch(mc2iafu_from_nvme_axi4_ch),
    .iafu2mc_to_nvme_axi4_ch(iafu2mc_to_nvme_axi4_ch),

    //to mc_top
    .mc2iafu_from_nvme_axi4(mc2iafu_from_nvme_axi4),
    .iafu2mc_to_nvme_axi4(iafu2mc_to_nvme_axi4)  //only use rready, bready
);


//between mc_top and wrapper

mc_fifo #(
    .CH(Q_CH)
) 
mc_fifo_inst
(
    .axi4_mm_clk(axi4_mm_clk),
    .axi4_mm_rst_n(axi4_mm_rst_n),

    .nvme2iafu_to_mc_axi4_ch(nvme2iafu_to_mc_axi4_ch),
    .iafu2nvme_from_mc_axi4_ch(iafu2nvme_from_mc_axi4_ch),

    .nvme2iafu_to_mc_axi4(nvme2iafu_to_mc_axi4),
    .iafu2nvme_from_mc_axi4(iafu2nvme_from_mc_axi4)
);

//between wrapper and pio
pio_fifo #(
    .DQ_CH(Q_CH)
)
pio_fifo_inst(
    .axi4_mm_clk(axi4_mm_clk),
    .axi4_mm_rst_n(axi4_mm_rst_n),

    .sqdb_valid   (pio_sqdb_valid),
    .sqdb_ready   (pio_sqdb_ready),
    .sqdb_tail    (pio_sqdb_tail ),

    .cqdb_valid   (pio_cqdb_valid ),
    .cqdb_ready   (pio_cqdb_ready ),
    .cqdb_head    (pio_cqdb_head  ),

    .sqdb_valid_ch (sqdb_valid_ch),
    .sqdb_ready_ch (sqdb_ready_ch),
    .sqdb_tail_ch  (sqdb_tail_ch),

    .cqdb_valid_ch (cqdb_valid_ch),
    .cqdb_ready_ch (cqdb_ready_ch),
    .cqdb_head_ch  (cqdb_head_ch)
);

nvme_admin #(
    .FE_CH(Q_CH), //number of front_end channel (fixed)
    .BE_CH(Q_CH) //number of back_end channel (fixed)
)
nvme_admin_inst (
    .clk(axi4_mm_clk),
    .rst_n(axi4_mm_rst_n),

    .fe_to_nvme_axi4(fe_to_nvme_axi4),
    .nvme_to_fe_axi4(nvme_to_fe_axi4),
    
    .be_to_nvme_axi4(be_to_nvme_axi4),
    .nvme_to_be_axi4(nvme_to_be_axi4)
);

genvar i;
generate
for (i=0; i<Q_CH; i++) begin
        mc_ctrl_wrapper #(
            .RW_CH(1),
            .MC_CH(2),

            .channel_id(i),
            
            .cafu_arid_rd_buf   (1),

            .cafu_awid_wr_buf   (1),

            .mc_arid_rd_tag     (0),
            .mc_arid_rd_data    (1),
            .mc_arid_rd_buf     (2),

            .mc_awid_wr_tag     (0),
            .mc_awid_wr_data    (1),
            .mc_awid_wr_buf     (2)
        )
        mc_ctrl_wrapper_inst(
            .axi4_mm_clk(axi4_mm_clk),
            .axi4_mm_rst_n(axi4_mm_rst_n),

            //from IP
            .iafu2mc_to_nvme_axi4(iafu2mc_to_nvme_axi4_ch[i]),
            .mc2iafu_from_nvme_axi4(mc2iafu_from_nvme_axi4_ch[i]),

            //from csr
            .i_end_proc             (i_end_proc   ),
            .i_update               (i_update     ),

            .i_delay_cnt            (i_delay_cnt),

            //to back_end
            .fe_to_nvme_axi4        (fe_to_nvme_axi4[i]),
            .nvme_to_fe_axi4        (nvme_to_fe_axi4[i]),

            //to mc
            .nvme2iafu_to_mc_axi4   (nvme2iafu_to_mc_axi4_ch[i]),
            .iafu2nvme_from_mc_axi4 (iafu2nvme_from_mc_axi4_ch[i]),

            //to cafu
            .arready                 (arready       [2*i+1:2*i+1]),       
            .araddr                  (araddr        [2*i+1:2*i+1]),    
            .arvalid                 (arvalid       [2*i+1:2*i+1]),      
            .arid                    (arid          [2*i+1:2*i+1]),      
            .aruser                  (aruser        [2*i+1:2*i+1]),  
            
            .rready                  (rready),
            .rvalid                  (rvalid),
            .rlast                   (rlast ),
            .rdata                   (rdata ),
            .rresp                   (rresp ),
            .rid                     (rid),
            
            .wready                  (wready        [2*i+1:2*i+1]),    
            .wvalid                  (wvalid        [2*i+1:2*i+1]),    
            .wdata                   (wdata         [2*i+1:2*i+1]),     
            .wlast                   (wlast         [2*i+1:2*i+1]),     
            .wstrb                   (wstrb         [2*i+1:2*i+1]),     
            
            .awready                 (awready       [2*i+1:2*i+1]),       
            .awvalid                 (awvalid       [2*i+1:2*i+1]),       
            .awid                    (awid          [2*i+1:2*i+1]),      
            .awuser                  (awuser        [2*i+1:2*i+1]),    
            .awaddr                  (awaddr        [2*i+1:2*i+1]),    
            
            .bvalid                  (bvalid),
            .bresp                   (bresp),
            .bready                  (bready),
            .bid                     (bid)
        );

        nvme_ctrl_wrapper #(
            .RW_CH(1),
            .MC_CH(2),

            .channel_id(i),
            
            .cafu_arid_rd_cq    (0),

            .cafu_awid_wr_sq    (0)
        )
        nvme_ctrl_wrapper_inst(
            .axi4_mm_clk(axi4_mm_clk),
            .axi4_mm_rst_n(axi4_mm_rst_n),

            //from csr
            .i_end_proc             (i_end_proc   ),
            .i_update               (i_update     ),
            .i_host_buf_addr        (i_host_buf_addr[i]),
            .i_sq_addr              (i_sq_addr[i] ), 
            .i_cq_addr              (i_cq_addr[i] ), 
            .i_sq_tail              (i_sq_tail[i] ),
            .i_cq_head              (i_cq_head[i] ),
            
            .i_delay_cnt            (i_delay_cnt),

            //to front_end
            .nvme_to_be_axi4       (nvme_to_be_axi4[i]),
            .be_to_nvme_axi4       (be_to_nvme_axi4[i]),

            //to cafu
            .arready                 (arready       [2*i:2*i]),       
            .araddr                  (araddr        [2*i:2*i]),    
            .arvalid                 (arvalid       [2*i:2*i]),      
            .arid                    (arid          [2*i:2*i]),      
            .aruser                  (aruser        [2*i:2*i]),    
            
            .rready                  (rready),
            .rvalid                  (rvalid),
            .rlast                   (rlast ),
            .rdata                   (rdata ),
            .rresp                   (rresp ),
            .rid                     (rid),
            
            .wready                  (wready        [2*i:2*i]),    
            .wvalid                  (wvalid        [2*i:2*i]),    
            .wdata                   (wdata         [2*i:2*i]),     
            .wlast                   (wlast         [2*i:2*i]),     
            .wstrb                   (wstrb         [2*i:2*i]),     
            
            .awready                 (awready       [2*i:2*i]),       
            .awvalid                 (awvalid       [2*i:2*i]),       
            .awid                    (awid          [2*i:2*i]),      
            .awuser                  (awuser        [2*i:2*i]),    
            .awaddr                  (awaddr        [2*i:2*i]),    
            
            .bvalid                  (bvalid),
            .bresp                   (bresp),
            .bready                  (bready),
            .bid                     (bid),

            //to pio
            .pio_sqdb_valid         (sqdb_valid_ch  [i]),
            .pio_sqdb_tail          (sqdb_tail_ch   [i]),
            .pio_sqdb_ready         (sqdb_ready_ch  [i]),

            .pio_cqdb_valid         (cqdb_valid_ch  [i]),
            .pio_cqdb_head          (cqdb_head_ch   [i]),
            .pio_cqdb_ready         (cqdb_ready_ch  [i])
        );
    end
endgenerate

/*---------------------------------
Performance Counter
-----------------------------------*/
(* preserve_for_debug *) logic [63:0] num_ar_handshake_0;
(* preserve_for_debug *) logic [63:0] num_aw_handshake_0;
(* preserve_for_debug *) logic [63:0] num_r_handshake_0;
(* preserve_for_debug *) logic [63:0] num_b_handshake_0;

(* preserve_for_debug *) logic [63:0] num_ar_handshake_1;
(* preserve_for_debug *) logic [63:0] num_aw_handshake_1;
(* preserve_for_debug *) logic [63:0] num_r_handshake_1;
(* preserve_for_debug *) logic [63:0] num_b_handshake_1;

// (* preserve_for_debug *) logic [63:0] same_time_happe_0;
// (* preserve_for_debug *) logic [63:0] same_time_happe_1;

always_ff @(posedge axi4_mm_clk) begin
    if (!axi4_mm_rst_n) begin
        num_ar_handshake_0      <=  64'd0;
        num_aw_handshake_0      <=  64'd0;
        num_r_handshake_0       <=  64'd0;
        num_b_handshake_0        <=  64'd0;

        num_ar_handshake_1      <=  64'd0;
        num_aw_handshake_1      <=  64'd0;
        num_r_handshake_1       <=  64'd0;
        num_b_handshake_1        <=  64'd0;

        // same_time_happe_0       <= 64'd0;
        // same_time_happe_1       <= 64'd0;
    end
    else begin
        if (nvme2iafu_to_mc_axi4[0].arvalid && iafu2nvme_from_mc_axi4[0].arready) begin
            num_ar_handshake_0 <= num_ar_handshake_0 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[1].arvalid && iafu2nvme_from_mc_axi4[1].arready) begin
            num_ar_handshake_1 <= num_ar_handshake_1 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[0].awvalid && iafu2nvme_from_mc_axi4[0].awready) begin
            num_aw_handshake_0 <= num_aw_handshake_0 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[1].awvalid && iafu2nvme_from_mc_axi4[1].awready) begin
            num_aw_handshake_1 <= num_aw_handshake_1 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[0].rready && iafu2nvme_from_mc_axi4[0].rvalid) begin
            num_r_handshake_0 <= num_r_handshake_0 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[1].rready && iafu2nvme_from_mc_axi4[1].rvalid) begin
            num_r_handshake_1 <= num_r_handshake_1 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[0].bready && iafu2nvme_from_mc_axi4[0].bvalid) begin
            num_b_handshake_0 <= num_b_handshake_0 + 64'd1;
        end

        if (nvme2iafu_to_mc_axi4[1].bready && iafu2nvme_from_mc_axi4[1].bvalid) begin
            num_b_handshake_1 <= num_b_handshake_1 + 64'd1;
        end

        // if ((nvme2iafu_to_mc_axi4[0].arvalid && iafu2nvme_from_mc_axi4[0].arready) && (nvme2iafu_to_mc_axi4[0].awvalid && iafu2nvme_from_mc_axi4[0].awready)) begin
        //     same_time_happe_0 <= same_time_happe_0 + 64'd1;
        // end

        // if ((nvme2iafu_to_mc_axi4[1].arvalid && iafu2nvme_from_mc_axi4[1].arready) && (nvme2iafu_to_mc_axi4[1].awvalid && iafu2nvme_from_mc_axi4[1].awready)) begin
        //     same_time_happe_1 <= same_time_happe_1 + 64'd1;
        // end
    end
end



endmodule