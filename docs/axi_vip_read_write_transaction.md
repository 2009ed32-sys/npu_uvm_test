# AXI VIP Read/Write Transaction 정리

## 1. 문서 목적

이 문서는 renewal 검증환경에서 사용하는 Vivado AXI Verification IP의
read/write transaction 원리와 실행 순서를 정리한다.

현재 검증환경에는 다음 두 AXI VIP가 있다.

| VIP | 설정 | 역할 |
|---|---|---|
| `axi_vip_0` | AXI4-Lite Master, 32-bit | CSB register read/write 생성 |
| `axi_vip_1` | AXI4 Slave Memory, read-only, 32-bit | DUT의 DDR read 요청에 응답 |

따라서 현재 AXI write transaction은 CSB 설정을 위한 AXI4-Lite write이며,
DDR memory VIP는 write channel을 사용하지 않는다.

## 2. AXI VIP transaction의 의미

AXI VIP transaction은 하나의 AXI 요청에 필요한 정보를 묶은 객체다.

대표적으로 다음 정보가 들어간다.

- 요청 종류: read 또는 write
- 주소
- burst 길이와 beat 크기
- burst 종류
- ID와 protection 속성
- write payload
- read/write response

Master agent는 transaction을 받아 실제 `VALID/READY` 신호로 변환한다.

```text
사용자 코드 또는 sequence
        ↓ transaction 생성
AXI VIP master agent
        ↓ driver가 AXI 신호 구동
AXI interface
        ↓ handshake
DUT 또는 AXI slave
```

현재 코드에서는 transaction 객체를 직접 설정하는 대신 AXI VIP가 제공하는
blocking convenience task를 사용한다.

```systemverilog
control_agent.AXI4LITE_WRITE_BURST(...);
control_agent.AXI4LITE_READ_BURST(...);
```

이 task 내부에서는 transaction 생성, driver 전달, response 대기까지 모두
수행한다.

## 3. VIP agent 생성과 시작

VIP agent는 wrapper 내부의 실제 VIP interface와 연결하여 생성한다.

```systemverilog
control_agent = new(
    "Renewal CSB AXI4-Lite master agent",
    u_dut.u_control_vip.inst.IF
);
control_agent.set_agent_tag("CONTROL_MASTER_VIP");
control_agent.set_verbosity(0);
control_agent.start_master();
```

DDR memory 역할의 slave agent도 같은 방식으로 시작한다.

```systemverilog
memory_agent = new(
    "Renewal DDR AXI slave memory agent",
    u_dut.u_memory_vip.inst.IF
);
memory_agent.set_agent_tag("MEMORY_SLAVE_VIP");
memory_agent.set_verbosity(0);
memory_agent.start_slave();
```

`start_master()`와 `start_slave()`를 호출한 뒤에 transaction을 실행해야 한다.

## 4. AXI write transaction 원리

### 4.1 채널 진행 순서

AXI write는 세 채널로 구성된다.

```text
AW channel: write 주소 전달
W channel : write 데이터 전달
B channel : slave의 write response 반환
```

각 handshake 조건은 다음과 같다.

```systemverilog
aw_fire = AWVALID && AWREADY;
w_fire  = WVALID  && WREADY;
b_fire  = BVALID  && BREADY;
```

AW와 W channel은 서로 독립적이므로 다음 순서가 모두 가능하다.

```text
AW handshake → W handshake → B response
W handshake  → AW handshake → B response
AW/W 동시 handshake         → B response
```

AXI4-Lite는 burst를 지원하지 않으므로 transaction 하나에 data beat 하나만
전송한다.

### 4.2 현재 프로젝트의 write task

`tb/renewal_vip_TB.sv`의 CSB write task는 다음 구조다.

```systemverilog
task automatic axi_write32(
    input xil_axi_ulong address,
    input logic [31:0] data
);
    bit [63:0] payload;
    xil_axi_resp_t response;

    payload = 64'd0;
    payload[31:0] = data;

    control_agent.AXI4LITE_WRITE_BURST(
        address,
        3'b000,
        payload,
        response
    );

    if (response != XIL_AXI_RESP_OKAY) begin
        `uvm_fatal("CSB_WRITE", "AXI4-Lite write response was not OKAY")
    end
endtask
```

각 인자의 의미는 다음과 같다.

| 인자 | 의미 |
|---|---|
| `address` | write할 CSB byte address |
| `3'b000` | AXI `AWPROT` 값 |
| `payload` | write data, 현재 하위 32-bit 사용 |
| `response` | 반환된 `BRESP` |

`AXI4LITE_WRITE_BURST()`는 이름에 `BURST`가 있지만 AXI4-Lite 설정에서는
항상 single-beat transaction으로 동작한다.

