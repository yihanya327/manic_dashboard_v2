# 新增指标清单总结

## 概述
本文档列出所有需要新增的指标，按照 PRD 的 5 个模块分类。

---

## 模块1：核心PnL概览 (pnl-overview)

### 新增指标（3个）

| 序号 | 指标名称 | 组件名称 | 计算公式 | 数据来源 |
|------|---------|---------|---------|---------|
| 1.1 | 年度Revenue和Stake进度条 | YearlyProgressBar | `Yearly Revenue = 年初至今累计 Revenue`<br>`Yearly Stake = 年初至今累计 Stake`<br>`进度% = (实际值 / 年度目标) * 100%` | `txn` 表 |
| 1.2 | Gross Profit Rate 趋势 | GrossProfitRateChart | `Gross Profit Rate = Gross Profit / Revenue`<br>`Gross Profit = Revenue - 总可变成本`<br>`总可变成本 = Affiliate rebate + User rebate + Gas + Turnkey` | `txn` 表 + `gas_wallet_balance` 表 |
| 1.3 | House Edge Rate vs benchmark | HouseEdgeChart | `House Edge Rate = Gross Profit / Stake`<br>`基准线：8%`<br>`报警阈值：4%` | `txn` 表 + `gas_wallet_balance` 表 |

---

## 模块2：用户增长与行为分析 (user-growth)

### 新增指标（7个）

| 序号 | 指标名称 | 组件名称 | 计算公式 | 数据来源 |
|------|---------|---------|---------|---------|
| 2.1 | DAU 趋势 | DAUTrendChart | `DAU = COUNT(DISTINCT owner)` per day<br>支持：Daily/Weekly/Monthly | `txn` 表 |
| 2.2 | DAU 切片分类 | DAUSegmentChart | `高频：每日下单 >= 5次`<br>`中频：每日下单 2-4次`<br>`低频：每日下单 < 2次` | `txn` 表 |
| 2.3 | orders_per_dau 趋势 | OrdersPerDAUChart | `orders_per_dau = 总下单次数 / DAU`<br>支持：Daily/Weekly/Monthly | `txn` 表 |
| 2.4 | stake_per_order 趋势 | StakePerOrderChart | `stake_per_order = Total Stake / 总下单次数`<br>支持：Daily/Weekly/Monthly | `txn` 表 |
| 2.5 | orders_count 趋势 | OrdersCountChart | `orders_count = COUNT(*)` per period<br>支持：Daily/Weekly/Monthly | `txn` 表 |
| 2.6 | deposit 趋势 | DepositChart | `deposit = SUM(amount)` per period | `deposit` 表 |
| 2.7 | turnover_rate 趋势 | TurnoverRateChart | `turnover_rate = Total Stake / Total Deposit`<br>支持：Daily/Weekly/Monthly | `txn` 表 + `deposit` 表 |

---

## 模块3：定价与胜率 (pricing-winrate)

### 新增指标（7个）

| 序号 | 指标名称 | 组件名称 | 计算公式 | 数据来源 |
|------|---------|---------|---------|---------|
| 3.1 | user_win_rate_by_count | UserWinRateByCountChart | `user_win_rate_by_count = winning_orders_count / total_orders`<br>支持：Hourly/Daily/Weekly/Monthly | `txn` 表 |
| 3.2 | user_win_rate_by_stake | UserWinRateByStakeChart | `user_win_rate_by_stake = winning_stake / total_stake`<br>支持：Hourly/Daily/Weekly/Monthly | `txn` 表 |
| 3.3 | user_win_rate_by_timeframe | UserWinRateByTimeframeTable | `按到期时长（timeframe）分组的用户胜率`<br>呈现：table | `txn` 表 + `position` 表 |
| 3.4 | Payout (by stake 加权平均) | PayoutChart | `Payout = Σ(payout_if_win * stake) / Σ(stake)`<br>`payout_if_win = 1 / premium`<br>支持按multiplier切片 | `txn` 表 |
| 3.5 | IV vs user win rate | IVvsWinRateChart | `IV vs user_win_rate 的关系图表`<br>用于分析高波动时段的影响 | `txn` 表（需要 IV 数据） |
| 3.6 | IV vs gross profit | IVvsGrossProfitChart | `IV vs Gross Profit 的关系图表`<br>用于分析高波动时段的影响 | `txn` 表（需要 IV 数据） |
| 3.7 | 预警系统 | AlertSystem | `预警条件1：win rate偏离基准线`<br>`预警条件2：payout偏离基准线`<br>`House edge验证：1 - win_rate * payout_rate = House_edge_rate`<br>报警方式：TG alert | `txn` 表 |

