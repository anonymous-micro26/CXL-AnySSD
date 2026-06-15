module mc_ctrl_wrapper #(
    parameter RW_CH = 2,
    parameter MC_CH = 2,

    //cafu: [11:6] channel_id, [5:0] used by wrapper
    parameter logic [5:0] channel_id, 
    //cafu arid 
    parameter logic [5:0] cafu_arid_rd_buf  = 6'b1,   

    //cafu awid
    parameter logic [5:0] cafu_awid_wr_buf  = 6'd1,

    //mc: [7:2] channel_id, [1:0] used by wrapper 
    //mc arid 
    parameter logic [1:0] mc_arid_rd_tag    = 2'd0,
    parameter logic [1:0] mc_arid_rd_data   = 2'd1,
    parameter logic [1:0] mc_arid_rd_buf    = 2'd2,

    //mc awid 
    parameter logic [1:0] mc_awid_wr_tag    = 2'd0,
    parameter logic [1:0] mc_awid_wr_data   = 2'd1,
    parameter logic [1:0] mc_awid_wr_buf    = 2'd2
)
(
    input logic axi4_mm_clk,
    input logic axi4_mm_rst_n,

    //from IP
    input ed_mc_axi_if_pkg::t_to_mc_axi4    [MC_CH-1:0] iafu2mc_to_nvme_axi4,
    output ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CH-1:0] mc2iafu_from_nvme_axi4,

    //from csr 
    input logic         i_end_proc,
    input logic         i_update,
    
    input logic [63:0]  i_delay_cnt,

    //to back_end
    output ed_mc_axi_if_pkg::t_to_nvme_axi4   fe_to_nvme_axi4,
    input ed_mc_axi_if_pkg::t_from_nvme_axi4  nvme_to_fe_axi4,

    //to MC
    output ed_mc_axi_if_pkg::t_to_mc_axi4   [1:0] nvme2iafu_to_mc_axi4,
    input ed_mc_axi_if_pkg::t_from_mc_axi4  [1:0] iafu2nvme_from_mc_axi4,

    //to CAFU
    input logic             arready     [RW_CH-1:0],
    output logic [63:0]     araddr      [RW_CH-1:0],
    output logic            arvalid     [RW_CH-1:0],
    output logic [11:0]     arid        [RW_CH-1:0],
    output logic [5:0]      aruser      [RW_CH-1:0],

    input logic             rready,
    input logic             rvalid,
    input logic             rlast,
    input logic [511:0]     rdata,
    input logic [1:0]       rresp,
    input logic [11:0]      rid,

    input logic             wready      [RW_CH-1:0],
    output logic            wvalid      [RW_CH-1:0],
    output logic [511:0]    wdata       [RW_CH-1:0],
    output logic            wlast       [RW_CH-1:0], 
    output logic [(512/8)-1:0] wstrb    [RW_CH-1:0], 

    input logic             awready     [RW_CH-1:0],
    output logic            awvalid     [RW_CH-1:0],
    output logic [11:0]     awid        [RW_CH-1:0],
    output logic [5:0]      awuser      [RW_CH-1:0],
    output logic [63:0]     awaddr      [RW_CH-1:0],
    
    input logic             bvalid,
    input logic [1:0]       bresp,
    input logic             bready,
    input logic [11:0]      bid
);

//from afu_nvme
logic               afu_rd_valid            [MC_CH-1:0];
logic               afu_rd_return_ready     [MC_CH-1:0];
logic               afu_rd_ready            [MC_CH-1:0];
logic               afu_rd_return_valid     [MC_CH-1:0];
logic [63:0]        afu_rd_araddr           [MC_CH-1:0];
logic [511:0]       afu_rd_rdata            [MC_CH-1:0];

logic               afu_wr_valid            [MC_CH-1:0];
logic               afu_wr_return_ready     [MC_CH-1:0];
logic               afu_wr_ready            [MC_CH-1:0];
logic               afu_wr_return_valid     [MC_CH-1:0];
logic [63:0]        afu_wr_awaddr           [MC_CH-1:0];
logic [511:0]       afu_wr_wdata            [MC_CH-1:0];
logic [63:0]        afu_wr_wstrb            [MC_CH-1:0];


