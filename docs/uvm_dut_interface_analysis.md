# Renewal UVM DUT Interface Analysis

## 1. 분석 목적

이 문서는 UVM transaction을 정의하기 전에 현재 `renewal` 검증 경계를
정리한다. 분석 대상은 `renewal.sv`, `renewal_vip_wrapper.sv`와 기존
`renewal_vip_refill_64x64_TB.sv`다.

## 2. 검증 대상 경계

UVM top에서는 `renewal`을 직접 연결하기보다 현재 검증에 사용 중인
`renewal_vip_wrapper`를 인스턴스화하는 구조를 유지한다.

```text
CSB AXI master VIP
    -> AXI-to-APB bridge
    -> renewal CSB/APB slave

renewal DATA/WEIGHT AXI read master
    -> width adapter/interconnect
    -> AXI slave memory VIP

renewal CACC delivery
    -> 사용자 정의 result interface
    -> UVM result monitor
```

## 3. Interface 분류

### 3.1 Clock/reset

| 신호 | 방향 | 용도 |
| --- | --- | --- |
| `clk` | TB -> wrapper | 현재 50 MHz 기준 clock |
| `resetn` | TB -> wrapper | active-low reset |

Clock 생성은 정적인 TB module에 남긴다. Reset 제어 방식은 test sequence를
구현할 때 결정한다.

### 3.2 CSB control path

CSB는 wrapper 내부의 `axi_vip_0` master가 AXI-to-APB bridge를 통해 구동한다.
CSB stimulus는 `axi_vip_0_mst_t` agent의 read/write driver를 직접 사용한다.

따라서 CSB용 사용자 정의 interface, item, sequencer, driver와 agent를 추가하지
않는다. CSB sequence는 VIP transaction을 생성해 driver의 `send()`로 전달하거나
기존 `AXI4LITE_WRITE_BURST`와 `AXI4LITE_READ_BURST` API를 호출한다.

### 3.3 DDR memory path

DATA와 WEIGHT read 요청은 wrapper 내부에서 AXI interconnect를 거쳐
`axi_vip_1` slave memory에 연결된다. Memory preload와 response는 기존
VIP memory model이 담당한다.

초기 UVM 환경에서는 DDR pin을 다시 묶는 사용자 정의 interface를 만들지
않는다. 향후 refill 진단이 필요하면 AXI VIP transaction monitor를 먼저
사용하고, 부족할 때만 read command 관찰 interface를 추가한다.

### 3.4 Functional result path

최종 기능 판정 경계는 CACC의 delivery interface다.

| 신호 | 방향 | transaction 사용 |
| --- | --- | --- |
| `delivery_valid` | DUT -> TB | 결과 유효 조건 |
| `delivery_ready` | TB -> DUT | 결과 backpressure 제어 |
| `delivery_valid_mask` | DUT -> TB | 유효 MACCell 선택 |
| `delivery_data` | DUT -> TB | MACCell별 packed 결과 |
| `delivery_tag` | DUT -> TB | debug/trace 전용 |
| `delivery_last` | DUT -> TB | operation의 마지막 결과 |

하나의 결과 transaction은 다음 조건에서 생성한다.

```text
delivery_valid && delivery_ready
```

`delivery_valid`만 HIGH이고 `delivery_ready`가 LOW인 cycle은 새로운 결과로
계수하지 않는다.

## 4. 사용자 정의 result interface

`renewal_result_if.sv`는 최종 결과 경계만 묶는다.

- `monitor_cb`: handshake와 payload를 같은 sampling 기준으로 관찰한다.
- `ready_driver_cb`: 향후 sequence에 따라 `delivery_ready`를 제어한다.
- `dut` modport: wrapper/DUT 기준 방향을 명시한다.
- `monitor` modport: passive result monitor가 사용한다.
- `ready_driver` modport: backpressure driver가 사용한다.

MACLane과 CMAC 내부 신호는 초기 기능 interface에 포함하지 않는다. 최종 결과
mismatch를 세부 추적해야 할 때 별도 debug interface로 추가한다.

## 5. Transaction 정의

### 5.1 renewal_result_item

CACC delivery handshake 한 번에 전달된 결과를 나타낸다.

- `valid_mask`: 비교할 MACCell 선택
- `data`: 모든 MACCell 결과가 들어 있는 packed data
- `last`: operation 마지막 결과 여부
- `debug_tag`: debug/trace 전용 tag
- `sample_index`: monitor가 부여한 관찰 순번
- `sample_time`: handshake가 발생한 simulation time

기능 비교에는 `valid_mask`, `data`와 `last`를 사용한다. `debug_tag`,
`sample_index`, `sample_time`은 UVM 자동 compare에서 제외한다.

## 6. 현재 결정 사항

- 최상위 UVM environment는 하나만 둔다.
- CSB와 DDR protocol 구동은 기존 Xilinx VIP를 재사용한다.
- 사용자 정의 virtual interface는 CACC delivery 결과 경계부터 시작한다.
- tag는 scheduling, 결과 주소 또는 scoreboard matching에 사용하지 않는다.
- refill 순서는 최종 연산 결과의 기능 transaction과 분리한다.
- CSB sequence는 별도 UVM driver를 거치지 않고 Xilinx AXI VIP driver를 직접
  사용한다.
