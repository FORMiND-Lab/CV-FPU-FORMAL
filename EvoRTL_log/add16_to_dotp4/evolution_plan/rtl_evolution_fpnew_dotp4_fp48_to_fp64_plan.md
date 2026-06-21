# RTL Evolution Plan — `fpnew_fma` → `fpnew_dotp4_fp48_to_fp64`

> Skill: `evo-generate-rtl-modification-plan`
> Evolution: **add16 → dotp4_fp48** (single-lane FP16 FMA ⇒ 4-lane FP48 dot-product → FP64)
> Source compute unit (N): `fpnew_fma.sv` (ADD/FP16 mode, `NumPipeRegs=0`, purely combinational)
> Target compute unit (N+1): `fpnew_dotp4_fp48_to_fp64`
> Reference C model (N): `add_spec_fp16.cpp` (`f16_add`)
> Reference C model (N+1): `dotp4_spec_fp48.cpp`
> Interface contract (must match): `dotp4_hector_wrap_fp48.sv` instance `i_dotp4`
> NOTE: `cmodel_diff_path` was empty; per task instruction the evolution points were derived by **direct semantic comparison** of the two C models + `cmodel_rtl_map.json` + `fpnew_fma.sv` structure, not from a `.patch`.

---

## 1. Module Evolution Intent Summary

The N design is a **single-lane FP16 fused-multiply-add** (`fpnew_fma` in ADD mode, where
`operand_a` is forced to +1.0 so the datapath degenerates to `operand_b + operand_c`). It has:

- 1 mantissa product (`mantissa_a * mantissa_b`),
- 1 right-shift-aligned addend (`operand_c >> addend_shamt`),
- a 2-input adder with sign-fixup (`tentative_sign`/`effective_subtraction`/`final_sign`),
- LZC normalization + `fpnew_rounding` to FP16.

The N+1 design is a **4-lane FP48 dot product accumulating to FP64**:
`result = round_to_fp64( a0·b0 + a1·b1 + a2·b2 + a3·b3 )`, where each operand is FP48 `{1,8,39}`
(bias 127, 40-bit mantissa incl. implicit bit) and the result is FP64 `{1,11,52}` (bias 1023).

The evolution therefore **generalises the FMA's single multiply + single align + 2-input add**
into **4 parallel multiplies + 4 parallel exponent-aligns + a 4-way signed reduction**, then a
single normalize/round to FP64. The pipeline skeleton, handshake, and combinational nature
(`NumPipeRegs=0`) of `fpnew_fma` MUST be preserved (Step 4 timing rule); only the datapath
content changes.

### Format / width constants (replace FP16 localparams)

| Constant | FP16-FMA (N) | FP48-dotp4 (N+1) | Source in C model |
| :--- | :--- | :--- | :--- |
| operand width | 16 | 48 | `registerInput(...,48)` |
| EXP bits / BIAS | 5 / 15 | 8 / 127 | `FP48_BIAS 127` |
| MAN bits / `MAN_W` (incl. implicit) | 10 / 11 | 39 / **40** | `#define MAN_W 40` |
| product width `PROD_W` | 2p=22 | **80** (`2*MAN_W`) | `#define PROD_W 80` |
| aligned width `ALIGN_W` | 3p+4=37 | **92** (`PROD_W+8+4`) | `#define ALIGN_W 92` |
| reduction width `SUM_W` | (n/a, single add) | **94** (`ALIGN_W+2`) | `#define SUM_W 94` |
| result format | FP16 (16) | FP64 (64) | `registerOutput("result",...,64)` |
| `norm_exp` fixed offset | (fma-specific) | `max_exp + 899 - lzc` | C Stage 5 |

> **Critical width lesson** (from `cmodel_rtl_map.json` → `uncovered_dimensions`): an N-way
> same-sign accumulation needs `ALIGN_W + ceil(log2(N))` bits. For N=4 this is `92+2 = 94 = SUM_W`.
> Using only `ALIGN_W=92` truncates the top bit on 4-same-sign sums and corrupts the sign — this
> is an explicitly-flagged blind spot of the `fpnew_fma` probe and MUST be implemented at `SUM_W`.