//front_end - back_end
logic ssd_rq_valid          ;
logic ssd_rq_ready          ;  
logic ssd_rq_type           ;   
logic [63:0] ssd_rq_addr    ;   
logic [63:0] ssd_rq_hash    ;   
logic ssd_comp_valid        ;
logic ssd_comp_ready        ;


afu_nvme afu_nvme_inst(
    .afu_clk(axi4_mm_clk),
    .afu_rstn(axi4_mm_rst_n),

    //to afu_fifo
    .iafu2mc_to_nvme_axi4   (iafu2mc_to_nvme_axi4),
    .mc2iafu_from_nvme_axi4 (mc2iafu_from_nvme_axi4),

    //to csr
    .i_end_proc             (i_end_proc),
    .i_delay_cnt            (i_delay_cnt),
    
    //to fron_end
    .rd_valid               (afu_rd_valid           ),
    .rd_return_ready        (afu_rd_return_ready    ),
    .rd_ready               (afu_rd_ready           ),
    .rd_return_valid        (afu_rd_return_valid    ),
    .rd_araddr              (afu_rd_araddr          ),
    .rd_rdata               (afu_rd_rdata           ),

    .wr_valid               (afu_wr_valid           ),
    .wr_return_ready        (afu_wr_return_ready    ),
    .wr_ready               (afu_wr_ready           ),
    .wr_return_valid        (afu_wr_return_valid    ),
    .wr_awaddr              (afu_wr_awaddr          ),
    .wr_wdata               (afu_wr_wdata           ),
    .wr_wstrb               (afu_wr_wstrb           )
);

front_end 
#(
    .MC_CH(MC_CH),
    .RW_CH(1),

    .arid_rd_tag    ({channel_id, mc_arid_rd_tag}),
    .arid_rd_data   ({channel_id, mc_arid_rd_data}),
    .awid_wr_tag    ({channel_id, mc_awid_wr_tag}),
    .awid_wr_data   ({channel_id, mc_awid_wr_data}),

    .arid_rd_buf_cafu    ({channel_id, cafu_arid_rd_buf}),
    .awid_wr_buf_cafu    ({channel_id, cafu_awid_wr_buf}),

    .arid_rd_buf_mc    ({channel_id, mc_arid_rd_buf}),
    .awid_wr_buf_mc    ({channel_id, mc_awid_wr_buf})
)
front_end_inst
(
    .axi4_mm_clk            (axi4_mm_clk),
    .axi4_mm_rst_n          (axi4_mm_rst_n),

    //to csr
    .i_end_proc             (i_end_proc),

    //to mc_fifo
    .nvme2iafu_to_mc_axi4   (nvme2iafu_to_mc_axi4),
    .iafu2nvme_from_mc_axi4 (iafu2nvme_from_mc_axi4),

    //to afu_nvme
    .i_rd_valid              (afu_rd_valid       ),
    .i_rd_return_ready       (afu_rd_return_ready),
    .o_rd_ready              (afu_rd_ready       ),
    .o_rd_return_valid       (afu_rd_return_valid),
    .i_araddr                (afu_rd_araddr      ),
    .o_rdata                 (afu_rd_rdata       ),

    .i_wr_valid              (afu_wr_valid       ),
    .i_wr_return_ready       (afu_wr_return_ready),
    .o_wr_ready              (afu_wr_ready       ),
    .o_wr_return_valid       (afu_wr_return_valid),
    .i_awaddr                (afu_wr_awaddr      ),
    .i_wdata                 (afu_wr_wdata       ),
    .i_wstrb                 (afu_wr_wstrb       ),

    //to back_end
    .fe_to_nvme_axi4         (fe_to_nvme_axi4),
    .nvme_to_fe_axi4         (nvme_to_fe_axi4), 

    //to cust_afu
    .arready                 (arready   [0:0]),       
    .araddr                  (araddr    [0:0]),    
    .arvalid                 (arvalid   [0:0]),      
    .arid                    (arid      [0:0]),      
    .aruser                  (aruser    [0:0]),    
    
    .rready                  (rready),
    .rvalid                  (rvalid),
    .rlast                   (rlast ),
    .rdata                   (rdata ),
    .rresp                   (rresp ),
    .rid                     (rid),
    
    .wready                  (wready    [0:0]),    
    .wvalid                  (wvalid    [0:0]),    
    .wdata                   (wdata     [0:0]),     
    .wlast                   (wlast     [0:0]),     
    .wstrb                   (wstrb     [0:0]),     
    
    .awready                 (awready   [0:0]),       
    .awvalid                 (awvalid   [0:0]),       
    .awid                    (awid      [0:0]),      
    .awuser                  (awuser    [0:0]),    
    .awaddr                  (awaddr    [0:0]),    
    
    .bvalid                  (bvalid),
    .bresp                   (bresp),
    .bready                  (bready),
    .bid                     (bid)
);    