---

## 模块4：成本与分润能力 (cost-rebate)

### 新增指标（3个）

| 序号 | 指标名称 | 组件名称 | 计算公式 | 数据来源 |
|------|---------|---------|---------|---------|
| 4.1 | Affiliate Rebate | AffiliateRebateChart | `Affiliate Rebate 金额 = 渠道返佣总金额`<br>`Affiliate Rebate 占比 = Rebate金额 / Total Stake` | `affiliate_rebate` 表（需确认） |
| 4.2 | User Rebate/Cashback | UserRebateChart | `User Rebate 金额 = 用户运营成本总金额`<br>`User Rebate 占比 = Rebate金额 / Total Stake` | `user_rebate` 表（需确认） |
| 4.3 | marketing_rebate_cost 趋势 | MarketingRebateCostChart | `marketing_rebate_cost = (Affiliate Rebate + User Rebate) / Total Orders`<br>支持：Daily/Weekly/Monthly | `affiliate_rebate` 表 + `user_rebate` 表（需确认） |

---

## 模块5：Risk Control (risk-control)

### 新增指标（4个）

| 序号 | 指标名称 | 组件名称 | 计算公式 | 数据来源 |
|------|---------|---------|---------|---------|
| 5.1 | price anomaly 检测 | PriceAnomalyDetector | `price anomaly = 价格偏离正常范围`<br>使用 z-score 检测（> 3个标准差） | `feed` 表 |
| 5.2 | payout 调整痕迹 | PayoutAdjustmentTrace | `lambda call/put = 单边暴露下的call/put的lambda值`<br>`vega call/put = 单边暴露下的call/put的vega值`<br>`payout调整痕迹 = 根据lambda/vega调整payout的历史记录` | `payout_adjustment` 表（需确认） |
| 5.3 | 高波动时间段监控 | HighVolatilityMonitor | `高波动时间段 = IV > 阈值的时间段`<br>`监控指标：wr、house edge rate、payout 的跃迁`<br>`iv vs user win rate`<br>`iv vs gross profit` | `txn` 表（需要 IV 数据） |
| 5.4 | 尾部损益分析 | TailLossAnalysis | `Top loss hours/days = 亏损最大的小时/天数`<br>`p95/p99 日亏损 = 95%/99%分位数的日亏损`<br>`最大回撤 = 以平台视角计算的最大回撤` | `txn` 表 |

---

## 指标统计

### 按模块统计

| 模块 | 新增指标数量 | 状态 |
|------|------------|------|
| 模块1：核心PnL概览 | 3个 | ✅ SQL已准备 |
| 模块2：用户增长与行为分析 | 7个 | ✅ SQL已准备 |
| 模块3：定价与胜率 | 7个 | ✅ SQL已准备 |
| 模块4：成本与分润能力 | 3个 | ⚠️ 需要确认返佣表结构 |
| 模块5：Risk Control | 4个 | ⚠️ 需要确认IV数据和payout调整表 |
| **总计** | **24个** | |

### 数据依赖

#### ✅ 已有数据表
- `txn` - 交易表（核心）
- `position` - 持仓表
- `deposit` - 存款表
- `feed` - 价格数据表
- `gas_wallet_balance` - Gas余额表

#### ⚠️ 需要确认的表
- `affiliate_rebate` - 渠道返佣表（模块4）
- `user_rebate` - 用户返佣表（模块4）
- `payout_adjustment` - Payout调整历史表（模块5）

