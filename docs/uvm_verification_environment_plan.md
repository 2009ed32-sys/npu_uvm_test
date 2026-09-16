# Renewal UVM Verification Environment Plan

## 1. 문서 목적

이 문서는 현재 절차형 SystemVerilog VIP 테스트벤치인
`renewal_vip_refill_64x64_TB.sv`를 UVM 1.2 기반 검증 환경으로 전환하기
위한 구현 계획을 정의한다.

초기 목표는 다음 두 가지다.

1. refill이 필요한 convolution 연산의 최종 결과를 자동 검증한다.
2. 향후 SDP 또는 AXI write master가 구현되면 DDR writeback 결과까지 같은
   환경에서 검증한다.

이 문서는 기획 단계 문서이며 현재 RTL, VIP wrapper 또는 기존 TB의 동작을
변경하지 않는다.

## 2. 기준 문서

UVM 구조와 사용 방식은 다음 문서만 기준으로 한다.

- Accellera, `Universal Verification Methodology (UVM) 1.2 User's Guide`
- 주요 참고 범위
  - 1장: test, environment, agent, sequencer, driver, monitor, scoreboard의 역할
  - 2장: TLM 및 analysis communication
  - 3장: 재사용 가능한 driver, sequencer, monitor, agent, environment 구성
  - 4장: top-level environment, test, sequence, scoreboard와 coverage 구성
  - 5장: 향후 CSB register model을 도입할 때 참고

`axi_vip_0_pkg`, `axi_vip_1_pkg`와 같은 Xilinx 전용 API는 UVM 가이드의
범위가 아니다. 이 부분은 현재 프로젝트에서 이미 동작한 VIP package와
wrapper 연결 방식만 유지한다.

## 3. 현재 검증 구조

현재 refill TB는 하나의 `initial` 블록과 여러 task 및 `always` 블록으로
다음 작업을 수행한다.

1. AXI master VIP와 AXI slave memory VIP를 생성하고 시작한다.
2. VIP memory model에 input data와 weight를 preload한다.
3. reset을 해제한다.
4. `axi_write32`와 `axi_read32` task로 CSB register를 설정한다.
5. DDR read address, burst와 refill 순서를 직접 검사한다.
6. MACLane operand와 CACC delivery 결과를 수집한다.
7. TB 내부 계산 및 Python 정답 파일과 실제 결과를 비교한다.
8. 처리 시간과 refill 횟수를 출력한다.

현재 방식은 동작 확인에는 유효하지만 stimulus, 관찰, 예상값 계산과 판정이
한 TB에 결합되어 있어 시나리오 확장과 재사용이 어렵다.

## 4. 검증 범위

### 4.1 초기 필수 범위

- 기존 AXI VIP를 이용한 CSB register read/write
- AXI slave memory VIP를 이용한 input/weight preload와 read response
- refill이 발생하는 크기의 layer 실행
- CACC delivery handshake에서 최종 연산 결과 수집
- 독립 reference model을 이용한 예상 결과 생성
- 예상 결과와 DUT 결과의 순서, 개수, 값 비교
- 결과 경로 backpressure 조건 검증
- timeout, 누락 결과와 추가 결과 검출
- 기존 AXI VIP가 보고하는 protocol error 확인

### 4.2 향후 확장 범위

- SDP 및 AXI write master의 DDR writeback 주소와 데이터 검증
- `WSTRB`, `WLAST`, `BRESP` 및 burst 단위 write transaction 검증
- DDR memory 최종 내용과 reference output 비교
- CSB register abstraction layer 도입
- constrained-random layer configuration
- functional coverage와 regression test 확장

### 4.3 초기 제외 범위

- CDMA, CBUF, CSC, MACLane마다 별도 UVM environment 생성
- 모든 내부 FSM state에 대한 white-box checker
- AXI VIP 내부 구현 수정
- 기존 refill 순서에 종속된 기능 판정
- multiple outstanding 및 AXI ID별 ordering 검증
- RTL 자동 수정 또는 합성 결과 판정

내부 블록 monitor는 최종 결과 mismatch의 원인을 찾기 어려울 때만 추가한다.

## 5. 제안 UVM 계층

초기에는 최상위 environment 하나를 사용한다.

```text
renewal_uvm_TB                         SystemVerilog module
└── renewal_test                       uvm_test
    ├── csb_vip_sequence               AXI VIP driver 직접 사용
    └── renewal_env                    uvm_env
        ├── ddr_vip_adapter            memory VIP 제어 component
        ├── result_agent               passive UVM agent
        │   └── result_monitor
        ├── convolution_predictor      reference model
        ├── result_scoreboard
        └── refill_monitor             선택적 진단 component
```