### 4.3 VIP 내부 처리

AXI VIP의 blocking write task는 내부적으로 다음 순서로 동작한다.

```systemverilog
transaction = wr_driver.create_transaction("WR_BURST");
transaction.set_write_cmd(address, burst, id, length, size);
transaction.set_data_block(payload);
wr_driver.send(transaction);
wr_driver.wait_rsp(transaction);
response = transaction.get_bresp();
```

진행 과정은 다음과 같다.

```text
1. write transaction 객체 생성
2. 주소, 길이, beat 크기 설정
3. write payload 저장
4. write driver에 transaction 전달
5. VIP가 AW/W channel 구동
6. B response가 올 때까지 대기
7. BRESP를 response 변수로 반환
```

따라서 `AXI4LITE_WRITE_BURST()`는 호출 즉시 끝나는 함수가 아니다. `BVALID &&
BREADY` handshake까지 완료된 후 반환되는 blocking task다.

## 5. AXI read transaction 원리

### 5.1 채널 진행 순서

AXI read는 두 채널로 구성된다.

```text
AR channel: read 주소와 요청 정보 전달
R channel : slave가 read data와 response 반환
```

handshake 조건은 다음과 같다.

```systemverilog
ar_fire = ARVALID && ARREADY;
r_fire  = RVALID  && RREADY;
```

AXI4-Lite read는 data beat 하나를 반환한다. AXI4 burst read는 `ARLEN+1`개의
beat를 반환하며 마지막 beat에서 `RLAST=1`이 되어야 한다.

### 5.2 현재 프로젝트의 CSB read task

```systemverilog
task automatic axi_read32(
    input  xil_axi_ulong address,
    output logic [31:0] data
);
    bit [63:0] payload;
    xil_axi_resp_t response;

    payload = 64'd0;

    control_agent.AXI4LITE_READ_BURST(
        address,
        3'b000,
        payload,
        response
    );

    data = payload[31:0];

    if (response != XIL_AXI_RESP_OKAY) begin
        `uvm_fatal("CSB_READ", "AXI4-Lite read response was not OKAY")
    end
endtask
```

각 인자의 의미는 다음과 같다.

| 인자 | 의미 |
|---|---|
| `address` | read할 CSB byte address |
| `3'b000` | AXI `ARPROT` 값 |
| `payload` | VIP가 반환한 read data |
| `response` | 반환된 `RRESP` |

### 5.3 VIP 내부 처리

Blocking read task는 내부적으로 다음 과정을 수행한다.

```systemverilog
transaction = rd_driver.create_transaction("RD_BURST");
transaction.set_read_cmd(address, burst, id, length, size);
rd_driver.send(transaction);
rd_driver.wait_rsp(returned_transaction);
payload = returned_transaction.get_data_block();
response = returned_transaction.get_rresp(0);
```

```text
1. read transaction 객체 생성
2. 주소, 길이, beat 크기 설정
3. read driver에 transaction 전달
4. VIP가 AR channel 구동
5. R channel response가 끝날 때까지 대기
6. read data와 RRESP 추출
```

`AXI4LITE_READ_BURST()`도 `RVALID && RREADY`가 완료된 뒤 반환되는 blocking
task다.

## 6. Response 값

`xil_axi_resp_t`는 AXI response를 표현하는 VIP enum 타입이다.

| 값 | 이름 | 의미 |
|---|---|---|
| `2'b00` | `XIL_AXI_RESP_OKAY` | 정상 완료 |
| `2'b01` | `XIL_AXI_RESP_EXOKAY` | exclusive access 정상 완료 |
| `2'b10` | `XIL_AXI_RESP_SLVERR` | slave 내부 오류 |
| `2'b11` | `XIL_AXI_RESP_DECERR` | 주소 decode 실패 |

현재 CSB task는 `XIL_AXI_RESP_OKAY`만 성공으로 처리한다.

## 7. DDR read transaction 진행 과정

현재 `axi_vip_1`은 AXI read-only slave memory다. DUT의 data/weight read
master가 요청하면 memory VIP가 DDR처럼 응답한다.

```text
CDMA data/weight read master
        ↓ AR request
AXI interconnect
        ↓
axi_vip_1 slave memory
        ↓ R data beats
AXI interconnect
        ↓
CDMA와 CBUF
```

Memory VIP가 반환할 데이터는 시뮬레이션 시작 전에 memory model에 저장한다.

```systemverilog
memory_agent.mem_model.backdoor_memory_write(
    DATA_DDR_BASE + byte_offset,
    write_data,
    4'hF
);
```