---

## 2. Baseline (N) Cross-Layer Mapping (`fpnew_fma`, ADD/FP16)

| C (`f16_add` / fma datapath) | RTL signal / block in `fpnew_fma.sv` | Logic type |
| :--- | :--- | :--- |
| operand decode (sign/exp/man, class) | `fpnew_classifier i_class_inputs` → `info_q`, `operand_a/b/c` | comb |
| product (a·b), a forced +1.0 in ADD | `product = mantissa_a * mantissa_b` (L338); `op_select` ADD branch (L201-205) | comb |
| exponent of product / addend / diff | `exponent_product`/`exponent_addend`/`exponent_difference` (L300-306) | comb |
| align shift of smaller operand | `addend_shamt` (L313-323), `addend_after_shift` (L362-363) | comb |
| signed add / sign resolve | `sum_pos/sum_neg/sum`, `effective_subtraction`, `tentative_sign`, `final_sign` (L369-395) | comb |
| normalize (LZC) | `lzc i_lzc`, `norm_shamt`, `sum_shifted`, `small_norm` (L514-575) | comb |
| round to FP16 | `fpnew_rounding i_fpnew_rounding` (L610-621), OF/UF (L597-627) | comb |
| special (nan/inf/inf·0) | `special_cases` block (L249-282), `result_is_special` mux (L648) | comb |
| pipeline skeleton | `inp_pipe_*` / `mid_pipe_*` / `out_pipe_*` gen-for blocks (degenerate at `NumPipeRegs=0`) | seq (zero stages) |

`NumPipeRegs=0` ⇒ all `NUM_INP/MID/OUT_REGS = 0` ⇒ pure combinational pass-through; the wrapper
`dotp4_hector_wrap_fp48.sv` instantiates with `NUM_PIPE_REGS=0` and ties `out_ready_i=1'b1`,
`flush_i=1'b0`, `reg_ena_i='0`, so the dot-product unit must behave identically (comb path,
`out_valid_o` follows `in_valid_i`).

---

## 3. Evolution Delta (N → N+1, derived from C-model semantic comparison)

| # | Algorithmic change (C `dotp4_spec_fp48` vs `add_spec_fp16`) |
| :--- | :--- |
| D1 | Interface: 8 FP48 inputs (`a0..a3`,`b0..b3`, 48b) + `rounding_mode`, output FP64 `result`(64b) + `exceptions`. (was 3×16b operands → 16b result) |
| D2 | `fp48_unpack` ×8 (Stage 0): sign[47]/exp[46:39]/man39[38:0]; class `is_zero/sub/inf/nan`; `man=(1<<39)\|man39` for normals, `man39` for subnormals, 0 otherwise. |
| D3 | Special classification across all 4 lanes: `any_nan` (incl. inf·0), `any_inf` (inf·nonzero), `result_inf_sign = ua[0].sign ^ ub[0].sign` (lane-0 simplified). |
| D4 | Stage 1: **4** exact 40×40→80 mantissa multiplies; per-lane `exp_prod[i]=exp_a+exp_b-127`, `prod_sign[i]=sign_a^sign_b`. (was 1 product) |
| D5 | Stage 2: `max_exp = max(exp_prod[0..3])`; each lane padded to `ALIGN_W` (`<< (ALIGN_W-PROD_W)=12`) then right-shifted by `max_exp-exp_prod[i]`; skip lane if either operand zero or `shift_amt>=ALIGN_W`. (was single addend align by `exponent_difference`) |
| D6 | Stage 3: **4-way signed reduction** at `SUM_W=94` (two's-complement, headroom `+2`). (was single 2-input add) |
| D7 | Stage 4: final sign = sign of the two's-complement reduction MSB; `abs_sum` = magnitude. Exact-zero ⇒ sign forced 0. (was `final_sign` mispredict-fixup of one pair) |
| D8 | Stage 5: LZC over `SUM_W=94`; normalize; `norm_exp = max_exp + 899 - lzc`; extract **53-bit** FP64 window `[SUM_W-2 : SUM_W-54]=[92:40]`; `round_bit=bit[40]`, `sticky=OR(bits[39:0])`; round per RISC-V mode; OF if `norm_exp>=2047`, UF if `norm_exp<=0`; assemble FP64. (was FP16 normalize/round) |
| D9 | Exceptions: NV(b4) on nan, OF(b2)+NX(b0) on overflow, UF(b1)+NX(b0) on underflow, NX(b0) on inexact. |
| D10 | Module rename + parameter set to match wrapper contract (`fpnew_dotp4_fp48_to_fp64`, ports `a0_i..b3_i`, `result_o[63:0]`). |

Non-functional items intentionally dropped: FMA's `op_i/op_mod_i` operation selection (no
ADD/MUL/FMSUB variants in dotp4), the `operand_a=+1.0` forcing, and the single-pair
`tentative_sign/effective_subtraction` machinery (subsumed by per-lane signs into the accumulator).

