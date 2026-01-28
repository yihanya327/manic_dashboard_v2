# UI 设计文档总结

## 文档概览

本文档基于4个 Metrics SQL 模块，设计了完整的 Dashboard UI。

### 模块统计

| 模块 | 功能数量 | API端点 | 状态 |
|------|---------|---------|------|
| 模块1: PnL 概览 | 3 | 5 | ✅ 已实现 |
| 模块2: 用户增长 | 7 | 7 | ⏳ 待实现 |
| 模块3: 定价与胜率 | 7 | 8 | ⏳ 待实现 |
| 模块4: 风险控制 | 6 | 6 | ⏳ 待实现 |
| **总计** | **23** | **26** | - |

---

## 模块1: PnL 概览 (pnl-overview)

### 功能列表

1. **YearlyProgressBar** - 年度进度条
   - 图表类型: Progress Bar + Line Chart
   - 数据来源: `metrics_pnl.sql` 1.1.1-1.1.4
   - API: `/platform/pnl/yearly-progress`, `/platform/pnl/yearly-progress-monthly`

2. **GrossProfitRateChart** - Gross Profit Rate 趋势
   - 图表类型: Composed Chart (Bar + Line)
   - 数据来源: `metrics_pnl.sql` 1.2.1-1.2.3
   - API: `/platform/pnl/gross-profit-rate-trend?period={day|week|month}`

3. **HouseEdgeChart** - House Edge Rate vs 基准线
   - 图表类型: Line Chart + Reference Lines
   - 数据来源: `metrics_pnl.sql` 1.3.1-1.3.3
   - API: `/platform/pnl/house-edge-rate-trend?period={day|week|month}`, `/platform/pnl/house-edge-rate-today`

---

## 模块2: 用户增长 (user-growth)

### 功能列表

1. **DAUTrendChart** - DAU/WAU/MAU 趋势
2. **DAUSegmentChart** - DAU 切片分类（高频/中频/低频）
3. **OrdersPerDAUChart** - 每用户平均订单数
4. **StakePerOrderChart** - 每订单平均金额
5. **OrdersCountChart** - 订单总数趋势
6. **DepositChart** - 存款总额趋势
7. **TurnoverRateChart** - 周转率 (Stake/Deposit)

**数据来源**: `metrics_user_growth.sql` 2.1-2.7

---

## 模块3: 定价与胜率 (pricing-winrate)

### 功能列表

1. **UserWinRateByCountChart** - 按订单数计算的胜率
2. **UserWinRateByStakeChart** - 按金额加权的胜率
3. **WinRateByTimeframeChart** - 按时间段分组的胜率
4. **PayoutRateChart** - Payout 率趋势 + 按倍数分组
5. **IVvsWinRateChart** - IV 值 vs 胜率关系
6. **IVvsGrossProfitChart** - IV 值 vs 毛利润关系
7. **WinRateAlertCard** - 胜率预警系统

**数据来源**: `metrics_pricing_winrate.sql` 3.1-3.7

---

## 模块4: 风险控制 (risk-control)

### 功能列表

1. **IVvsWinRateRiskChart** - IV vs 胜率（风险分析视角）
2. **IVvsGrossProfitRiskChart** - IV vs 毛利润（风险分析视角）
3. **DailyPnLDrawdownChart** - 每日 PnL 与回撤
4. **TopLossDaysTable** - Top 10 亏损天数
5. **LossPercentilesCard** - P95/P99 日亏损分位数
6. **MaximumDrawdownCard** - 最大回撤指标

**数据来源**: `metrics_risk_control.sql` 5.3-5.4

---

## 图表类型分布

- **Line Chart**: 12 个组件
- **Bar Chart**: 5 个组件
- **Composed Chart**: 2 个组件
- **Area Chart**: 2 个组件
- **Stacked Area Chart**: 1 个组件
- **Scatter Plot**: 2 个组件
- **Progress Bar**: 1 个组件
- **Table**: 1 个组件
- **Card**: 3 个组件

---

## 实现状态

### ✅ 已完成 (Phase 1)
- 模块1: PnL 概览 - 所有功能已实现

### ⏳ 待实现
- Phase 2: 模块2 - 用户增长 (高优先级)
- Phase 3: 模块3 - 定价与胜率 (中优先级)
- Phase 4: 模块4 - 风险控制 (中优先级)

---

## 详细文档

请查看 [UI_DESIGN_DOCUMENT.md](./UI_DESIGN_DOCUMENT.md) 获取完整的设计细节，包括：
- ASCII 布局示意图
- 详细的组件说明
- API 端点规范
- 数据格式定义
- 实现指南