#### ⚠️ 需要确认的数据
- **IV (Implied Volatility) 数据**：
  - 是否存储在 `txn.metadata->>'iv'` 中？
  - 还是需要从外部系统获取？
  - 用于：模块3（IVvsWinRateChart, IVvsGrossProfitChart）、模块5（HighVolatilityMonitor）

---

## 核心计算公式汇总

### PnL 相关
```
Stake = total_received = SUM(ui_amount) WHERE kind = 'open_position'
Revenue = total_received - total_payout
total_payout = SUM(ui_amount) WHERE kind = 'position_result' AND result = 'Won'
Gross Profit = Revenue - 总可变成本
总可变成本 = Affiliate rebate + User rebate + Gas + Turnkey
Gross Profit Rate = Gross Profit / Revenue
House Edge Rate = Gross Profit / Stake
```

### 用户增长相关
```
DAU = COUNT(DISTINCT owner) WHERE kind = 'open_position' per day
orders_per_dau = COUNT(*) / COUNT(DISTINCT owner)
stake_per_order = SUM(ui_amount) / COUNT(*)
turnover_rate = Total Stake / Total Deposit
```

### 胜率相关
```
user_win_rate_by_count = winning_orders_count / total_orders
user_win_rate_by_stake = winning_stake / total_stake
winning_orders_count = COUNT(*) WHERE result = 'Won'
winning_stake = SUM(ui_amount) WHERE result = 'Won'
```

### Payout 相关
```
payout_rate = 1 / premium
weighted_avg_payout = Σ(payout_rate * stake) / Σ(stake)
```

### House Edge 验证
```
House Edge Rate = 1 - user_win_rate * payout_rate
```

---

## 实施优先级

### P0（高优先级）
1. **模块1：核心PnL概览**
   - 1.1 YearlyProgressBar
   - 1.2 GrossProfitRateChart
   - 1.3 HouseEdgeChart

2. **模块5：Risk Control**（部分）
   - 5.1 PriceAnomalyDetector
   - 5.4 TailLossAnalysis

### P1（中优先级）
3. **模块2：用户增长与行为分析**
   - 2.1 DAUTrendChart
   - 2.3 OrdersPerDAUChart
   - 2.4 StakePerOrderChart
   - 2.6 DepositChart
   - 2.7 TurnoverRateChart

4. **模块3：定价与胜率**
   - 3.1 UserWinRateByCountChart
   - 3.2 UserWinRateByStakeChart
   - 3.4 PayoutChart

### P2（低优先级）
5. **模块2：用户增长与行为分析**（剩余）
   - 2.2 DAUSegmentChart
   - 2.5 OrdersCountChart

6. **模块3：定价与胜率**（剩余）
   - 3.3 UserWinRateByTimeframeTable
   - 3.5 IVvsWinRateChart
   - 3.6 IVvsGrossProfitChart
   - 3.7 AlertSystem

7. **模块4：成本与分润能力**
   - 4.1 AffiliateRebateChart
   - 4.2 UserRebateChart
   - 4.3 MarketingRebateCostChart

8. **模块5：Risk Control**（剩余）
   - 5.2 PayoutAdjustmentTrace
   - 5.3 HighVolatilityMonitor

---

## 下一步行动

1. ✅ **已完成**：列出所有新增指标和 SQL 查询公式
2. ⏳ **待确认**：
   - 确认 `affiliate_rebate` 和 `user_rebate` 表的结构
   - 确认 IV 数据的存储位置和格式
   - 确认 `payout_adjustment` 表的结构
3. ⏳ **待实施**：
   - 测试 SQL 查询在数据库中的执行情况
   - 根据实际表结构调整查询
   - 实现前端组件

---

## 参考文档

- 详细 SQL 查询：`NEW_METRICS_SQL_QUERIES.md`
- PRD 重组方案：`MINIMAL_REORGANIZATION_PLAN.md`
- 数据库 Schema：`schema_20260127_210133.json`