`4'hF`는 32-bit data의 네 byte를 모두 쓰겠다는 byte-enable 값이다.

중요하게도 `backdoor_memory_write()`는 AXI AW/W/B channel을 발생시키는
transaction이 아니다. 시뮬레이터가 VIP 내부 memory model을 직접 수정하는
초기화 동작이다.

```text
backdoor_memory_write
    → 버스 handshake 없음
    → DDR 시험 데이터 초기화용

DUT의 DDR read
    → AR/R handshake 발생
    → AXI protocol 검증 대상
```

## 8. UVM virtual sequence에서 사용하는 방법

현재 `renewal_virtual_sequencer`는 두 VIP agent 핸들을 가지고 있다.

```systemverilog
class renewal_virtual_sequencer
    extends uvm_sequencer #(uvm_sequence_item);

    axi_vip_0_mst_t control_agent;
    axi_vip_1_slv_mem_t memory_agent;
endclass
```

향후 sequence는 `p_sequencer`를 통해 VIP를 사용할 수 있다.

```systemverilog
class renewal_smoke_sequence
    extends uvm_sequence #(uvm_sequence_item);

    `uvm_object_utils(renewal_smoke_sequence)
    `uvm_declare_p_sequencer(renewal_virtual_sequencer)

    function new(string name = "renewal_smoke_sequence");
        super.new(name);
    endfunction

    task body();
        bit [63:0] payload;
        xil_axi_resp_t response;

        p_sequencer.memory_agent.mem_model.backdoor_memory_write(
            32'h0100_0000,
            32'h0000_0001,
            4'hF
        );

        payload = 64'd0;
        payload[31:0] = 32'd5;

        p_sequencer.control_agent.AXI4LITE_WRITE_BURST(
            32'h0000_0008,
            3'b000,
            payload,
            response
        );

        if (response != XIL_AXI_RESP_OKAY) begin
            `uvm_fatal("SMOKE_SEQ", "CSB write failed")
        end
    endtask

endclass
```

이 sequence에서 `p_sequencer`는 실제 핀을 직접 구동하지 않는다. 저장된
VIP agent 핸들을 통해 Xilinx VIP driver에게 transaction을 전달한다.

## 9. Protocol 검증과 기능 검증의 차이

AXI VIP는 주로 protocol 동작을 검사한다.

- `VALID/READY` handshake
- payload 안정성
- burst 길이와 `RLAST`
- response와 ID
- AXI protocol 위반

하지만 다음 기능까지 자동으로 검증하는 것은 아니다.

- CSB register 값의 의미가 맞는지
- convolution 결과가 맞는지
- CBUF에 올바른 행렬 성분이 저장됐는지
- 결과 DDR 주소가 설계 의도와 맞는지

이러한 기능은 monitor, reference model, scoreboard에서 별도로 검증해야 한다.

```text
AXI VIP
    → 버스 규격과 transaction 진행 검사

UVM scoreboard
    → DUT의 연산 결과와 설계 기능 검사
```

## 10. 구현 시 주의 사항

1. Master와 slave agent를 시작한 후 transaction을 보내야 한다.
2. Write는 AW와 W handshake가 독립적이라는 점을 유지해야 한다.
3. Blocking task 반환 시점은 요청 시작이 아니라 response 완료 시점이다.
4. `response`를 확인하지 않으면 protocol 오류를 정상 write/read로 오해할 수 있다.
5. `backdoor_memory_write()`를 AXI write transaction으로 해석하면 안 된다.
6. AXI4의 `LEN` 필드는 beat 개수가 아니라 `beat_count-1`이다.
7. AXI4-Lite는 single-beat이므로 burst 길이와 `RLAST`를 사용하지 않는다.
8. VIP protocol PASS와 NPU 연산 결과 PASS는 서로 다른 검증 결과다.

## 11. 현재 프로젝트의 전체 흐름

```text
renewal_uvm_TB
    ├─ control_agent 생성 및 start_master()
    ├─ memory_agent 생성 및 start_slave()
    └─ config_db에 VIP 핸들 저장
                 ↓
renewal_top_env
    └─ config_db에서 VIP 핸들 획득
                 ↓
renewal_virtual_sequencer
    ├─ control_agent
    └─ memory_agent
                 ↓
virtual sequence
    ├─ memory model preload
    ├─ CSB AXI4-Lite write/read
    └─ NPU operation 실행
                 ↓
result monitor → scoreboard
```

이 구조에서는 Xilinx AXI VIP가 AXI driver와 protocol monitor 역할을 맡고,
사용자가 작성하는 UVM 환경은 transaction 시나리오와 NPU 기능 검증에
집중한다.
