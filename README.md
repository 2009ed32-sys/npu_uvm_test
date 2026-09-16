# NPU UVM Test

Vivado UVM 1.2와 Xilinx AXI VIP를 사용해 `renewal` INT8 convolution 데이터 경로를 검증하는 프로젝트입니다. 기존 [`npu_vip_test`](https://github.com/2009ed32-sys/npu_vip_test)의 절차형 VIP testbench와 분리해, stimulus, reference model, monitor, scoreboard를 UVM component로 구성했습니다.

## Verification Scope

현재 UVM 환경은 다음 흐름을 검증합니다.

- AXI4-Lite Master VIP를 이용한 CSB register programming
- AXI Slave Memory VIP를 이용한 DDR input/weight preload와 read response
- random layer configuration에 따른 input, kernel, stride, padding, output channel 설정
- SystemVerilog predictor의 signed INT8 convolution expected result 생성
- CACC delivery interface monitor와 scoreboard의 expected/actual 비교
- mismatch index와 simulation time, input/weight/result matrix report

현재 random constraint는 input과 complete weight kernels가 각각 한 CBUF span 안에 들어오도록 제한합니다. Refill policy, SDP/PDP writeback, AXI error injection은 이후 검증 범위입니다.

## UVM Structure

```text
renewal_uvm_TB
└── renewal_base_test
    └── renewal_top_env
        ├── Xilinx AXI control master agent
        ├── Xilinx AXI slave memory agent
        ├── renewal_virtual_sequencer
        ├── renewal_convolution_predictor
        ├── renewal_env
        │   └── renewal_result_agent
        │       └── renewal_result_monitor
        └── renewal_result_scoreboard
```

The virtual sequence programs the CSB registers and preloads the AXI VIP memory model. The predictor independently calculates convolution results from the same layer configuration. The scoreboard compares predictor output against transactions sampled from the CACC delivery interface.

## Repository Layout

```text
rtl/        renewal RTL sources
uvm/        UVM test, environment, sequence, predictor, monitor, scoreboard
docs/       UVM structure and AXI VIP notes
scripts/    Vivado project creation and simulation scripts
vivado/ip/  AXI VIP, AXI-to-APB bridge, AXI interconnect XCI files
```

## Requirements

- Vivado 2023.1
- XSim
- Vivado UVM 1.2 library
- Target part: `xc7z020clg400-1`

Vivado IP output products and simulation results are not committed. They are regenerated below `build/`.

## Run

From the repository root, create the Vivado project:

```powershell
& "C:\Xilinx\Vivado\2023.1\bin\vivado.bat" `
  -mode batch `
  -source scripts/create_project.tcl
```

Run the UVM test with the default seed (`20`):

```powershell
& "C:\Xilinx\Vivado\2023.1\bin\vivado.bat" `
  -mode batch `
  -source scripts/run_uvm.tcl
```

Pass a different SystemVerilog random seed as the first Tcl argument:

```powershell
& "C:\Xilinx\Vivado\2023.1\bin\vivado.bat" `
  -mode batch `
  -source scripts/run_uvm.tcl `
  -tclargs 12345
```

The test passes when the final report contains no `UVM_ERROR` or `UVM_FATAL` and prints:

```text
[RESULT_SCOREBOARD] TEST PASS
```

## Current Scenarios

`uvm/renewal_uvm_TB.sv` selects a scenario through `SCENARIO`.

| Value | Configuration |
|---:|---|
| `0` | Directed 5x5 input, one 3x3 kernel, 32 input channels |
| `1` | Random layer constrained to avoid CBUF refill |
| `2` | Random layer constrained to avoid CBUF refill; current default |

Randomized fields include input/kernel dimensions, kernel count (`output_channels`), stride, padding, and data/weight patterns. Input channels remain fixed at 32 for the current datapath.

## Simulation Result

Vivado 2023.1에서 저장소의 `create_project.tcl`로 프로젝트와 IP output products를 새로 생성한 뒤, seed `20`으로 random scenario를 실행했습니다.

```text
input          = 6 x 6 x 32
kernel size    = 2 x 2 x 32
kernel count   = 4
output         = 6 x 4 x 4
stride         = 1 x 2
padding        = left 1, right 0, top 1, bottom 1
simulation end = 41450 ns
```

| Verification item | Result |
|---|---:|
| AXI VIP control and memory agents | PASS |
| Predictor/monitor comparisons | PASS (`24/24`) |
| Scoreboard mismatches | `0` |
| `UVM_ERROR` | `0` |
| `UVM_FATAL` | `0` |

```text
[RESULT_SCOREBOARD] TEST PASS: compared=24
UVM_ERROR : 0
UVM_FATAL : 0
```

## Notes

- `data_base` and `weight_base` are DDR byte base addresses programmed through CSB and used by CDMA/AXI address generation.
- `data_pattern` and `weight_pattern` are deterministic offsets used to build the preloaded test vectors; they are not DDR addresses.
- `delivery_tag` is used only for debug reporting, not for scheduling or scoreboard matching.
- The committed XCI files preserve the tested AXI VIP and interconnect configuration. Do not edit generated VIP internals.
