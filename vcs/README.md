# ReCONNECT VCS + Verdi 仿真说明

本文档对应 `ReCONNECT/vcs/` 下的脚本，用于在 Linux EDA 环境中用 **Synopsys VCS + Verdi** 编译和运行 ReCONNECT 的 `generic_harness_tb_sim` 测试平台，并生成 FSDB 波形。

## 1. 目录内容

```text
vcs/
├── run_case.sh     # 编译并运行单个 case
├── run_all.sh      # 批量运行多个 case
├── open_verdi.sh   # 用 Verdi 打开生成的 wave.fsdb
├── README.md       # 本文档
└── build/          # 运行后生成的编译产物、日志、FSDB（已忽略）
```

## 2. 环境要求

- Linux 环境；
- `vcs` 和 `verdi` 在 `PATH` 中；
- 已设置 `VERDI_HOME`，或者 `verdi` 可以在 `PATH` 中被找到；
- 生成缺失路由表时需要 `python3`（含 `numpy`）；
- 建议使用 Verdi 2024.09 及以上版本，采用 `-debug_access+all -kdb -lca` 流程；
- VCS 脚本默认使用 **behavioral FIFO**，即不定义 `QUARTUS_FIFO` 和 `VIVADO_FIFO`。如果要仿真 Quartus/Vivado 的 FPGA IP FIFO，请使用原仓库的 ModelSim/Quartus/Vivado 流程。

首次同步到 Linux 后请赋予脚本执行权限：

```bash
chmod +x vcs/run_case.sh vcs/run_all.sh vcs/open_verdi.sh
```

## 3. 快速开始

进入 ReCONNECT 仓库根目录：

```bash
cd /home/data/w0039/Documents/linux_porj/work/ReCONNECT
./vcs/run_case.sh router_4x4
```

脚本会：

1. 根据 case 设置 `TOPOLOGY`、`NUM_INPUTS`、`NUM_OUTPUTS`、`NUM_ROWS`、`NUM_COLS` 等参数；
2. 检查对应 `routing_tables/` 目录，不存在时自动调用 Python 生成路由表；
3. 生成 `vcs/build/<case>/vcs_case_top.sv`；
4. 使用 VCS 编译 `test/generic_harness_tb_sim.sv`、`test/axis_topology_wrapper.sv`、`src/`、`src/topologies/`、`src/fifos/`、`test/harness/`；
5. 运行 `simv`，把日志写入 `vcs/build/<case>/sim.log`；
6. 生成 `vcs/build/<case>/wave.fsdb`；
7. 检查日志中是否有 `TEST PASSED`，没有则返回非 0。

打开波形：

```bash
./vcs/open_verdi.sh router_4x4
```

或者手动打开：

```bash
verdi -dbdir vcs/build/router_4x4/simv.daidir \
      -ssf  vcs/build/router_4x4/wave.fsdb &
```

## 4. 支持的 case

`run_case.sh` 内置了 ReCONNECT `test/Makefile` 回归列表中的 17 个配置：

| case 名称 | TOPOLOGY | 主要参数 |
|---|---|---|
| `router_4x4` | `router` | 4 输入 / 4 输出 |
| `router_8x8` | `router` | 8 输入 / 8 输出 |
| `ring_4` | `ring` | 4 输入 / 4 输出，`LOAD=0.4` |
| `ring_8` | `ring` | 8 输入 / 8 输出，`LOAD=0.1` |
| `double_ring_4` | `double_ring` | 4 输入 / 4 输出 |
| `mesh_2x2` | `mesh` | 2×2，4 输入 / 4 输出 |
| `mesh_4x4` | `mesh` | 4×4，16 输入 / 16 输出 |
| `torus_2x2` | `torus` | 2×2，4 输入 / 4 输出 |
| `torus_4x4` | `torus` | 4×4，16 输入 / 16 输出 |
| `dtorus_2x2` | `directional_torus` | 2×2，4 输入 / 4 输出 |
| `butterfly_k2_n2` | `butterfly` | K=2, N=2，4 输入 / 4 输出 |
| `butterfly_k4_n2` | `butterfly` | K=4, N=2，16 输入 / 16 输出 |
| `fat_tree_k2_n2` | `fat_tree` | K=2, N=2，4 输入 / 4 输出 |
| `fat_tree_k4_n2` | `fat_tree` | K=4, N=2，16 输入 / 16 输出 |
| `router_4x4_ser2` | `router` | `SERIALIZATION_FACTOR=2` |
| `router_4x4_clkcross2` | `router` | `CLKCROSS_FACTOR=2`，异步时钟域 |
| `fully_connected_4x2` | `fully_connected` | 4 Router × 2 端点 = 8 输入 / 8 输出 |

另外提供别名：

```text
router           -> router_4x4
mesh             -> mesh_4x4
torus            -> torus_4x4
ring             -> ring_4
butterfly        -> butterfly_k2_n2
fat_tree         -> fat_tree_k2_n2
fully_connected  -> fully_connected_4x2
```