향후 writeback이 구현되면 `ddr_write_monitor`를 `renewal_env`에 추가한다.
CSB는 Xilinx AXI VIP driver를 직접 사용하므로 별도 UVM sequencer와 agent를
만들지 않는다. 여러 UVM sequence를 동시에 조정할 필요가 생길 때만 virtual
sequence 또는 virtual sequencer를 도입한다.

## 6. 컴포넌트 역할

### 6.1 renewal_uvm_TB

정적인 SystemVerilog 영역을 담당한다.

- clock 생성
- reset 및 결과 관찰용 interface 인스턴스
- `renewal_vip_wrapper` 인스턴스
- Xilinx AXI VIP agent handle 생성
- virtual interface와 VIP handle을 `uvm_config_db`에 등록
- `run_test()` 호출

TB module에는 layer 시나리오, 결과 계산과 PASS/FAIL 판정 로직을 넣지 않는다.

### 6.2 renewal_test

UVM 가이드의 top-level test 역할을 따른다.

- `renewal_env` 생성
- test별 configuration 설정
- run phase objection 관리
- 선택한 sequence 시작
- operation 완료 또는 timeout 대기

공통 생성 로직은 `renewal_base_test`에 두고, smoke/refill/writeback test가 이를
상속하도록 구성한다.

### 6.3 CSB VIP control path

CSB 설정은 생성된 `axi_vip_0_mst_t` master agent를 직접 사용한다.

- `wr_driver.create_transaction()`과 `wr_driver.send()`로 write transaction 전달
- `rd_driver.create_transaction()`과 `rd_driver.send()`로 read transaction 전달
- 간단한 blocking 접근은 `AXI4LITE_WRITE_BURST`와
  `AXI4LITE_READ_BURST` 사용

VIP 내부 driver나 monitor는 수정하지 않으며 별도 CSB UVM driver를 중복해서
두지 않는다.

### 6.4 ddr_vip_adapter

AXI slave memory VIP의 준비 작업을 담당한다.

- memory agent 시작
- 기본 memory fill policy 설정
- input 및 weight memory preload
- test 종료 시 VIP protocol error 상태 전달

초기에는 memory response를 생성하는 별도 UVM sequencer를 만들지 않는다.
기존 slave memory VIP가 AXI read response를 담당한다.

### 6.5 result_monitor

CACC delivery 경계의 pin-level 동작을 transaction으로 변환한다.

수집 조건은 다음 handshake다.

```text
delivery_valid && delivery_ready
```

각 `result_item`에는 다음 정보를 저장한다.

- 관찰 순번
- `delivery_valid_mask`
- 각 MACCell의 output data
- `delivery_last`
- 관찰 cycle과 simulation time
- debug용 tag

tag는 추적과 로그 출력에만 사용한다. 결과 순서, 누산 주소 또는 scoreboard
매칭의 기능 정보로 사용하지 않는다.

### 6.6 convolution_predictor

test configuration과 preload된 input/weight로 예상 convolution 결과를 만든다.

- signed INT8 input과 weight 해석
- channel별 multiply-accumulate
- kernel 위치와 output 위치 순회
- 현재 RTL의 accumulator 폭과 출력 형식 반영
- 결과 순서대로 expected `result_item` 생성

Python 정답 생성기는 초기 교차 검증에 사용할 수 있지만, UVM scoreboard가
외부 파일에만 의존하지 않도록 SystemVerilog predictor를 기본 구조로 둔다.

### 6.7 result_scoreboard

predictor의 expected transaction과 monitor의 actual transaction을 TLM analysis
경로로 전달받아 비교한다.

비교 항목은 다음과 같다.

- 전체 결과 개수
- 결과 발생 순서
- valid mask
- 각 유효 MACCell의 결과값
- 마지막 결과에서 `delivery_last` 발생 여부
- 예상하지 않은 추가 결과
- timeout 시 남아 있는 expected 결과

tag 값은 mismatch 로그에 표시하지만 compare key로 사용하지 않는다.

### 6.8 refill_monitor

refill 동작을 관찰하는 선택적 진단 component다.

- DATA/WEIGHT AXI read command 주소와 길이 기록
- CBUF load 시작 및 완료 횟수 기록
- 요청 주소가 설정된 DDR 범위 안에 있는지 검사
- 같은 chunk의 반복 요청 횟수와 stall 시간 측정

