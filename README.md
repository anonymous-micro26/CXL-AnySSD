# CXL-AnySSD

Artifact for **CXL-AnySSD**, a system that exposes standard NVMe SSDs behind a
CXL interface using an FPGA-resident NVMe controller. The FPGA implements a custom
Accelerator Functional Unit (AFU) that bridges the host's CXL memory/cache traffic
to NVMe submission/completion queues, while a set of host kernel modules drive the
device and bring the CXL-attached memory online.

This repository accompanies the paper submission and is provided for **artifact
evaluation**. It contains two parts: the FPGA RTL (`RTL/`) and the host kernel
drivers (`driver/`).

> **Anonymity note.** This artifact has been anonymized for double-blind review.
> Author names, institutional paths, and local build paths have been replaced with
> placeholders (e.g. `/path/to/linux/...`). You will need to edit those placeholders
> to match your own environment (see *Building* below).

---

## Repository layout

```
.
├── RTL/                              FPGA design (SystemVerilog)
│   ├── platform/
│   │   └── afu_top.sv                Platform AFU shell: CXL IP <-> AXI4 <-> custom AFU.
│   │                                 (Derived from the vendor example design; the
│   │                                  AXI routing to the NVMe controller is the
│   │                                  contribution. Partly vendor IP-encrypted.)
│   ├── cust_afu/                     The contributed custom AFU
│   │   ├── cust_afu_wrapper.sv       Top of the custom AFU; instantiates the CSR
│   │   │                             block, the NVMe controller, and FIFOs.
│   │   ├── cust_afu_csr_avmm_slave.sv  Control/status registers over Avalon-MM.
│   │   ├── nvme_controller.sv        NVMe controller top: admin + I/O datapath.
│   │   ├── nvme_admin.sv             NVMe admin-queue logic.
│   │   ├── fifo/                     Datapath FIFOs (afu/mc/pio/read/write/cafu).
│   │   └── nvme_ctrl/                NVMe controller internals
│   │       ├── nvme_ctrl_wrapper.sv
│   │       ├── back_end.sv           Queue/DMA back end.
│   │       ├── front_end.sv          Command front end.
│   │       ├── afu_nvme.sv
│   │       └── mc_ctrl_wrapper.sv    Memory-controller interface.
│   └── tb/
│       └── cust_afu_top_tb.sv        Top-level testbench (instantiates afu_top
│                                     and cust_afu_wrapper).
│
└── driver/                           Host-side Linux kernel modules
    ├── cxl_nvme_driver/              Modified Linux NVMe host driver
    │   └── my_nvme.c                 Logs SQ/CQ/data-buffer physical addresses so
    │                                 the CXL driver can target them. Based on the
    │                                 in-tree drivers/nvme/host/pci.c.
    ├── cxl_pci_driver/               Test / control driver for the CXL device
    │   ├── main.c                    Module entry; selects an experiment via the
    │   │                             `cxl_set` / `test_case` module params.
    │   ├── cxl_func.{c,h}            Device access, loopback, and CXL cache/IO ops.
    │   └── util.{c,h}                Helpers.
    └── cxl_online_driver/            Onlines CXL memory blocks to a NUMA node
        └── mem_probe.c               Hot-onlines a block range to a target node.
```

### Module hierarchy (RTL)

```
cust_afu_top_tb                         (tb/)
├── afu_top                             platform shell, CXL IP <-> AXI4
└── cust_afu_wrapper                    custom AFU
    ├── cust_afu_csr_avmm_slave         CSR registers (AVMM)
    ├── nvme_controller
    │   ├── afu_fifo / mc_fifo / pio_fifo
    │   ├── nvme_admin                  admin queue
    │   ├── mc_ctrl_wrapper             memory-controller interface
    │   └── nvme_ctrl_wrapper -> back_end -> front_end / afu_nvme
    └── cafu_fifo
```

---

## Requirements

**FPGA / RTL**
- An Altera Agilex-7 I-series FPGA board with a R-tile CXL-type2 example design (the AFU shell in
  `RTL/platform/afu_top.sv` plugs into the vendor `ed_cxlip_*` / `ed_mc_axi_if_*`
  example-design packages).
- Quartus Prime (for synthesis) and a SystemVerilog simulator such as Questa/ModelSim
  (the design uses a Questa IP-encryption pragma in `afu_top.sv`).

**Host drivers**
- A Linux machine with kernel headers/source available under
  `/lib/modules/$(uname -r)/build`.
- The host CPU must support AVX-512 (`cxl_pci_driver` compiles with `-mavx512*`).
- Root privileges to load/unload kernel modules.

> The drivers were developed against a recent 6.x Linux kernel. The custom NVMe
> driver (`cxl_nvme_driver/my_nvme.c`) tracks the in-tree `drivers/nvme/host/pci.c`
> API; adjust as needed for your kernel version.