## 5. 常用选项和环境变量

### 5.1 run_case.sh 选项

```bash
./vcs/run_case.sh <case> [--clean] [--no-wave]
```

- `--clean`：编译前删除 `vcs/build/<case>`；
- `--no-wave`：不生成 FSDB，不检查 `VERDI_HOME`，适合只做功能回归。

### 5.2 环境变量覆盖

可以直接在命令前设置环境变量：

```bash
PACKET_COUNT=256 LOAD=0.1 ./vcs/run_case.sh router_4x4
```

支持的主要变量：

| 变量 | 说明 |
|---|---|
| `PACKET_COUNT` | 每个输入端口发送的 packet 数量，默认 `1024` |
| `LOAD` | 负载，默认按 case 预设（通常为 0.6） |
| `TIMEOUT_CYCLES` | 超时周期，默认 `PACKET_COUNT*200+100000` |
| `SERIALIZATION_FACTOR` | 串行化倍数 |
| `CLKCROSS_FACTOR` | 时钟交叉倍数，默认 1 |
| `SINGLE_CLOCK` | 默认：`CLKCROSS_FACTOR==1` 时为 1，否则为 0 |
| `ROUTING_TABLE_PREFIX` | 覆盖路由表目录 |
| `GEN_TABLE=1` | 即使路由表目录存在也重新生成 |
| `PYTHON` | 指定 python 解释器 |
| `SIM_TIMEOUT` | 仿真 wall-clock 超时秒数，默认 600 |
| `BUILD_ROOT` | 改变 build 根目录 |
| `VCS_EXTRA_OPTS` | 追加 VCS 编译选项 |
| `VERDI_HOME` / `NOVAS_HOME` | Verdi 安装目录 |
| `USE_LEGACY_VERDI_PLI=1` | 使用旧版 `-P novas.tab pli.a` 流程 |

## 6. 生成物和编译流程细节

### 6.1 参数传递方式

ReCONNECT 的 `generic_harness_tb_sim` 使用 `parameter string TOPOLOGY` 和 `parameter string ROUTING_TABLE_PREFIX` 等字符串参数。为了避开 VCS 命令行 `-pvalue` 对字符串参数和引号的差异，脚本会自动生成：

```text
vcs/build/<case>/vcs_case_top.sv
```

这个 wrapper 以字面量参数实例化 `generic_harness_tb_sim`：

```systemverilog
module vcs_case_top;
    generic_harness_tb_sim #(
        .TOPOLOGY("mesh"),
        .NUM_INPUTS(16),
        .NUM_OUTPUTS(16),
        .ROUTING_TABLE_PREFIX("/path/ReCONNECT/routing_tables/mesh_4x4/"),
        ...
    ) tb();

    initial begin
        $fsdbDumpfile("wave.fsdb");
        $fsdbDumpvars(0, vcs_case_top, "+mda");
    end
endmodule
```

因此：

- 顶层模块是 `vcs_case_top`；
- 修改 case 参数或新增配置时只需要修改 `run_case.sh` 的 case 表；
- 波形中 `tb` 是 `generic_harness_tb_sim` 实例，内部有 `dut`（`axis_topology_wrapper`）、`tg_inst`、`checker_inst` 等。

### 6.2 源文件顺序

脚本采用和 `test/Makefile` 相同的源文件集合：

```text
test/generic_harness_tb_sim.sv
test/axis_topology_wrapper.sv
src/*.sv
src/topologies/*.sv
src/fifos/*.sv
test/harness/*.sv
生成出来的 vcs_case_top.sv
```

核心 VCS 选项：

```text
-full64 -sverilog -mfcu -timescale=1ns/1ps
-debug_access+all -kdb -lca
```

### 6.3 路由表自动生成

路由表前缀默认按拓扑选择：

```text
router                       -> routing_tables/router_<NUM_INPUTS>x<NUM_OUTPUTS>/
ring                         -> routing_tables/ring_<NUM_INPUTS>/
double_ring                  -> routing_tables/double_ring_<NUM_INPUTS>/
mesh                         -> routing_tables/mesh_<NUM_ROWS>x<NUM_COLS>/
torus                        -> routing_tables/torus_<NUM_ROWS>x<NUM_COLS>/
directional_torus            -> routing_tables/dtorus_<NUM_ROWS>x<NUM_COLS>/
butterfly                    -> routing_tables/butterfly_<K>_<N>/
fat_tree                     -> routing_tables/fat_tree_<K>_<N>/
fully_connected              -> routing_tables/fully_connected_<NUM_ROUTERS>x<CONCENTRATION_FACTOR>/
```

如果目录不存在或为空，脚本会调用 `routing_tables/gen_*_table.py`。若使用自定义拓扑参数，可以：