//peroformance counter
(* preserve_for_debug *) logic [7:0] num_ar_handshake_0;
(* preserve_for_debug *) logic [7:0] num_aw_handshake_0;
(* preserve_for_debug *) logic [7:0] num_r_handshake_0;
(* preserve_for_debug *) logic [7:0] num_b_handshake_0;

(* preserve_for_debug *) logic [7:0] num_ar_handshake_1;
(* preserve_for_debug *) logic [7:0] num_aw_handshake_1;
(* preserve_for_debug *) logic [7:0] num_r_handshake_1;
(* preserve_for_debug *) logic [7:0] num_b_handshake_1;

// (* preserve_for_debug *) logic [63:0] same_time_happe_0;
// (* preserve_for_debug *) logic [63:0] same_time_happe_1;

always_ff @(posedge axi4_mm_clk) begin
    if (!axi4_mm_rst_n) begin
        num_ar_handshake_0      <=  '0;
        num_aw_handshake_0      <=  '0;
        num_r_handshake_0       <=  '0;
        num_b_handshake_0        <= '0;

        num_ar_handshake_1      <=  '0;
        num_aw_handshake_1      <=  '0;
        num_r_handshake_1       <=  '0;
        num_b_handshake_1        <= '0;
    end
    else begin
        if (nvme2iafu_to_mc_axi4[0].arvalid && iafu2nvme_from_mc_axi4[0].arready) begin
            if (nvme2iafu_to_mc_axi4[0].arid[7:2] == channel_id) begin
                num_ar_handshake_0 <= num_ar_handshake_0 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[1].arvalid && iafu2nvme_from_mc_axi4[1].arready) begin
            if (nvme2iafu_to_mc_axi4[1].arid[7:2] == channel_id) begin
                num_ar_handshake_1 <= num_ar_handshake_1 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[0].awvalid && iafu2nvme_from_mc_axi4[0].awready) begin
            if (nvme2iafu_to_mc_axi4[0].awid[7:2] == channel_id) begin
                num_aw_handshake_0 <= num_aw_handshake_0 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[1].awvalid && iafu2nvme_from_mc_axi4[1].awready) begin
            if (nvme2iafu_to_mc_axi4[1].awid[7:2] == channel_id) begin
                num_aw_handshake_1 <= num_aw_handshake_1 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[0].rready && iafu2nvme_from_mc_axi4[0].rvalid) begin
            if (iafu2nvme_from_mc_axi4[0].rid[7:2] == channel_id) begin
                num_r_handshake_0 <= num_r_handshake_0 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[1].rready && iafu2nvme_from_mc_axi4[1].rvalid) begin
            if (iafu2nvme_from_mc_axi4[1].rid[7:2] == channel_id) begin
                num_r_handshake_1 <= num_r_handshake_1 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[0].bready && iafu2nvme_from_mc_axi4[0].bvalid) begin
            if (iafu2nvme_from_mc_axi4[0].bid[7:2] == channel_id) begin
                num_b_handshake_0 <= num_b_handshake_0 + 8'd1;
            end
        end

        if (nvme2iafu_to_mc_axi4[1].bready && iafu2nvme_from_mc_axi4[1].bvalid) begin
            if (iafu2nvme_from_mc_axi4[1].bid[7:2] == channel_id) begin
                num_b_handshake_1 <= num_b_handshake_1 + 8'd1;
            end
        end
    end
end


endmodule