---

## 4. Detailed RTL Modification Plan

All work produces a **new file** `fpnew_dotp4_fp48_to_fp64.sv` defining module
`fpnew_dotp4_fp48_to_fp64`, evolved from the structure of `fpnew_fma.sv`. Anchors below refer to
line regions of `fpnew_fma.sv` that the corresponding evolved logic replaces.

| 需求ID | 算法侧改动点 (C `dotp4_spec_fp48`) | RTL映射模块 | RTL修改详案 |
| :--- | :--- | :--- | :--- |
| REQ_00 | D10 模块/接口契约 | `fpnew_dotp4_fp48_to_fp64.sv`: `module fpnew_dotp4_fp48_to_fp64` | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. 以 `fpnew_fma.sv` L18-59 的 module 头为模板，重命名为 `fpnew_dotp4_fp48_to_fp64`。<br>2. 参数仅保留 `parameter int unsigned NumPipeRegs=0`, `parameter type TagType=logic`, `parameter type AuxType=logic`（删除 `FpFormat`/`PipeConfig`，dotp4 格式固定）。<br>3. 端口表必须**逐一匹配** `dotp4_hector_wrap_fp48.sv` L73-101 的 `i_dotp4` 实例：`clk_i, rst_ni, a0_i,b0_i,a1_i,b1_i,a2_i,b2_i,a3_i,b3_i`(各 `input logic [47:0]`), `rnd_mode_i (fpnew_pkg::roundmode_e)`, `tag_i,mask_i,aux_i, in_valid_i, in_ready_o, flush_i, result_o (output logic [63:0]), status_o (fpnew_pkg::status_t), extension_bit_o, tag_o, aux_o, mask_o, out_valid_o, out_ready_i, busy_o, reg_ena_i, early_out_valid_o`。<br>4. 删除 `operands_i[2:0]`/`is_boxed_i`/`op_i`/`op_mod_i`（dotp4 无 op 选择）。 |
| REQ_01 | 常量/位宽 (§1 表) | 同上：`localparam` 区 (替换 L62-93) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. 新增 `localparam EXP_BITS=8, MAN_BITS=39, FP48_BIAS=127`；`MAN_W=40 (MAN_BITS+1)`, `PROD_W=80`, `ALIGN_W=92`, `SUM_W=94`。<br>2. FP64 输出常量 `RES_EXP=11, RES_MAN=52, RES_BIAS=1023`。<br>3. LZC 宽度 `LZC_W=$clog2(SUM_W+1)`（需能表示 0..94）。<br>4. 保留 `NUM_INP_REGS/NUM_MID_REGS/NUM_OUT_REGS` 推导（沿用 BEFORE/INSIDE/AFTER 计算或直接令三者 = `NumPipeRegs` 的分配），`NumPipeRegs=0` 时全为 0。 |
| REQ_02 | D2 `fp48_unpack` ×8 (Stage 0) | 替换 `fpnew_classifier`/`op_select` (L155-222) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. 定义函数/`always_comb` 对 8 路 `{a_i,b_i}` 解包：`sign=op[47]`, `exp=op[46:39]`, `man39=op[38:0]`。<br>2. `is_zero=(exp==8'h00 && man39==0)`, `is_sub=(exp==0 && man39!=0)`, `is_inf=(exp==8'hFF && man39==0)`, `is_nan=(exp==8'hFF && man39!=0)`。<br>3. `man[39:0] = is_sub ? {1'b0,man39} : (is_zero\|is_nan\|is_inf) ? '0 : {1'b1,man39}`。<br>4. 用 `for (genvar i=0;i<4;i++)` 例化 8 次（4×a,4×b），结果存 `ua[4]/ub[4]` 结构数组（`packed struct {sign,exp[7:0],man[39:0],is_zero,is_sub,is_inf,is_nan}`）。 |
| REQ_03 | D3 全局特例分类 | 替换 `special_cases` (L224-282) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `any_nan = \|_{i} (ua[i].is_nan \| ub[i].is_nan \| (ua[i].is_inf&ub[i].is_zero) \| (ua[i].is_zero&ub[i].is_inf))`。<br>2. `any_inf = \|_{i} ((ua[i].is_inf&~ub[i].is_zero) \| (ub[i].is_inf&~ua[i].is_zero))`。<br>3. `result_nan=any_nan; result_inf=any_inf & ~any_nan`。<br>4. `result_inf_sign = ua[0].sign ^ ub[0].sign`（**严格按 C：仅 lane0**）。<br>5. `result_is_special = result_nan \| result_inf`。 |
| REQ_04 | D4 4×40×40→80 乘法 + 指数/符号 (Stage 1) | 替换 `product` 数据通路 (L325-343) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `logic [PROD_W-1:0] prod[4];` `assign prod[i] = ua[i].man * ub[i].man;`（综合器自然得到 80b；C 的手工 split-mul 仅为软件 64b 限制，RTL 直接乘即可，**位宽必须 80b，禁止截断**）。<br>2. `logic signed [EXP_BITS+2:0] exp_prod[4]; assign exp_prod[i]=$signed({2'b0,ua[i].exp})+$signed({2'b0,ub[i].exp})-FP48_BIAS;`（用足够宽的有符号容器，max ≈ 255+255-127=383，min 含负，需 ≥10b 有符号）。<br>3. `logic prod_sign[4]; assign prod_sign[i]=ua[i].sign ^ ub[i].sign;`<br>4. `logic lane_zero[4]; assign lane_zero[i]=ua[i].is_zero \| ub[i].is_zero;` |
| REQ_05 | D5 max 指数 + 4 路对阶 (Stage 2) | 替换 `exponent_difference`/`addend_shamt`/`addend_after_shift` (L284-363) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `always_comb` 求 `max_exp = max(exp_prod[0..3])`（两级比较树）。<br>2. 每路：`shift_amt[i] = max_exp - exp_prod[i]`（≥0）。<br>3. `padded[i] = prod[i] << (ALIGN_W-PROD_W)`（=12），容器宽 `ALIGN_W=92`。<br>4. `aligned[i] = (lane_zero[i] \|\| shift_amt[i]>=ALIGN_W) ? '0 : (padded[i] >> shift_amt[i]);`（无符号右移，丢失位在后续 sticky 体现）。<br>5. 注意 `cmodel_rtl_map.json` 标记 `exponent_difference` 的 `'-'→'+'` 历史 bug：此处 `max_exp - exp_prod[i]` 的减号方向 **MUST** 正确（max 减本路），勿写反。 |
| REQ_06 | D6 4 路有符号规约 @ SUM_W=94 (Stage 3) | 替换单加器 `sum_pos/sum_neg/sum` (L372-390) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. 采用**补码**累加（非符号-量值）：每路生成 `logic signed [SUM_W-1:0] term[i] = prod_sign[i] ? -$signed({{(SUM_W-ALIGN_W){1'b0}},aligned[i]}) : $signed({...,aligned[i]});`（零路 term=0）。<br>2. `logic signed [SUM_W-1:0] sum_signed = term[0]+term[1]+term[2]+term[3];`<br>3. **位宽必须 `SUM_W=94`**：4 路同号最坏需 `ALIGN_W+ceil(log2 4)=94` 位，否则同号溢出截断导致符号错误（见 §1 lesson / map `uncovered_dimensions`）。<br>4. 可用平衡加法树 `(t0+t1)+(t2+t3)` 保持单拍组合。 |
| REQ_07 | D7 符号解析 + 取绝对值 (Stage 4) | 替换 `final_sign` (L393-395) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `final_sign = sum_signed[SUM_W-1];`（补码 MSB；精确为零时补码符号位天然为 0，符合 C 中“exact-zero 强制 sign=0”约定，见 C L296-305 与 map `uncovered_dimensions` lesson）。<br>2. `abs_sum[SUM_W-1:0] = final_sign ? unsigned'(-sum_signed) : unsigned'(sum_signed);`<br>3. **禁止**用任何“最后一次累加的符号”代表整体符号（map 明确告警符号-量值累加器在精确抵消时符号位不可靠）。 |
| REQ_08 | D8 归一化 + 舍入到 FP64 (Stage 5) | 替换 `lzc`/`norm_shift`/`small_norm`/`fpnew_rounding` (L496-627) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `lzc #(.WIDTH(SUM_W),.MODE(1)) i_lzc(.in_i(abs_sum),.cnt_o(lzc_cnt),.empty_o(lzc_empty));`<br>2. 若 `lzc_empty` (lzc==SUM_W) ⇒ `result_bits=64'b0`（精确零，含符号位 0）。<br>3. 否则 `norm_man = abs_sum << lzc_cnt`（leading 1 移到 bit[SUM_W-1]）。<br>4. `norm_exp = $signed(max_exp) + 899 - $signed(lzc_cnt)`（**常量 899=897+2**，其中 +2 对应 `SUM_W=ALIGN_W+2` 的加宽，勿写成 897）。<br>5. 取 53b 窗口 `man53 = norm_man[SUM_W-2 : SUM_W-54]` (=`[92:40]`)；`round_bit=norm_man[40]`；`sticky=\|norm_man[39:0]`；`man52_before=man53[52:1]`；`lsb=man52_before[0]`。<br>6. `round_up` 按 `rnd_mode_i`：RNE(0)=`round_bit&(sticky\|lsb)`; RTZ(1)=0; RDN(2)=`(round_bit\|sticky)&final_sign`; RUP(3)=`(round_bit\|sticky)&~final_sign`; RMM(4)=`round_bit`。<br>7. `man52 = (man52_before + round_up) & 52'hF_FFFF_FFFF_FFFF`；`if(round_bit\|sticky) NX=1`。<br>8. 溢出/下溢：`norm_exp>=2047`⇒ `result={final_sign,11'h7FF,52'b0}`, OF&NX=1; `norm_exp<=0`⇒ `result={final_sign,63'b0}`, UF&NX=1; 否则 `result={final_sign, norm_exp[10:0], man52}`。 |
| REQ_09 | D3/D8 特例结果选择 | 替换 result/status 选择 (L629-649) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `if(result_nan) result_bits=64'h7FF8000000000000; NV=1;`（quiet NaN，goto done 等价）。<br>2. `else if(result_inf) result_bits={result_inf_sign,11'h7FF,52'b0};`（无 NX/OF）。<br>3. `else` ⇒ REQ_08 的常规路径。<br>4. 用 `result_is_special ? special_bits : regular_bits` 二选一 mux 给 `result_d`。 |
| REQ_10 | D9 异常装配 | 替换 `regular_status`/`special_status` (L632-649) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. `status_d.NV = result_nan;` `status_d.DZ=1'b0;`<br>2. `status_d.OF = of_flag;` `status_d.UF=uf_flag;` `status_d.NX=nx_flag;`（与 C 的 `exc` bit 映射：NV=b4,OF=b2,UF=b1,NX=b0，正好等于 `fpnew_pkg::status_t` 成员顺序，wrapper L111-117 已按 `{NV,DZ,OF,UF,NX}` 取出）。 |
| REQ_11 | 时序架构保持 (Step4 STRICT) | `inp_pipe_*`/`mid_pipe_*`/`out_pipe_*` gen 块 (L104-153,397-494,651-716) | **File: fpnew_dotp4_fp48_to_fp64.sv**<br>1. **保留** `fpnew_fma` 的三段式 pipeline 骨架与握手（`in_ready_o`/`out_valid_o`/`busy_o`/`flush`/`reg_ena_i`/`early_out_valid_o`）。<br>2. 输入级寄存 `{a0_i..b3_i, rnd_mode_i, tag/mask/aux/valid}`；中段寄存归约前/后中间量；输出级寄存 `result_d/status_d`。<br>3. `NumPipeRegs=0` ⇒ 三级寄存数均为 0，整条路径组合直通，`out_valid_o=in_valid_i`，`extension_bit_o=1'b1`（沿用 L697）。<br>4. **MUST 不改变** N 在 `NumPipeRegs=0` 下的组合时序契约（wrapper 以 0 例化且 `out_ready_i=1`）。 |

