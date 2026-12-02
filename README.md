# AMBA-APB-Slave-RTL-UVM-Verification-Environment
A complete, self-checking SystemVerilog / UVM verification environment built from scratch to verify an **AMBA APB (Advanced Peripheral Bus) Slave** design using **Verilator** (`--timing --assert`).

## Verification Architecture
* **Test Layer (`apb_base_test`):** Configures agent operating mode (`UVM_ACTIVE` / `UVM_PASSIVE`) via `uvm_config_db` and registers polymorphic sequence overrides via `uvm_factory`.
* **Environment & Agent (`apb_uvm_env` / `apb_uvm_agent`):** Encapsulates `uvm_sequencer`, `apb_uvm_driver`, and `apb_uvm_monitor`, broadcasting observed bus transfers via a TLM `uvm_analysis_port` to subscribers.
* **Stimulus (`apb_regression_vseq`):** Orchestrates 4 stimulus scenarios:
  1. `apb_full_sweep_seq`: Exhaustive write/read verification across all 16 registers (`0x0`–`0xF`).
  2. `apb_corner_case_seq`: Boundary testing (`0x0`, `0xF`) with worst-case toggling patterns (`0x0000_0000`, `0xFFFF_FFFF`, `0xAAAA_5555`, `0x5555_AAAA`).
  3. `apb_err_inject_seq`: Factory-overridden stress traffic injecting randomized XOR payloads.
  4. `apb_constrained_seq`: Constrained random word-aligned writes and readbacks targeting upper address bank `[0x8:0xF]`.
* **Checking & Coverage:**
  * **4 Concurrent SVA Properties:** Verify Setup-to-Access transition, `PADDR` stability, `PWRITE`/`PWDATA` stability, and `PENABLE` deassertion on every `posedge pclk`.
  * **Scoreboard (`apb_uvm_scoreboard`):** Compares all readback data against a 16-entry golden shadow memory.
  * **Functional Coverage (`apb_uvm_coverage`):** Tracks address bins, operation bins, and `ADDR x OP` cross-coverage.

## Verification Signoff Metrics

| Metric | Result |
| :--- | :--- |
| Total APB Transactions Executed | **112** (56 Writes, 56 Reads) |
| Scoreboard Checks | **PASSED: 56 \| FAILED: 0** |
| SVA Protocol Assertions | **0 Failures** |
| Functional Cross-Coverage (`ADDR x OP`) | **100.0% (32/32 bins)** |

## How to Run (Verilator)
verilator --binary --timing --assert -Wall design.sv testbench.sv --top-module testbench
./obj_dir/Vtestbench
```