현재 TB의 chunk 순서 `0, 1, 0, 1, 2, 3, 2, 3`은 기존 구현의 관찰 결과다.
기능 scoreboard는 이 순서를 요구하지 않는다. refill 정책을 변경해도 최종
결과가 같다면 기능 검증은 통과할 수 있어야 한다. 특정 정책 자체를 검증할
때만 별도의 policy test에서 순서를 제한한다.

## 7. Transaction 정의

### 7.1 layer_config_item

- input width, height, channel
- kernel width, height, channel과 kernel count
- stride와 padding
- output width와 height
- input, weight와 output DDR base address
- chunk 관련 설정값

### 7.2 csb_item

- operation: read 또는 write
- address
- write data
- read data
- protocol response

### 7.3 result_item

- result index
- valid mask
- MACCell별 output data
- last
- debug tag
- timestamp

### 7.4 future ddr_write_item

- burst base address
- burst length와 size
- write data beats
- byte strobe
- last 위치
- write response

## 8. TLM 연결 계획

UVM component 간 데이터 전달은 직접 계층 참조 대신 TLM analysis 통신을
사용한다.

```text
result_monitor.analysis_port
    └── result_scoreboard.actual input

convolution_predictor.analysis_port
    └── result_scoreboard.expected input

future ddr_write_monitor.analysis_port
    └── result_scoreboard.writeback input
```

monitor는 관찰 transaction을 수정하지 않고 broadcast한다. 비교 정책과
PASS/FAIL 판정은 scoreboard가 담당한다.

## 9. UVM phase 사용 계획

### build_phase

- test와 environment component factory 생성
- `uvm_config_db`에서 virtual interface와 VIP handle 획득
- test configuration 적용

### connect_phase

- sequencer와 CSB VIP driver 연결
- monitor와 predictor/scoreboard analysis 연결

### run_phase

- objection 발생
- memory preload 및 reset 진행
- CSB configuration sequence 실행
- DUT operation 완료와 결과 수집 대기
- objection 해제

### check_phase

- expected/actual queue가 모두 비었는지 확인
- 누락, 추가, mismatch와 timeout 확인

### report_phase

- UVM error/fatal 개수
- 결과 compare 통계
- refill 횟수와 timing 통계
- 최종 PASS/FAIL 요약 출력

## 10. 기존 TB의 UVM 대응

| 기존 절차형 TB 요소 | UVM 전환 대상 |
| --- | --- |
| `axi_write32`, `axi_read32` | `csb_vip_driver` |
| `program_64x64_32x32_operation` | `renewal_refill_sequence` |
| `preload_memory` | `ddr_vip_adapter` |
| CSB 설정 상수 | `layer_config_item` |
| delivery 결과 수집 `always` | `result_monitor` |
| TB 내부 expected 계산 | `convolution_predictor` |
| `$fatal` 기반 결과 비교 | `result_scoreboard` |
| DDR read/refill 관찰 `always` | 선택적 `refill_monitor` |
| 단일 `initial` 실행 흐름 | `renewal_test.run_phase`와 sequence |
| Tcl의 expected/actual 파일 비교 | UVM scoreboard, Python 교차 검증 |

기존 VIP TB는 UVM 전환이 완료될 때까지 baseline regression으로 유지한다.

## 11. 초기 테스트 목록

### renewal_smoke_test

- CBUF 용량을 넘지 않는 작은 input/kernel
- refill 없이 기본 CSB, load와 결과 경로 확인

### renewal_refill_test

- 현재 기준 `64 x 64 x 32` input
- `32 x 32 x 32` kernel 1개
- stride `32 x 32`, output `2 x 2 x 1`
- 여러 DATA chunk refill 후 결과 4개 검증

### renewal_refill_boundary_test

- chunk 용량과 정확히 같은 경우
- chunk 용량보다 한 position 큰 경우
- 마지막 chunk가 일부만 채워지는 경우

### renewal_result_backpressure_test

- `delivery_ready`를 일정 구간 낮춤
- stall 중 결과와 valid mask 안정성 확인
- backpressure 해제 후 결과 누락 없이 완료되는지 확인

### future renewal_writeback_test

- 최종 결과의 DDR 주소, 데이터와 순서 확인
- AXI write response와 최종 memory image 검증

## 12. Functional coverage 계획

초기 기능 검증이 안정화된 뒤 다음 coverpoint를 추가한다.