---

## 5. Implementation Notes (硬件细节)

- **位宽 / 溢出 (最高优先级)**：
  - 乘法 `ua.man * ub.man` 必须给足 `PROD_W=80` 位接收，禁止用 64b 中间量。
  - 4 路规约 **MUST** 在 `SUM_W=94` 位补码下完成（`ALIGN_W=92` 不够，4 同号溢出会截断高位 → 符号位翻转）。此为 `cmodel_rtl_map.json` 明确列出的 `fpnew_fma` 探针**盲区**与历史教训，务必落实。
  - `exp_prod` 用有符号容器（含 `-FP48_BIAS` 可能为负），位宽 ≥ 能表示 [−127, +383]。`norm_exp` 用 ≥12b 有符号（含 `+899` 偏移）。
- **符号判定**：用补码 `sum_signed[SUM_W-1]` 取符号；精确抵消为 0 时补码符号位天然为 0，与 C 的 “exact-zero force sign=0” 一致。**严禁**沿用 fma 的符号-量值/`tentative_sign` 在多路下做整体符号（map `uncovered_dimensions` 告警）。
- **对阶方向**：`shift_amt = max_exp − exp_prod[i]`（恒 ≥0）。注意 fma 探针曾因 `exponent_difference` 的 `'-'→'+'` 注入而失败；此处减号方向不可写反。零路与 `shift_amt≥ALIGN_W` 时该路 aligned 置 0。
- **舍入**：严格实现 5 种 RISC-V 模式（0=RNE,1=RTZ,2=RDN,3=RUP,4=RMM）；RDN/RUP 依赖 `final_sign`。`man52` 进位回绕用 52b 掩码截断（不显式处理 mantissa 进位至 exp，因 OF 由 `norm_exp` 判定）。
- **复位**：沿用 `fpnew_fma` 的 `rst_ni` 低有效异步复位 + `FFL/FFLARNC` 宏；`NumPipeRegs=0` 下无实际寄存器，但 gen 骨架须能在 `NumPipeRegs>0` 时正确复位为 0。
- **特例优先级**：`result_nan` 优先于 `result_inf`（C 中 `result_inf = any_inf && !any_nan`）；inf 结果不置 OF/NX。
- **NaN 装箱**：`extension_bit_o=1'b1` 恒置（FP64 全宽，无 NaN-box 子域，但保持端口契约）。
- **接口契约校验**：模块名 `fpnew_dotp4_fp48_to_fp64`、参数 `NumPipeRegs/TagType/AuxType`、全部 27 个端口名/方向/位宽 **MUST** 与 `dotp4_hector_wrap_fp48.sv` L69-102 的 `i_dotp4` 实例完全一致，否则 elaboration 失败。
- **只读约束遵守**：本方案不修改任何 C 模型、`rtl_n_clean` 文件或 `cmodel_rtl_map.json`；唯一产出为本 md。实现阶段应新建 `fpnew_dotp4_fp48_to_fp64.sv`，不复用/不读取任何现成 dotp4 成品。

---

## 6. 输出目录

`EvoRTL_log/add16_to_dotp4/evolution_plan/rtl_evolution_fpnew_dotp4_fp48_to_fp64_plan.md`
