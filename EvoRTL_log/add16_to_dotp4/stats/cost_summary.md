| 阶段 | Duration | Total Tokens | Cost | Verification Time | Peak Memory |
|---|---|---|---|---|---|
| evo-rtl (全流程 TOTAL) | 2755s | 4,586,224 | $0.1063 | 439s | 3505MB (实测容器) |
|   └─ 其中: 编排器自身(不含子代理) | 2755s | 1,762,753 | $0.0227 | — | — |
| mutation (fma线, add16标定) | 753s | 1,766,615 | $0.0340 | 55s | 1246MB (vcf自报) |
|   ├─ baseline验证(修复前,误判FAILED) | — | — | — | — | — |
|   ├─ baseline验证(修复后) | — | — | — | 21s | 1245MB (vcf自报) |
|   ├─ 插bug验证(v0) | — | — | — | 13s | 1246MB (vcf自报) |
|   └─ repair r1验证(REPAIRED) | — | — | — | 21s | 1245MB (vcf自报) |
| plan | 205s | 213,009 | $0.0106 | — | — |
| implement | 622s | 589,140 | $0.0347 | — | — |
| verification (iter_0, dotp4_2lane全量) | 472s | 254,707 | $0.0043 | 384s | 3505MB (实测容器) |
| bug-fix (iter_0) | — | — | — | — | — |

## 内存实测明细
- evo-rtl (全流程 TOTAL): 实测容器峰值=3505MB, 进程RSS和峰值=4975MB, vcf自报=1262MB
- verification (iter_0, dotp4_2lane全量): 实测容器峰值=3505MB, 进程RSS和峰值=4975MB, vcf自报=1262MB

## 备注
- evo-rtl (全流程 TOTAL): token/cost=全流程合计(含子代理); verif time=各次hector求和; Peak Mem=dotp4验证实测容器峰值(内存大头), mutation几次未watch(已跑完无法补测,仅vcf自报~1245MB)
-   └─ 其中: 编排器自身(不含子代理): Step0/文件复制/各节点md/归档等纯编排开销
- mutation (fma线, add16标定): token按session聚合; verif time=3子行求和; 内存为vcf自报(未watch)
-   ├─ baseline验证(修复前,误判FAILED): run目录复用,原日志被覆盖,不可抽
- verification (iter_0, dotp4_2lane全量): Peak Mem为重跑同一验证的watch实测(原iter_0未watch); 求解逻辑/版本一致
- bug-fix (iter_0): iter_0一次通过,未触发
