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


// Copyright 2023 Intel Corporation.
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




module afu_top

import ed_cxlip_top_pkg::*;
import ed_mc_axi_if_pkg::*;
(
    
      input  logic                                             afu_clk,
      input  logic                                             afu_rstn,
     // April 2023 - Supporting out of order responses with AXI4
      input  ed_mc_axi_if_pkg::t_to_mc_axi4    [MC_CHANNEL-1:0] cxlip2iafu_to_mc_axi4,
      output ed_mc_axi_if_pkg::t_to_mc_axi4    [MC_CHANNEL-1:0] iafu2mc_to_mc_axi4 ,
      input  ed_mc_axi_if_pkg::t_from_mc_axi4  [MC_CHANNEL-1:0] mc2iafu_from_mc_axi4,
      output ed_mc_axi_if_pkg::t_from_mc_axi4  [MC_CHANNEL-1:0] iafu2cxlip_from_mc_axi4,

      input logic [63:0] afu_init,
      
      //signal to NVMe controller
      //to mc_top
      input  ed_mc_axi_if_pkg::t_to_mc_axi4    [MC_CHANNEL-1:0] nvme2iafu_to_mc_axi4,
      output ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CHANNEL-1:0] iafu2nvme_from_mc_axi4,

      //to afu_top
      output ed_mc_axi_if_pkg::t_to_mc_axi4 [MC_CHANNEL-1:0] iafu2mc_to_nvme_axi4 ,
      input ed_mc_axi_if_pkg::t_from_mc_axi4 [MC_CHANNEL-1:0] mc2iafu_from_nvme_axi4
    
);

      logic afu_init_reg;
      ed_mc_axi_if_pkg::t_to_mc_axi4   [1:0] iafu2mc_to_mc_axi4_buf;
      ed_mc_axi_if_pkg::t_from_mc_axi4  [1:0] mc2iafu_from_mc_axi4_buf;

      enum logic [1:0] {
            STATE_IDLE,
            STATE_RUN_W,
            STATE_RUN_R
      } state[1:0], next_state[1:0];

      always_ff @(posedge afu_clk) begin
            if (!afu_rstn) begin
                  afu_init_reg <= 1'b0;
            end
            else begin
                  if (afu_init[0] == 1'b1) begin
                        afu_init_reg <= 1'b1;
                  end
            end
      end

      always_comb begin
            if (afu_init_reg == 1'b0) begin
                  iafu2mc_to_mc_axi4_buf = cxlip2iafu_to_mc_axi4;
                  iafu2cxlip_from_mc_axi4 = mc2iafu_from_mc_axi4_buf;

                  // iafu2mc_to_nvme_axi4 = cxlip2iafu_to_mc_axi4;
                  // iafu2nvme_from_mc_axi4 = mc2iafu_from_mc_axi4;

                  for (int i=0; i<MC_CHANNEL; i++) begin
                        iafu2mc_to_nvme_axi4[i].bready      = '0;
                        iafu2mc_to_nvme_axi4[i].rready      = '0;

                        iafu2mc_to_nvme_axi4[i].awid        = '0;
                        iafu2mc_to_nvme_axi4[i].awaddr      = '0;
                        iafu2mc_to_nvme_axi4[i].awlen       = '0;
                        iafu2mc_to_nvme_axi4[i].awsize      = cafu_common_pkg::esize_CAFU_512;
                        iafu2mc_to_nvme_axi4[i].awburst     = cafu_common_pkg::eburst_CAFU_FIXED;
                        iafu2mc_to_nvme_axi4[i].awprot      = cafu_common_pkg::eprot_CAFU_UNPRIV_SECURE_DATA;
                        iafu2mc_to_nvme_axi4[i].awqos       = cafu_common_pkg::eqos_CAFU_BEST_EFFORT;
                        iafu2mc_to_nvme_axi4[i].awvalid     = 1'b0;
                        iafu2mc_to_nvme_axi4[i].awcache     = cafu_common_pkg::ecache_aw_CAFU_DEVICE_NON_BUFFERABLE;
                        iafu2mc_to_nvme_axi4[i].awlock      = cafu_common_pkg::elock_CAFU_NORMAL;
                        iafu2mc_to_nvme_axi4[i].awregion    = '0;
                        iafu2mc_to_nvme_axi4[i].awuser      = '0;

                        iafu2mc_to_nvme_axi4[i].wdata       = '0;
                        iafu2mc_to_nvme_axi4[i].wstrb       = '0;
                        iafu2mc_to_nvme_axi4[i].wlast       = '0;
                        iafu2mc_to_nvme_axi4[i].wvalid      = '0;
                        iafu2mc_to_nvme_axi4[i].wuser       = '0;

                        iafu2mc_to_nvme_axi4[i].arid        = '0;
                        iafu2mc_to_nvme_axi4[i].araddr      = '0;
                        iafu2mc_to_nvme_axi4[i].arlen       = '0;
                        iafu2mc_to_nvme_axi4[i].arsize      = cafu_common_pkg::esize_CAFU_512; 
                        iafu2mc_to_nvme_axi4[i].arburst     = cafu_common_pkg::eburst_CAFU_FIXED;
                        iafu2mc_to_nvme_axi4[i].arprot      = cafu_common_pkg::eprot_CAFU_UNPRIV_SECURE_DATA;
                        iafu2mc_to_nvme_axi4[i].arqos       = cafu_common_pkg::eqos_CAFU_BEST_EFFORT;
                        iafu2mc_to_nvme_axi4[i].arvalid     = 1'b0;
                        iafu2mc_to_nvme_axi4[i].arcache     = cafu_common_pkg::ecache_ar_CAFU_DEVICE_NON_BUFFERABLE;
                        iafu2mc_to_nvme_axi4[i].arlock      = cafu_common_pkg::elock_CAFU_NORMAL;
                        iafu2mc_to_nvme_axi4[i].arregion    = '0;
                        iafu2mc_to_nvme_axi4[i].aruser      = '0;

                        iafu2nvme_from_mc_axi4[i].awready   = '0;
                        iafu2nvme_from_mc_axi4[i].wready    = '0;
                        iafu2nvme_from_mc_axi4[i].arready   = '0;

                        iafu2nvme_from_mc_axi4[i].bid       = '0;
                        iafu2nvme_from_mc_axi4[i].bresp     = cafu_common_pkg::eresp_CAFU_OKAY;
                        iafu2nvme_from_mc_axi4[i].bvalid    = '0;
                        iafu2nvme_from_mc_axi4[i].buser     = '0;

                        iafu2nvme_from_mc_axi4[i].rid       = '0;
                        iafu2nvme_from_mc_axi4[i].rdata     = '0;
                        iafu2nvme_from_mc_axi4[i].rresp     = cafu_common_pkg::eresp_CAFU_OKAY;
                        iafu2nvme_from_mc_axi4[i].rvalid    = '0;
                        iafu2nvme_from_mc_axi4[i].rlast     = '0;
                        iafu2nvme_from_mc_axi4[i].ruser     = '0;
                  end
            end
            else begin
                  iafu2mc_to_mc_axi4_buf = nvme2iafu_to_mc_axi4;
                  iafu2cxlip_from_mc_axi4 = mc2iafu_from_nvme_axi4;

                  iafu2mc_to_nvme_axi4 = cxlip2iafu_to_mc_axi4;
                  iafu2nvme_from_mc_axi4 = mc2iafu_from_mc_axi4_buf;
            end
            for (int i=0; i<2; i++) begin
                  iafu2mc_to_mc_axi4[i].bready      =  iafu2mc_to_mc_axi4_buf[i].bready   ;
                  iafu2mc_to_mc_axi4[i].rready      =  iafu2mc_to_mc_axi4_buf[i].rready   ; 
            end
      end



      

      always_ff @(posedge afu_clk) begin
            for (int i=0; i<2; i++) begin
                  if (!afu_rstn) begin
                        state[i] <= STATE_IDLE;
                  end
                  else begin
                        state[i] <= next_state[i];
                  end
                  // iafu2mc_to_mc_axi4[i].bready      <=  iafu2mc_to_mc_axi4_buf[i].bready   ;
                  // iafu2mc_to_mc_axi4[i].rready      <=  iafu2mc_to_mc_axi4_buf[i].rready   ; 
                  iafu2mc_to_mc_axi4[i].awid        <=  iafu2mc_to_mc_axi4_buf[i].awid     ;
                  iafu2mc_to_mc_axi4[i].awaddr      <=  iafu2mc_to_mc_axi4_buf[i].awaddr   ;
                  iafu2mc_to_mc_axi4[i].awlen       <=  iafu2mc_to_mc_axi4_buf[i].awlen    ;
                  iafu2mc_to_mc_axi4[i].awsize      <=  iafu2mc_to_mc_axi4_buf[i].awsize   ;
                  iafu2mc_to_mc_axi4[i].awburst     <=  iafu2mc_to_mc_axi4_buf[i].awburst  ;
                  iafu2mc_to_mc_axi4[i].awprot      <=  iafu2mc_to_mc_axi4_buf[i].awprot   ;
                  iafu2mc_to_mc_axi4[i].awqos       <=  iafu2mc_to_mc_axi4_buf[i].awqos    ;
                  // nvme2iafu_to_mc_axi4[i].awvalid     <=  nvme2iafu_to_mc_axi4_buf[i].awvalid  ;
                  iafu2mc_to_mc_axi4[i].awcache     <=  iafu2mc_to_mc_axi4_buf[i].awcache  ;
                  iafu2mc_to_mc_axi4[i].awlock      <=  iafu2mc_to_mc_axi4_buf[i].awlock   ;
                  iafu2mc_to_mc_axi4[i].awregion    <=  iafu2mc_to_mc_axi4_buf[i].awregion ;  
                  iafu2mc_to_mc_axi4[i].awuser      <=  iafu2mc_to_mc_axi4_buf[i].awuser   ;
                  iafu2mc_to_mc_axi4[i].wdata       <=  iafu2mc_to_mc_axi4_buf[i].wdata    ;
                  iafu2mc_to_mc_axi4[i].wstrb       <=  iafu2mc_to_mc_axi4_buf[i].wstrb    ;
                  iafu2mc_to_mc_axi4[i].wlast       <=  iafu2mc_to_mc_axi4_buf[i].wlast    ;
                  // nvme2iafu_to_mc_axi4[i].wvalid      <=  nvme2iafu_to_mc_axi4_buf[i].wvalid   ;
                  iafu2mc_to_mc_axi4[i].wuser       <=  iafu2mc_to_mc_axi4_buf[i].wuser    ;
                  iafu2mc_to_mc_axi4[i].arid        <=  iafu2mc_to_mc_axi4_buf[i].arid     ;
                  iafu2mc_to_mc_axi4[i].araddr      <=  iafu2mc_to_mc_axi4_buf[i].araddr   ;
                  iafu2mc_to_mc_axi4[i].arlen       <=  iafu2mc_to_mc_axi4_buf[i].arlen    ;
                  iafu2mc_to_mc_axi4[i].arsize      <=  iafu2mc_to_mc_axi4_buf[i].arsize   ;
                  iafu2mc_to_mc_axi4[i].arburst     <=  iafu2mc_to_mc_axi4_buf[i].arburst  ;
                  iafu2mc_to_mc_axi4[i].arprot      <=  iafu2mc_to_mc_axi4_buf[i].arprot   ;
                  iafu2mc_to_mc_axi4[i].arqos       <=  iafu2mc_to_mc_axi4_buf[i].arqos    ;
                  // nvme2iafu_to_mc_axi4[i].arvalid     <=  nvme2iafu_to_mc_axi4_buf[i].arvalid  ;
                  iafu2mc_to_mc_axi4[i].arcache     <=  iafu2mc_to_mc_axi4_buf[i].arcache  ;
                  iafu2mc_to_mc_axi4[i].arlock      <=  iafu2mc_to_mc_axi4_buf[i].arlock   ;
                  iafu2mc_to_mc_axi4[i].arregion    <=  iafu2mc_to_mc_axi4_buf[i].arregion ;
                  iafu2mc_to_mc_axi4[i].aruser      <=  iafu2mc_to_mc_axi4_buf[i].aruser   ;

                  unique case(state[i])
                        STATE_IDLE: begin
                              if (iafu2mc_to_mc_axi4_buf[i].awvalid) begin
                                    iafu2mc_to_mc_axi4[i].awvalid     <=  iafu2mc_to_mc_axi4_buf[i].awvalid  ;
                                    iafu2mc_to_mc_axi4[i].wvalid      <=  iafu2mc_to_mc_axi4_buf[i].wvalid   ;
                                    iafu2mc_to_mc_axi4[i].arvalid    <=  1'b0;
                              end
                              else if (iafu2mc_to_mc_axi4_buf[i].arvalid) begin
                                    iafu2mc_to_mc_axi4[i].awvalid    <=  1'b0;
                                    iafu2mc_to_mc_axi4[i].wvalid     <=  1'b0;
                                    iafu2mc_to_mc_axi4[i].arvalid     <=  iafu2mc_to_mc_axi4_buf[i].arvalid  ;
                              end
                              else begin
                                    iafu2mc_to_mc_axi4[i].awvalid    <=  1'b0;
                                    iafu2mc_to_mc_axi4[i].wvalid     <=  1'b0;
                                    iafu2mc_to_mc_axi4[i].arvalid    <=  1'b0;
                              end
                        end
                        STATE_RUN_W: begin
                              if (iafu2mc_to_mc_axi4[i].awvalid && mc2iafu_from_mc_axi4_buf[i].awready) begin
                                    iafu2mc_to_mc_axi4[i].awvalid    <=  1'b0;
                                    iafu2mc_to_mc_axi4[i].wvalid     <=  1'b0;
                              end
                        end
                        STATE_RUN_R: begin
                              if (iafu2mc_to_mc_axi4[i].arvalid && mc2iafu_from_mc_axi4_buf[i].arready) begin
                                    iafu2mc_to_mc_axi4[i].arvalid    <=  1'b0;
                              end
                        end
                        default: begin

                        end
                  endcase
            end
      end

      always_comb begin
            for (int i=0; i<2; i++) begin
                  next_state[i] = STATE_IDLE;
                  mc2iafu_from_mc_axi4_buf[i] = mc2iafu_from_mc_axi4[i];
                  mc2iafu_from_mc_axi4_buf[i].arready   = 1'b0;
                  mc2iafu_from_mc_axi4_buf[i].awready   = 1'b0;
                  mc2iafu_from_mc_axi4_buf[i].wready    = 1'b0;
                  unique case (state[i]) 
                        STATE_IDLE: begin
                              if (iafu2mc_to_mc_axi4_buf[i].awvalid) begin
                                    next_state[i] = STATE_RUN_W;
                              end
                              else if (iafu2mc_to_mc_axi4_buf[i].arvalid) begin
                                    next_state[i] = STATE_RUN_R;
                              end
                              else begin
                                    next_state[i] = STATE_IDLE;
                              end
                        end
                        STATE_RUN_W: begin
                              mc2iafu_from_mc_axi4_buf[i].awready   = mc2iafu_from_mc_axi4[i].awready;
                              mc2iafu_from_mc_axi4_buf[i].wready    = mc2iafu_from_mc_axi4[i].wready;
                              if (mc2iafu_from_mc_axi4[i].awready) begin
                                    next_state[i] = STATE_IDLE;
                              end
                              else begin
                                    next_state[i] = STATE_RUN_W;
                              end
                        end
                        STATE_RUN_R: begin
                              mc2iafu_from_mc_axi4_buf[i].arready   = mc2iafu_from_mc_axi4[i].arready;
                              if (mc2iafu_from_mc_axi4[i].arready) begin
                                    next_state[i] = STATE_IDLE;
                              end
                              else begin
                                    next_state[i] = STATE_RUN_R;
                              end
                        end
                        default: begin

                        end
                  endcase
            end
      end
      
//performance counter

(* preserve_for_debug *) logic [31:0] nvme_ar_cnt_0;
(* preserve_for_debug *) logic [31:0] nvme_ar_cnt_1;
(* preserve_for_debug *) logic [31:0] nvme_aw_cnt_0;
(* preserve_for_debug *) logic [31:0] nvme_aw_cnt_1;
(* preserve_for_debug *) logic [31:0] nvme_r_cnt_0;
(* preserve_for_debug *) logic [31:0] nvme_r_cnt_1;
(* preserve_for_debug *) logic [31:0] nvme_b_cnt_0;
(* preserve_for_debug *) logic [31:0] nvme_b_cnt_1;

(*preserve_for_debug  *) logic [31:0] afu_ar_cnt_0;
(*preserve_for_debug  *) logic [31:0] afu_ar_cnt_1;
(*preserve_for_debug  *) logic [31:0] afu_aw_cnt_0;
(*preserve_for_debug  *) logic [31:0] afu_aw_cnt_1;
(*preserve_for_debug  *) logic [31:0] afu_r_cnt_0;
(*preserve_for_debug  *) logic [31:0] afu_r_cnt_1;
(*preserve_for_debug  *) logic [31:0] afu_b_cnt_0;
(*preserve_for_debug  *) logic [31:0] afu_b_cnt_1;

(*preserve_for_debug  *) logic [31:0] mc_ar_cnt_0;
(*preserve_for_debug  *) logic [31:0] mc_ar_cnt_1;
(*preserve_for_debug  *) logic [31:0] mc_aw_cnt_0;
(*preserve_for_debug  *) logic [31:0] mc_aw_cnt_1;
(*preserve_for_debug  *) logic [31:0] mc_r_cnt_0;
(*preserve_for_debug  *) logic [31:0] mc_r_cnt_1;
(*preserve_for_debug  *) logic [31:0] mc_b_cnt_0;
(*preserve_for_debug  *) logic [31:0] mc_b_cnt_1;

always_ff@(posedge afu_clk) begin
      if ((!afu_rstn) || (!afu_init_reg)) begin
            nvme_ar_cnt_0 <= '0;
            nvme_ar_cnt_1 <= '0;
            nvme_aw_cnt_0 <= '0;
            nvme_aw_cnt_1 <= '0;
            nvme_r_cnt_0 <= '0;
            nvme_r_cnt_1 <= '0;
            nvme_b_cnt_0 <= '0;
            nvme_b_cnt_1 <= '0;

            afu_ar_cnt_0 <= '0;
            afu_ar_cnt_1 <= '0;
            afu_aw_cnt_0 <= '0;
            afu_aw_cnt_1 <= '0;
            afu_r_cnt_0 <= '0;
            afu_r_cnt_1 <= '0;
            afu_b_cnt_0 <= '0;
            afu_b_cnt_1 <= '0;

            mc_ar_cnt_0 <= '0;
            mc_ar_cnt_1 <= '0;
            mc_aw_cnt_0 <= '0;
            mc_aw_cnt_1 <= '0;
            mc_r_cnt_0 <= '0;
            mc_r_cnt_1 <= '0;
            mc_b_cnt_0 <= '0;
            mc_b_cnt_1 <= '0;
      end
      else begin
            if (iafu2mc_to_nvme_axi4[0].arvalid && mc2iafu_from_nvme_axi4[0].arready) begin
                  nvme_ar_cnt_0 <= nvme_ar_cnt_0 + 1;
            end
            if (iafu2mc_to_nvme_axi4[1].arvalid && mc2iafu_from_nvme_axi4[1].arready) begin
                  nvme_ar_cnt_1 <= nvme_ar_cnt_1 + 1;
            end
            if (iafu2mc_to_nvme_axi4[0].awvalid && mc2iafu_from_nvme_axi4[0].awready) begin
                  nvme_aw_cnt_0 <= nvme_aw_cnt_0 + 1;
            end
            if (iafu2mc_to_nvme_axi4[1].awvalid && mc2iafu_from_nvme_axi4[1].awready) begin
                  nvme_aw_cnt_1 <= nvme_aw_cnt_1 + 1;
            end
            if (mc2iafu_from_nvme_axi4[0].rvalid && iafu2mc_to_nvme_axi4[0].rready) begin
                  nvme_r_cnt_0 <= nvme_r_cnt_0 + 1;
            end
            if (mc2iafu_from_nvme_axi4[1].rvalid && iafu2mc_to_nvme_axi4[1].rready) begin
                  nvme_r_cnt_1 <= nvme_r_cnt_1 + 1;
            end
            if (mc2iafu_from_nvme_axi4[0].bvalid && iafu2mc_to_nvme_axi4[0].bready) begin
                  nvme_b_cnt_0 <= nvme_b_cnt_0 + 1;
            end
            if (mc2iafu_from_nvme_axi4[1].bvalid && iafu2mc_to_nvme_axi4[1].bready) begin
                  nvme_b_cnt_1 <= nvme_b_cnt_1 + 1;
            end

            //------------------------------
            if (nvme2iafu_to_mc_axi4[0].arvalid && iafu2nvme_from_mc_axi4[0].arready) begin
                  afu_ar_cnt_0 <= afu_ar_cnt_0 + 1;
            end
            if (nvme2iafu_to_mc_axi4[1].arvalid && iafu2nvme_from_mc_axi4[1].arready) begin
                  afu_ar_cnt_1 <= afu_ar_cnt_1 + 1;
            end
            if (nvme2iafu_to_mc_axi4[0].awvalid && iafu2nvme_from_mc_axi4[0].awready) begin
                  afu_aw_cnt_0 <= afu_aw_cnt_0 + 1;
            end
            if (nvme2iafu_to_mc_axi4[1].awvalid && iafu2nvme_from_mc_axi4[1].awready) begin
                  afu_aw_cnt_1 <= afu_aw_cnt_1 + 1;
            end
            if (iafu2nvme_from_mc_axi4[0].rvalid && nvme2iafu_to_mc_axi4[0].rready) begin
                  afu_r_cnt_0 <= afu_r_cnt_0 + 1;
            end
            if (iafu2nvme_from_mc_axi4[1].rvalid && nvme2iafu_to_mc_axi4[1].rready) begin
                  afu_r_cnt_1 <= afu_r_cnt_1 + 1;
            end
            if (iafu2nvme_from_mc_axi4[0].bvalid && nvme2iafu_to_mc_axi4[0].bready) begin
                  afu_b_cnt_0 <= afu_b_cnt_0 + 1;
            end
            if (iafu2nvme_from_mc_axi4[1].bvalid && nvme2iafu_to_mc_axi4[1].bready) begin
                  afu_b_cnt_1 <= afu_b_cnt_1 + 1;
            end

            //------------------------------
            if (iafu2mc_to_mc_axi4[0].arvalid && mc2iafu_from_mc_axi4[0].arready) begin
                  mc_ar_cnt_0 <= mc_ar_cnt_0 + 1;
            end
            if (iafu2mc_to_mc_axi4[1].arvalid && mc2iafu_from_mc_axi4[1].arready) begin
                  mc_ar_cnt_1 <= mc_ar_cnt_1 + 1;
            end
            if (iafu2mc_to_mc_axi4[0].awvalid && mc2iafu_from_mc_axi4[0].awready) begin
                  mc_aw_cnt_0 <= mc_aw_cnt_0 + 1;
            end
            if (iafu2mc_to_mc_axi4[1].awvalid && mc2iafu_from_mc_axi4[1].awready) begin
                  mc_aw_cnt_1 <= mc_aw_cnt_1 + 1;
            end
            if (mc2iafu_from_mc_axi4[0].rvalid && iafu2mc_to_mc_axi4[0].rready) begin
                  mc_r_cnt_0 <= mc_r_cnt_0 + 1;
            end
            if (mc2iafu_from_mc_axi4[1].rvalid && iafu2mc_to_mc_axi4[1].rready) begin
                  mc_r_cnt_1 <= mc_r_cnt_1 + 1;
            end
            if (mc2iafu_from_mc_axi4[0].bvalid && iafu2mc_to_mc_axi4[0].bready) begin
                  mc_b_cnt_0 <= mc_b_cnt_0 + 1;
            end
            if (mc2iafu_from_mc_axi4[1].bvalid && iafu2mc_to_mc_axi4[1].bready) begin
                  mc_b_cnt_1 <= mc_b_cnt_1 + 1;
            end
      end
end

endmodule
`ifdef QUESTA_INTEL_OEM
`pragma questa_oem_00 "POizRfZBu2Za2e25gOrjvm1fIPLBk0eZmyFcDIFazcJl7PX67tT/saAlNoEXLHgw5mDQeEFh0JzMQ+qx/C0+PVE6a6spr5K6BpvxdLuS075hXOTsVE7Wc/lebFBxsNWYC7WKZkRFLi9LEIJIuDzdBuFqpnd6KNxaDlPfUh7jN8WMLzEL3yixxC+CcpZ1nL96FjsMR9I8wgkeME02AXMssvm/ZFxRfH2JRVTb/5Z7jzDsL2WpgVfQCjjHJ6iHMXgtMukpclk89l2S7mS02ZKKST94bLCO2ECwg+Qx3EKTSDKbEjLPA4iRDxcG0cx9Lm6nvljWvXWNQUxcJX5cGnR3yu0fadxCvEy/bsyJ37AQeJOTGRkhql/aCDLyCb+nZtjXCNJecS5+hX0J7UXt0aPP/5Coe4GPyIL3o13OhlUy9gnw5MMa+KXm8MoygZ9Ho+GazWtkKEhqZwR9t+9defkCmebYc0ra7/3ttH5Z4Fj7vf3vDtnGK93QnK/PLVJ3ZZqVFSvV9ddXOLiBNjNdlRglX/IE8WbqJFxGUGmUnfIm7+rfGGaHeE8STkXd+Q4OWFhGPi+7+suo1KZb0vEV45VSoWGAIkdwmMewkV6KrNqUPte75hX/Az3mhdMe/xsF8Vn/6k7CsLAxiFJrRFfEEl9JGj3aUG8PTkBg9QdhrfUBCCwIuP+ru3tHaiL7/zG3HYc2K1jnmaxgtdHxGYJ+BV/bOoO0oIUw4qSNlSQiyYaJDAgkvOeAxnlWNGol76gAwWvaVQIxlA+dD7epTUECBThTwpVRQD2b+urfoi7KmamtJ0AVQY4szoiXghLRPt/jJeIYozC/3CS6PfLYQRF0DWqLy0qV5XjFpgIbp9ciRtdgFvm5T1NZfX0hHmRqDBVahGpPCtwF7CIQ3BXw4yWF5Ib0NsPQsxpbQa65b4h5e8eSmcWGeOfQHWHWs526rgAHJtGht+TVaUDB941HR7l8hkGYKJn3qrDIABM3KG4zM5hN2PRlsGy+wpiC3cWlxctnww5f"
`endif