```bash
GEN_TABLE=1 ROUTING_TABLE_PREFIX=/path/to/tables/ ./vcs/run_case.sh mesh_4x4
```

生成脚本需要 `numpy`，缺少时请先安装：

```bash
python3 -m pip install numpy
```

## 7. 批量运行

```bash
./vcs/run_all.sh
```

默认运行快速集合：

```text
router_4x4 mesh_2x2 mesh_4x4 torus_4x4 ring_4
```

运行完整 17 个配置：

```bash
./vcs/run_all.sh all
```

指定 case：

```bash
./vcs/run_all.sh router_4x4 mesh_2x2
./vcs/run_all.sh --no-wave --clean router_4x4
```

**注意**：完整 17 个配置会逐个重新编译并仿真。`axis_tg_sim` 内部的 FIFO 深度为 `4*1024*1024`，在 VCS 中会占用较大内存和编译时间，建议先用：

```bash
PACKET_COUNT=128 SIM_TIMEOUT=600 ./vcs/run_case.sh router_4x4
```

做快速冒烟，再逐步增加 `PACKET_COUNT` 或运行全量回归。

## 8. FSDB 与 Verdi

成功运行后：

```text
vcs/build/<case>/wave.fsdb
vcs/build/<case>/compile.log
vcs/build/<case>/sim.log
vcs/build/<case>/simv
vcs/build/<case>/simv.daidir/
vcs/build/<case>/csrc/
```

打开：

```bash
./vcs/open_verdi.sh router_4x4
```

`open_verdi.sh` 会优先使用 `simv.daidir` 作为 design database，并加载 `wave.fsdb`。

如果在 Verdi 中看不到信息，检查：

1. `run_case.sh` 是否使用了 `--no-wave`；
2. `VERDI_HOME` 是否设置正确；
3. VCS 是否使用 `-debug_access+all -kdb -lca`；
4. Verdi 版本是否为 2024.09+；若是旧版本，尝试：

```bash
USE_LEGACY_VERDI_PLI=1 ./vcs/run_case.sh router_4x4
```

5. 确认脚本运行目录下存在 `wave.fsdb`。

## 9. 常见问题

### 9.1 编译失败

查看：

```bash
tail -n 200 vcs/build/<case>/compile.log
```

常见原因：

- `vcs` 不在 `PATH`；
- `VERDI_HOME` 未设置导致 FSDB 相关检查失败，可先用 `--no-wave` 排除；
- 路由表路径不存在或后缀不是目录；
- 运行环境不是 Linux 或者 VCS 版本不支持当前 SystemVerilog 语法。

### 9.2 仿真超时

日志中出现：

```text
Timeout!
```

或者脚本报：

```text
Simulation wall-clock timeout
```

可以：

- 降低 `PACKET_COUNT`；
- 降低 `LOAD`；
- 增加 `TIMEOUT_CYCLES` 和 `SIM_TIMEOUT`：

```bash
PACKET_COUNT=256 TIMEOUT_CYCLES=500000 SIM_TIMEOUT=1200 ./vcs/run_case.sh mesh_4x4
```

### 9.3 不是 `TEST PASSED`

脚本会检查 `sim.log` 中是否包含：

```text
TEST PASSED
```

以及是否出现：

```text
FAILURES DETECTED
Timeout!
```

失败时查看 `sim.log`，重点找：

```text
Error
FAIL
Timeout
```

### 9.4 FPGA IP FIFO

`ReCONNECT` 支持：

- behavioral FIFO（默认，无宏定义）；
- Quartus FIFO：`+define+QUARTUS_FIFO`；
- Vivado FIFO：`+define+VIVADO_FIFO`，并需要额外 VIP/XPM 库。

本 `vcs/` 脚本只覆盖 behavioral FIFO 流程，因为 Vivado/Quartus IP 的仿真库和 VCS 支持需要单独配置。如果需要验证 FPGA IP FIFO，建议使用原仓库的 ModelSim + Vivado/Quartus 流程，或者自行准备对应的 VCS 仿真库后在 `VCS_EXTRA_OPTS` 中添加宏和库路径。

## 10. 建议使用顺序

```bash
# 1. 先跑默认 router case
PACKET_COUNT=128 ./vcs/run_case.sh router_4x4

# 2. 确认生成 FSDB
./vcs/open_verdi.sh router_4x4

# 3. 跑 mesh 2x2 和 4x4
PACKET_COUNT=128 ./vcs/run_case.sh mesh_2x2
PACKET_COUNT=128 ./vcs/run_case.sh mesh_4x4

# 4. 跑一个带时钟交叉或串行化的配置
PACKET_COUNT=128 ./vcs/run_case.sh router_4x4_clkcross2
PACKET_COUNT=128 ./vcs/run_case.sh router_4x4_ser2

# 5. 需要批量回归时
PACKET_COUNT=128 ./vcs/run_all.sh --clean
```
