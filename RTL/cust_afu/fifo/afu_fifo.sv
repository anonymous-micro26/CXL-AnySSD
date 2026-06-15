module afu_fifo 
import ed_mc_axi_if_pkg::*;
#(  parameter MC_CH = 2,
    parameter DQ_CH = 2
)
(
    input logic axi4_mm_clk,
    input logic axi4_mm_rst_n,

    //from afu_nvme
    input ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CH-1:0] mc2iafu_from_nvme_axi4_ch [DQ_CH-1:0],
    output ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CH-1:0] iafu2mc_to_nvme_axi4_ch [DQ_CH-1:0],

    //to afu_top
    output ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CH-1:0] mc2iafu_from_nvme_axi4,
    input ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CH-1:0] iafu2mc_to_nvme_axi4
);

genvar i;
genvar z;
generate
    for (i=0; i<MC_CH; i=i+1) begin
        logic [519:0] rfifo_data;
        logic rfifo_wrreq   ;
        logic rfifo_rdreq   ;
        logic rfifo_full    ;
        logic rfifo_empty   ;

        logic [7:0] wfifo_data;
        logic wfifo_wrreq   ;
        logic wfifo_rdreq   ;
        logic wfifo_full    ;
        logic wfifo_empty   ;

        enum logic [1:0] {
            STATE_IDLE,
            STATE_RUN
        } r_state, r_next_state, w_state, w_next_state, r_state_1, r_next_state_1, w_state_1, w_next_state_1;

        //to wrapper
        ed_mc_axi_if_pkg::t_from_mc_axi4 mc2iafu_from_nvme_axi4_ch_i [DQ_CH-1:0]; 
        ed_mc_axi_if_pkg::t_to_mc_axi4 iafu2mc_to_nvme_axi4_ch_i [DQ_CH-1:0]; 

        //to IP
        ed_mc_axi_if_pkg::t_from_mc_axi4 mc2iafu_from_nvme_axi4_i;
        ed_mc_axi_if_pkg::t_to_mc_axi4 iafu2mc_to_nvme_axi4_i;

        assign mc2iafu_from_nvme_axi4[i] = mc2iafu_from_nvme_axi4_i;
        assign iafu2mc_to_nvme_axi4_i = iafu2mc_to_nvme_axi4[i];

        //TODO
        for (z = 0; z < DQ_CH; z++) begin : gen_block
            assign iafu2mc_to_nvme_axi4_ch[z][i] = iafu2mc_to_nvme_axi4_ch_i[z];
        end

        afu_rfifo r_fifo_inst(
            .data   (rfifo_data     ),
            .wrreq  (rfifo_wrreq    ),
            .rdreq  (rfifo_rdreq    ),
            .clock  (axi4_mm_clk),
            .aclr   (1'b0),
            .q      ({mc2iafu_from_nvme_axi4_i.rdata, mc2iafu_from_nvme_axi4_i.rid}),
            .usedw  (),
            .full   (rfifo_full     ),
            .empty  (rfifo_empty    )
        );

        afu_wfifo w_fifo_inst(
            .data   (wfifo_data     ),
            .wrreq  (wfifo_wrreq    ),
            .rdreq  (wfifo_rdreq    ),
            .clock  (axi4_mm_clk),
            .aclr   (1'b0),
            .q      (mc2iafu_from_nvme_axi4_i.bid),
            .usedw  (),
            .full   (wfifo_full     ),
            .empty  (wfifo_empty    )
        );
        
        //READ FIFO
        always_ff @(posedge axi4_mm_clk) begin
            if (!axi4_mm_rst_n) begin
                r_state_1 <= STATE_IDLE;
                rfifo_data <= '0;
            end
            else begin
                r_state_1 <= r_next_state_1;
                unique case(r_state_1)
                    STATE_IDLE: begin
                        if (!rfifo_full) begin
                            for (int j=0; j<DQ_CH; j++) begin
                                if (mc2iafu_from_nvme_axi4_ch_i[j].rvalid) begin
                                    rfifo_data <= {mc2iafu_from_nvme_axi4_ch_i[j].rdata, mc2iafu_from_nvme_axi4_ch_i[j].rid};
                                    break;
                                end
                            end
                        end
                    end
                    STATE_RUN: begin

                    end
                    default: begin
                    
                    end
                endcase
            end
        end

        always_ff @(posedge axi4_mm_clk) begin
            if (!axi4_mm_rst_n) begin
                r_state <= STATE_IDLE;
            end
            else begin
                r_state <= r_next_state;
            end
        end

        //WRITE FIFO
        always_ff @(posedge axi4_mm_clk) begin
            if (!axi4_mm_rst_n) begin
                w_state_1 <= STATE_IDLE;
                wfifo_data <= '0;
            end
            else begin
                w_state_1 <= w_next_state_1;
                unique case(w_state_1)
                    STATE_IDLE: begin
                        if (!wfifo_full) begin
                            for (int j=0; j<DQ_CH; j++) begin
                                if (mc2iafu_from_nvme_axi4_ch_i[j].bvalid) begin
                                    wfifo_data <= {mc2iafu_from_nvme_axi4_ch_i[j].bid};
                                    break;
                                end
                            end
                        end
                    end
                    STATE_RUN: begin

                    end
                    default: begin
                    
                    end
                endcase
            end
        end

        always_ff @(posedge axi4_mm_clk) begin
            if (!axi4_mm_rst_n) begin
                w_state <= STATE_IDLE;
            end
            else begin
                w_state <= w_next_state;
            end
        end

/*---------------------------------------------
Combination logic 
-------------------------------------------------*/
        always_comb begin
            //---------------------------------------------
            rfifo_wrreq  = 1'b0;
            unique case(r_state_1)
                STATE_IDLE: begin

                end
                STATE_RUN: begin
                    rfifo_wrreq  = 1'b1;
                end
                default: begin
                
                end
            endcase

            //---------------------------------------------
            rfifo_rdreq = 1'b0;
            mc2iafu_from_nvme_axi4_i.rvalid = 1'b0;
            unique case(r_state) 
                STATE_IDLE: begin
                    if (!rfifo_empty) begin
                        rfifo_rdreq = 1'b1;
                    end
                end

                STATE_RUN: begin
                    mc2iafu_from_nvme_axi4_i.rvalid = 1'b1;
                end
                default: begin

                end
            endcase

            //---------------------------------------------
            wfifo_wrreq  = 1'b0;
            unique case(w_state_1)
                STATE_IDLE: begin
    
                end
                STATE_RUN: begin
                    wfifo_wrreq  = 1'b1;
                end
                default: begin
                
                end
            endcase

            //---------------------------------------------
            wfifo_rdreq = 1'b0;
            mc2iafu_from_nvme_axi4_i.bvalid = 1'b0;
            unique case(w_state) 
                STATE_IDLE: begin
                    if (!wfifo_empty) begin
                        wfifo_rdreq = 1'b1;
                    end
                end

                STATE_RUN: begin
                    mc2iafu_from_nvme_axi4_i.bvalid = 1'b1;
                end
                default: begin

                end
            endcase

            //----------------------------------------------
            for (int j=0; j<DQ_CH; j++) begin
                mc2iafu_from_nvme_axi4_ch_i[j] = mc2iafu_from_nvme_axi4_ch[j][i];
            end

            for (int j=0; j<DQ_CH; j++) begin
                iafu2mc_to_nvme_axi4_ch_i[j].rready = 1'b0;
                iafu2mc_to_nvme_axi4_ch_i[j].bready = 1'b0;
            end

            if (r_state_1 == STATE_IDLE) begin
                if (!rfifo_full) begin
                    for (int j=0; j<DQ_CH; j++) begin
                        if (mc2iafu_from_nvme_axi4_ch_i[j].rvalid) begin
                            iafu2mc_to_nvme_axi4_ch_i[j].rready = 1'b1;
                            break;
                        end     
                    end
                end
            end
            
            if (w_state_1 == STATE_IDLE) begin
                if (!wfifo_full) begin
                    for (int j=0; j<DQ_CH; j++) begin
                        if (mc2iafu_from_nvme_axi4_ch_i[j].bvalid) begin
                            iafu2mc_to_nvme_axi4_ch_i[j].bready = 1'b1;
                            break;
                        end     
                    end
                end
            end


            //fifo2ch AR channel 
            for (int j=0; j<DQ_CH; j++) begin
                iafu2mc_to_nvme_axi4_ch_i[j].arid      = iafu2mc_to_nvme_axi4_i.arid;
                iafu2mc_to_nvme_axi4_ch_i[j].araddr    = iafu2mc_to_nvme_axi4_i.araddr;
                iafu2mc_to_nvme_axi4_ch_i[j].arlen     = iafu2mc_to_nvme_axi4_i.arlen;
                iafu2mc_to_nvme_axi4_ch_i[j].arsize    = iafu2mc_to_nvme_axi4_i.arsize;
                iafu2mc_to_nvme_axi4_ch_i[j].arburst   = iafu2mc_to_nvme_axi4_i.arburst;
                iafu2mc_to_nvme_axi4_ch_i[j].arprot    = iafu2mc_to_nvme_axi4_i.arprot;
                iafu2mc_to_nvme_axi4_ch_i[j].arqos     = iafu2mc_to_nvme_axi4_i.arqos;
                iafu2mc_to_nvme_axi4_ch_i[j].arvalid   = 1'b0;
                iafu2mc_to_nvme_axi4_ch_i[j].arcache   = iafu2mc_to_nvme_axi4_i.arcache;
                iafu2mc_to_nvme_axi4_ch_i[j].arlock    = iafu2mc_to_nvme_axi4_i.arlock;
                iafu2mc_to_nvme_axi4_ch_i[j].arregion  = iafu2mc_to_nvme_axi4_i.arregion;
                iafu2mc_to_nvme_axi4_ch_i[j].aruser    = iafu2mc_to_nvme_axi4_i.aruser; 
            end

            // unique case(iafu2mc_to_nvme_axi4_i.araddr[11:9])
            //     3'b00: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[0].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[0].arready;
            //     end
            //     3'b01: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[1].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[1].arready;
            //     end
            //     3'b10: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[2].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[2].arready;
            //     end
            //     3'b11: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[3].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[3].arready;
            //     end
            //     3'b100: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[4].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[4].arready;
            //     end
            //     3'b101: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[5].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[5].arready;
            //     end
            //     3'b110: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[6].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[6].arready;
            //     end
            //     3'b111: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[7].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            //         mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[7].arready;
            //     end
            //     default: begin

            //     end
            // endcase
            iafu2mc_to_nvme_axi4_ch_i[0].arvalid    = iafu2mc_to_nvme_axi4_i.arvalid;
            mc2iafu_from_nvme_axi4_i.arready        = mc2iafu_from_nvme_axi4_ch_i[0].arready;
        

            //fifo2ch AW channel
            for (int j=0; j<DQ_CH; j++) begin
                iafu2mc_to_nvme_axi4_ch_i[j].awid      = iafu2mc_to_nvme_axi4_i.awid;
                iafu2mc_to_nvme_axi4_ch_i[j].awaddr    = iafu2mc_to_nvme_axi4_i.awaddr;
                iafu2mc_to_nvme_axi4_ch_i[j].awlen     = iafu2mc_to_nvme_axi4_i.awlen;
                iafu2mc_to_nvme_axi4_ch_i[j].awsize    = iafu2mc_to_nvme_axi4_i.awsize;
                iafu2mc_to_nvme_axi4_ch_i[j].awburst   = iafu2mc_to_nvme_axi4_i.awburst;
                iafu2mc_to_nvme_axi4_ch_i[j].awprot    = iafu2mc_to_nvme_axi4_i.awprot;
                iafu2mc_to_nvme_axi4_ch_i[j].awqos     = iafu2mc_to_nvme_axi4_i.awqos;
                iafu2mc_to_nvme_axi4_ch_i[j].awvalid   = 1'b0;
                iafu2mc_to_nvme_axi4_ch_i[j].awcache   = iafu2mc_to_nvme_axi4_i.awcache;
                iafu2mc_to_nvme_axi4_ch_i[j].awlock    = iafu2mc_to_nvme_axi4_i.awlock;
                iafu2mc_to_nvme_axi4_ch_i[j].awregion  = iafu2mc_to_nvme_axi4_i.awregion;
                iafu2mc_to_nvme_axi4_ch_i[j].awuser    = iafu2mc_to_nvme_axi4_i.awuser;
            end

            // unique case(iafu2mc_to_nvme_axi4_i.awaddr[11:9])
            //     3'b00: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[0].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[0].awready;
            //     end
            //     3'b01: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[1].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[1].awready;
            //     end
            //     3'b10: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[2].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[2].awready;
            //     end
            //     3'b11: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[3].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[3].awready;
            //     end
            //     3'b100: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[4].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[4].awready;
            //     end
            //     3'b101: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[5].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[5].awready;
            //     end
            //     3'b110: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[6].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[6].awready;
            //     end
            //     3'b111: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[7].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            //         mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[7].awready;
            //     end
            //     default: begin

            //     end
            // endcase
            iafu2mc_to_nvme_axi4_ch_i[0].awvalid    = iafu2mc_to_nvme_axi4_i.awvalid;
            mc2iafu_from_nvme_axi4_i.awready        = mc2iafu_from_nvme_axi4_ch_i[0].awready;

            //fifo2ch W channel
            for (int j=0; j<DQ_CH; j++) begin
                iafu2mc_to_nvme_axi4_ch_i[j].wdata     = iafu2mc_to_nvme_axi4_i.wdata;
                iafu2mc_to_nvme_axi4_ch_i[j].wstrb     = iafu2mc_to_nvme_axi4_i.wstrb;
                iafu2mc_to_nvme_axi4_ch_i[j].wlast     = iafu2mc_to_nvme_axi4_i.wlast;
                iafu2mc_to_nvme_axi4_ch_i[j].wvalid    = 1'b0;
                iafu2mc_to_nvme_axi4_ch_i[j].wuser     = iafu2mc_to_nvme_axi4_i.wuser;
            end

            // unique case(iafu2mc_to_nvme_axi4_i.awaddr[11:9])
            //     3'b00: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[0].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[0].wready;
            //     end
            //     3'b01: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[1].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[1].wready;
            //     end
            //     3'b10: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[2].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[2].wready;
            //     end
            //     3'b11: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[3].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[3].wready;
            //     end
            //     3'b100: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[4].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[4].wready;
            //     end
            //     3'b101: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[5].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[5].wready;
            //     end
            //     3'b110: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[6].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[6].wready;
            //     end
            //     3'b111: begin 
            //         iafu2mc_to_nvme_axi4_ch_i[7].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            //         mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[7].wready;
            //     end
            //     default: begin

            //     end
            // endcase
            iafu2mc_to_nvme_axi4_ch_i[0].wvalid  = iafu2mc_to_nvme_axi4_i.wvalid;
            mc2iafu_from_nvme_axi4_i.wready         = mc2iafu_from_nvme_axi4_ch_i[0].wready;


            //fifo2ip R channel
            // mc2iafu_from_nvme_axi4_i.rdata   = rfifo[rfifo_r_ptr[3:0]][519:8];
            // mc2iafu_from_nvme_axi4_i.rid     = rfifo[rfifo_r_ptr[3:0]][7:0];
            mc2iafu_from_nvme_axi4_i.rlast   = 1'b1;
            mc2iafu_from_nvme_axi4_i.ruser   = 1'b0;
            mc2iafu_from_nvme_axi4_i.rresp   = cafu_common_pkg::eresp_CAFU_OKAY;
 
            //fifo2ip B channel
            // mc2iafu_from_nvme_axi4_i.bid     = wfifo[wfifo_r_ptr[3:0]][7:0];
            mc2iafu_from_nvme_axi4_i.buser   = 1'b0;
            mc2iafu_from_nvme_axi4_i.bresp   = cafu_common_pkg::eresp_CAFU_OKAY;


        /*---------------------------------------
        State Machine
        ---------------------------------------*/
            r_next_state_1 = STATE_IDLE;
            unique case(r_state_1)
                STATE_IDLE: begin
                    if (!rfifo_full) begin
                        for (int j=0; j<DQ_CH; j++) begin
                            if (mc2iafu_from_nvme_axi4_ch_i[j].rvalid) begin
                                r_next_state_1 = STATE_RUN;
                                break;
                            end
                        end
                    end
                end
                STATE_RUN: begin
                    r_next_state_1 = STATE_IDLE;
                end
                default: begin
                
                end
            endcase

            //---------------------------------------------
            r_next_state = STATE_IDLE;
            unique case(r_state) 
                STATE_IDLE: begin
                    if (!rfifo_empty) begin
                        r_next_state = STATE_RUN;
                    end
                    else begin
                        r_next_state = STATE_IDLE;
                    end
                end

                STATE_RUN: begin
                    if (iafu2mc_to_nvme_axi4_i.rready) begin
                        r_next_state = STATE_IDLE;
                    end
                    else begin
                        r_next_state = STATE_RUN;
                    end
                end
                default: begin

                end
            endcase

            //---------------------------------------------
            w_next_state = STATE_IDLE;
            unique case(w_state) 
                STATE_IDLE: begin
                    if (!wfifo_empty) begin
                        w_next_state = STATE_RUN;
                    end
                    else begin
                        w_next_state = STATE_IDLE;
                    end
                end

                STATE_RUN: begin
                    if (iafu2mc_to_nvme_axi4_i.bready) begin
                        w_next_state = STATE_IDLE;
                    end
                    else begin
                        w_next_state = STATE_RUN;
                    end
                end
                default: begin

                end
            endcase

            //---------------------------------------------
            w_next_state_1 = STATE_IDLE;
            unique case(w_state_1)
                STATE_IDLE: begin
                    if (!wfifo_full) begin
                        for (int j=0; j<DQ_CH; j++) begin
                            if (mc2iafu_from_nvme_axi4_ch_i[j].bvalid) begin
                                w_next_state_1 = STATE_RUN;
                                break;
                            end
                        end
                    end
                end
                STATE_RUN: begin
                    w_next_state_1 = STATE_IDLE;
                end
                default: begin
                
                end
            endcase

        end
    end 
endgenerate



endmodule