- refill 횟수: 0, 1, multiple
- 마지막 chunk 형태: full, partial
- output 크기: 1, small, multiple position
- result backpressure 길이
- valid mask 조합
- `delivery_last` 위치
- 정상 및 오류 response

AXI protocol coverage는 기존 VIP 기능과 중복 구현하지 않는다.

## 13. 파일 구성 계획

불필요한 파일 증가를 막기 위해 한 책임당 한 파일을 원칙으로 한다.

```text
renewal/uvm_tb/
├── renewal_uvm_TB.sv
├── renewal_uvm_pkg.sv
├── renewal_result_if.sv
├── renewal_items.sv
├── renewal_result_agent.sv
├── renewal_predictor.sv
├── renewal_scoreboard.sv
├── renewal_env.sv
├── renewal_sequences.sv
└── renewal_tests.sv
```

규모가 커지기 전에는 모듈별 하위 directory와 environment를 추가하지 않는다.

## 14. 단계별 구현 순서

1. `renewal_uvm_TB`에 wrapper, clock/reset과 virtual interface를 연결한다.
2. 최소 `renewal_test`와 `renewal_env`를 생성해 UVM phase 실행을 확인한다.
3. CSB sequence에서 Xilinx AXI VIP driver를 직접 사용하는 흐름을 구현한다.
4. DDR memory VIP preload component를 연결한다.
5. 기존 small smoke configuration을 UVM sequence로 실행한다.
6. result monitor와 scoreboard로 결과 개수 및 raw data를 비교한다.
7. convolution predictor를 연결해 독립 expected 결과를 생성한다.
8. 기존 64x64 refill TB와 동일한 결과가 나오는지 regression한다.
9. refill boundary와 result backpressure test를 추가한다.
10. writeback RTL 구현 후 DDR write monitor와 writeback test를 추가한다.

각 단계는 직전 단계가 PASS한 뒤 진행한다. 기존 절차형 TB와 UVM TB를 같은
RTL revision에서 실행하여 결과 차이를 확인한다.

## 15. PASS 기준

초기 `renewal_refill_test`는 다음 조건을 모두 만족해야 한다.

- UVM compile 및 elaboration 성공
- AXI VIP protocol error 없음
- 모든 CSB access response가 정상
- 예상한 결과 개수와 실제 결과 개수 일치
- 모든 유효 MACCell 결과가 reference 결과와 일치
- 마지막 결과의 `delivery_last` 위치 일치
- scoreboard mismatch, UVM error와 UVM fatal이 0
- 설정된 timeout 전에 operation 완료

refill 순서와 성능 수치는 report에 기록하지만 초기 기능 PASS의 직접 조건으로
사용하지 않는다.

## 16. 주요 위험과 대응

### Xilinx VIP와 UVM 계층의 차이

Xilinx VIP agent는 UVM 가이드에 정의된 UVM agent 자체로 가정하지 않는다.
전용 adapter component를 통해 기존 API를 호출하여 역할을 분리한다.

### 예상값과 RTL 산술 규칙 차이

signed INT8 해석, accumulator 폭, truncation과 saturation 시점을 명시하고
Python 결과와 SystemVerilog predictor를 초기 단계에서 교차 검증한다.

### 구현 순서에 과도하게 종속된 checker

최종 결과 검증과 refill policy 검증을 분리한다. 기능 scoreboard는 tag나
특정 chunk 교체 순서를 결과 매칭 기준으로 사용하지 않는다.

### 종료 조건 불명확

결과 개수, `delivery_last`, operation status와 timeout을 함께 사용하고 UVM
objection은 test가 책임지고 해제한다.

### 디버깅 정보 부족

기본 로그에는 result index, valid mask, expected/actual data와 timestamp를
포함한다. 필요할 때만 refill monitor와 내부 block monitor를 활성화한다.

## 17. 완료 정의

다음 상태가 되면 초기 UVM 전환이 완료된 것으로 판단한다.

1. 기존 smoke 및 64x64 refill 시나리오가 UVM test로 실행된다.
2. CSB stimulus가 sequence에서 Xilinx AXI VIP driver로 직접 전달된다.
3. CACC delivery 결과가 monitor와 scoreboard를 통해 자동 판정된다.
4. 기존 절차형 TB와 UVM TB의 최종 결과가 일치한다.
5. 새로운 layer configuration을 test 또는 sequence 교체만으로 추가할 수 있다.
6. 향후 DDR write monitor를 연결할 analysis 경로가 준비되어 있다.
