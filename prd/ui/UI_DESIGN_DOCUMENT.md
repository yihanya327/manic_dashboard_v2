# Dashboard UI 设计文档

**版本**: 1.0  
**创建日期**: 2026-01-28  
**最后更新**: 2026-01-28  
**基于**: metrics_pnl.sql, metrics_pricing_winrate.sql, metrics_user_growth.sql, metrics_risk_control.sql

## 文档概述

本文档详细描述了基于4个 Metrics SQL 模块的 Dashboard UI 设计：
1. **模块1: PnL 概览** (pnl-overview) - 核心财务指标
2. **模块2: 用户增长** (user-growth) - 用户行为分析
3. **模块3: 定价与胜率** (pricing-winrate) - 定价策略分析
4. **模块4: 风险控制** (risk-control) - 风险监控与分析

每个模块包含：
- 视图布局示意图（ASCII 图表）
- 功能列表（组件名称、图表类型、数据来源）
- API 端点映射
- 详细说明

---

## 目录

1. [整体布局](#整体布局)
2. [模块1: PnL 概览 (pnl-overview)](#模块1-pnl-概览)
3. [模块2: 用户增长 (user-growth)](#模块2-用户增长)
4. [模块3: 定价与胜率 (pricing-winrate)](#模块3-定价与胜率)
5. [模块4: 风险控制 (risk-control)](#模块4-风险控制)
6. [API 端点映射](#api-端点映射)
7. [图表类型说明](#图表类型说明)

---

## 整体布局

### 导航结构

```
Dashboard
├── Overview (现有)
├── Analytics (现有)
├── Risk (现有)
├── Users (现有)
├── Mode (现有)
├── Leverage (现有)
└── PnL Overview (新增) ⭐
    ├── 年度进度
    ├── Gross Profit Rate
    └── House Edge Rate
└── User Growth (新增) ⭐
    ├── DAU 趋势
    ├── DAU 切片
    ├── Orders per DAU
    ├── Stake per Order
    ├── Orders Count
    ├── Deposit
    └── Turnover Rate
└── Pricing & Winrate (新增) ⭐
    ├── Win Rate by Count
    ├── Win Rate by Stake
    ├── Win Rate by Timeframe
    ├── Payout Rate
    ├── IV vs Win Rate
    ├── IV vs Gross Profit
    └── Win Rate Alert
└── Risk Control (新增) ⭐
    ├── IV vs Win Rate
    ├── IV vs Gross Profit
    ├── Daily PnL with Drawdown
    └── Risk Metrics
```

---

## 模块1: PnL 概览 (pnl-overview)

### 视图布局示意图

```
┌─────────────────────────────────────────────────────────────────┐
│  PnL Overview Dashboard                                          │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ Financial Stats (3 Cards)                                 │  │
│  │ ┌──────────┐  ┌──────────┐  ┌──────────┐                │  │
│  │ │Total Vol │  │Total Payout│ │Net Income│                │  │
│  │ │$XXX,XXX │  │$XXX,XXX   │  │$XXX,XXX  │                │  │
│  │ └──────────┘  └──────────┘  └──────────┘                │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 1.1 Yearly Progress Bar                                   │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Yearly Stake Progress                                │  │  │
│  │ │ ████████████░░░░░░░░░░ XX% ($XXX,XXX / $62,897,715) │  │  │
│  │ │                                                       │  │  │
│  │ │ Yearly Revenue Progress                               │  │  │
│  │ │ ████████░░░░░░░░░░░░░░ XX% ($XXX,XXX / $5,031,817)  │  │  │
│  │ │                                                       │  │  │
│  │ │ Monthly Trend Chart (Line Chart)                     │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  Stake ────                          │          │  │  │
│  │ │    │  Revenue ─ ─ ─                       │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 1.2 Gross Profit Rate Chart                               │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Day] [Week] [Month]  [Date Range Selector]         │  │  │
│  │ │                                                       │  │  │
│  │ │ Composed Chart:                                      │  │  │
│  │ │  - Bars: Revenue, Variable Costs, Gross Profit      │  │  │
│  │ │  - Line: Gross Profit Rate %                         │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ █ Revenue                           │          │  │  │
│  │ │    │ ▓ Costs                             │          │  │  │
│  │ │    │ ░ Gross Profit                      │          │  │  │
│  │ │    │ ──── Gross Profit Rate %            │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 1.3 House Edge Rate Chart                                 │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Today's Summary (4 Cards)                            │  │  │
│  │ │ ┌──────┐ ┌──────┐ ┌──────┐ ┌──────┐               │  │  │
│  │ │ │Rate  │ │Stake │ │Profit│ │Alert │               │  │  │
│  │ │ │17.09%│ │$6,425│ │$1,098│ │  ❌  │               │  │  │
│  │ │ └──────┘ └──────┘ └──────┘ └──────┘               │  │  │
│  │ │                                                       │  │  │
│  │ │ [Day] [Week] [Month]  [Date Range Selector]         │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart with Reference Lines:                     │  │  │
│  │ │  - House Edge Rate % (Purple Line)                  │  │  │
│  │ │  - Benchmark: 8% (Green Dashed Line)                │  │  │
│  │ │  - Alert Threshold: 4% (Red Dashed Line)             │  │  │
│  │ │  - Alert Points (Red Dots)                           │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  ──── 8% Benchmark                  │          │  │  │
│  │ │    │  ─ ─ ─ 4% Alert Threshold           │          │  │  │
│  │ │    │  ──── House Edge Rate               │          │  │  │
│  │ │    │  ● Alert Points                     │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ Stake by Mode (Table) - 复用现有组件                      │  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ Gross Profit by Mode (Table) - 复用现有组件                │  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
└─────────────────────────────────────────────────────────────────┘
```

### 功能列表

| 功能ID | 组件名称 | 图表类型 | 数据来源 | 说明 |
|--------|---------|---------|---------|------|
| 1.1 | YearlyProgressBar | Progress Bar + Line Chart | `metrics_pnl.sql` 1.1.1-1.1.4 | 年度 Stake 和 Revenue 进度条，带月度趋势图 |
| 1.2 | GrossProfitRateChart | Composed Chart (Bar + Line) | `metrics_pnl.sql` 1.2.1-1.2.3 | Gross Profit Rate 趋势，支持 Day/Week/Month |
| 1.3 | HouseEdgeChart | Line Chart + Reference Lines | `metrics_pnl.sql` 1.3.1-1.3.3 | House Edge Rate vs 基准线，带警报 |

### API 端点

- `GET /platform/pnl/yearly-progress` - 年度进度数据
- `GET /platform/pnl/yearly-progress-monthly` - 年度进度月度分解
- `GET /platform/pnl/gross-profit-rate-trend?period={day\|week\|month}` - Gross Profit Rate 趋势
- `GET /platform/pnl/house-edge-rate-trend?period={day\|week\|month}` - House Edge Rate 趋势
- `GET /platform/pnl/house-edge-rate-today` - 今日 House Edge Rate

---

## 模块2: 用户增长 (user-growth)

### 视图布局示意图

```
┌─────────────────────────────────────────────────────────────────┐
│  User Growth Dashboard                                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.1 DAU Trend Chart                                       │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: DAU/WAU/MAU over time                    │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  DAU ────                           │          │  │  │
│  │ │    │  WAU ─ ─ ─                          │          │  │  │
│  │ │    │  MAU ─ · ─ ·                        │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.2 DAU Segment Chart                                      │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Stacked Area Chart:                                 │  │  │
│  │ │  - High Frequency (>=5 orders/day)                  │  │  │
│  │ │  - Medium Frequency (2-4 orders/day)                │  │  │
│  │ │  - Low Frequency (<2 orders/day)                     │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ █ High                              │          │  │  │
│  │ │    │ ▓ Medium                            │          │  │  │
│  │ │    │ ░ Low                               │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.3 Orders Per DAU Chart                                  │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: Orders per DAU/WAU/MAU                   │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  Orders/DAU ────                    │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.4 Stake Per Order Chart                                 │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: Average stake per order                  │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  $/Order ────                        │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.5 Orders Count Chart                                    │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Bar Chart: Total orders count                        │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ █ █ █ █ █ █ █ █ █ █                │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.6 Deposit Chart                                         │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Area Chart: Total deposit amount                     │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓ │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 2.7 Turnover Rate Chart                                  │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: Turnover Rate % (Stake / Deposit)        │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  Turnover % ────                    │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
└─────────────────────────────────────────────────────────────────┘
```

### 功能列表

| 功能ID | 组件名称 | 图表类型 | 数据来源 | 说明 |
|--------|---------|---------|---------|------|
| 2.1 | DAUTrendChart | Line Chart | `metrics_user_growth.sql` 2.1.1-2.1.3 | DAU/WAU/MAU 趋势，支持 Day/Week/Month |
| 2.2 | DAUSegmentChart | Stacked Area Chart | `metrics_user_growth.sql` 2.2.1 | DAU 按频率切片（高频/中频/低频） |
| 2.3 | OrdersPerDAUChart | Line Chart | `metrics_user_growth.sql` 2.3.1-2.3.3 | 每用户平均订单数 |
| 2.4 | StakePerOrderChart | Line Chart | `metrics_user_growth.sql` 2.4.1-2.4.3 | 每订单平均金额 |
| 2.5 | OrdersCountChart | Bar Chart | `metrics_user_growth.sql` 2.5.1-2.5.3 | 订单总数趋势 |
| 2.6 | DepositChart | Area Chart | `metrics_user_growth.sql` 2.6.1-2.6.3 | 存款总额趋势 |
| 2.7 | TurnoverRateChart | Line Chart | `metrics_user_growth.sql` 2.7.1-2.7.3 | 周转率 (Stake/Deposit) |

### API 端点（需要实现）

- `GET /platform/user-growth/dau-trend?period={day\|week\|month}` - DAU/WAU/MAU 趋势
- `GET /platform/user-growth/dau-segment?period=day` - DAU 切片分类
- `GET /platform/user-growth/orders-per-dau?period={day\|week\|month}` - 每用户订单数
- `GET /platform/user-growth/stake-per-order?period={day\|week\|month}` - 每订单金额
- `GET /platform/user-growth/orders-count?period={day\|week\|month}` - 订单总数
- `GET /platform/user-growth/deposit?period={day\|week\|month}` - 存款趋势
- `GET /platform/user-growth/turnover-rate?period={day\|week\|month}` - 周转率

---

## 模块3: 定价与胜率 (pricing-winrate)

### 视图布局示意图

```
┌─────────────────────────────────────────────────────────────────┐
│  Pricing & Winrate Dashboard                                     │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.1 Win Rate by Count Chart                               │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Hourly] [Daily] [Weekly] [Monthly]                 │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: Win Rate by Count %                      │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  Win Rate % ────                    │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.2 Win Rate by Stake Chart                               │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Hourly] [Daily] [Weekly] [Monthly]                 │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: Win Rate by Stake %                      │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  Win Rate % ────                    │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.3 Win Rate by Timeframe Chart                          │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Bar Chart: Win Rate grouped by timeframe buckets    │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ 0-30s  ████ 45%                    │          │  │  │
│  │ │    │ 30-60s ████████ 60%                │          │  │  │
│  │ │    │ 60-90s ██████ 50%                  │          │  │  │
│  │ │    │ ...                                 │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.4 Payout Rate Chart                                     │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ [Daily] [Weekly] [Monthly]                          │  │  │
│  │ │                                                       │  │  │
│  │ │ Line Chart: Payout Rate (weighted average)            │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │  Payout Rate ────                   │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ │                                                       │  │  │
│  │ │ Bar Chart: Payout by Multiplier                      │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ 1.5x ████                           │          │  │  │
│  │ │    │ 2.0x ████████                       │          │  │  │
│  │ │    │ 3.0x ████████████                   │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.5 IV vs Win Rate Chart                                  │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Scatter Plot or Bar Chart:                          │  │  │
│  │ │  X-axis: IV Value                                    │  │  │
│  │ │  Y-axis: Win Rate %                                  │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │      ●                              │          │  │  │
│  │ │    │    ●   ●                            │          │  │  │
│  │ │    │  ●       ●                          │          │  │  │
│  │ │    │●           ●                        │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.6 IV vs Gross Profit Chart                              │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Bar Chart: Gross Profit by IV bucket                │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ 0.02 ████ $XXX                     │          │  │  │
│  │ │    │ 0.03 ████████ $XXX                 │          │  │  │
│  │ │    │ 0.05 ████████████ $XXX             │          │  │  │
│  │ │    │ ...                                 │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 3.7 Win Rate Alert Card                                    │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Alert Status:                                        │  │  │
│  │ │  - Current Win Rate: XX%                             │  │  │
│  │ │  - Baseline: XX%                                     │  │  │
│  │ │  - Deviation: ±X%                                    │  │  │
│  │ │  - Alert: ✅ Normal / ⚠️ Warning / ❌ Critical       │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
└─────────────────────────────────────────────────────────────────┘
```

### 功能列表

| 功能ID | 组件名称 | 图表类型 | 数据来源 | 说明 |
|--------|---------|---------|---------|------|
| 3.1 | UserWinRateByCountChart | Line Chart | `metrics_pricing_winrate.sql` 3.1.1-3.1.3 | 按订单数计算的胜率，支持 Hourly/Day/Week/Month |
| 3.2 | UserWinRateByStakeChart | Line Chart | `metrics_pricing_winrate.sql` 3.2.1-3.2.3 | 按金额加权的胜率 |
| 3.3 | WinRateByTimeframeChart | Bar Chart | `metrics_pricing_winrate.sql` 3.3.1 | 按时间段分组的胜率 |
| 3.4 | PayoutRateChart | Line Chart + Bar Chart | `metrics_pricing_winrate.sql` 3.4.1-3.4.2 | Payout 率趋势 + 按倍数分组 |
| 3.5 | IVvsWinRateChart | Scatter/Bar Chart | `metrics_pricing_winrate.sql` 3.5.1 | IV 值 vs 胜率关系 |
| 3.6 | IVvsGrossProfitChart | Bar Chart | `metrics_pricing_winrate.sql` 3.6.1 | IV 值 vs 毛利润关系 |
| 3.7 | WinRateAlertCard | Card/Alert | `metrics_pricing_winrate.sql` 3.7.1 | 胜率预警系统 |

### API 端点（需要实现）

- `GET /platform/pricing-winrate/win-rate-by-count?period={hour\|day\|week\|month}` - 按订单数胜率
- `GET /platform/pricing-winrate/win-rate-by-stake?period={hour\|day\|week\|month}` - 按金额胜率
- `GET /platform/pricing-winrate/win-rate-by-timeframe` - 按时间段胜率
- `GET /platform/pricing-winrate/payout-rate?period={day\|week\|month}` - Payout 率
- `GET /platform/pricing-winrate/payout-by-multiplier` - 按倍数 Payout
- `GET /platform/pricing-winrate/iv-vs-win-rate` - IV vs 胜率
- `GET /platform/pricing-winrate/iv-vs-gross-profit` - IV vs 毛利润
- `GET /platform/pricing-winrate/win-rate-alert` - 胜率预警

---

## 模块4: 风险控制 (risk-control)

### 视图布局示意图

```
┌─────────────────────────────────────────────────────────────────┐
│  Risk Control Dashboard                                         │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 5.3 IV vs Win Rate (Risk Analysis)                        │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Scatter Plot: IV vs Win Rate                         │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │      ●                              │          │  │  │
│  │ │    │    ●   ●                            │          │  │  │
│  │ │    │  ●       ●                          │          │  │  │
│  │ │    │●           ●                        │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 5.3 IV vs Gross Profit (Risk Analysis)                    │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Bar Chart: Gross Profit by IV bucket                 │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ 0.02 ████ $XXX                     │          │  │  │
│  │ │    │ 0.03 ████████ $XXX                 │          │  │  │
│  │ │    │ 0.05 ████████████ $XXX             │          │  │  │
│  │ │    │ ...                                 │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 5.4 Daily PnL with Drawdown Chart                         │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Composed Chart:                                      │  │  │
│  │ │  - Area: Daily PnL                                   │  │  │
│  │ │  - Line: Running Max                                 │  │  │
│  │ │  - Line: Drawdown %                                  │  │  │
│  │ │                                                       │  │  │
│  │ │    ┌─────────────────────────────────────┐          │  │  │
│  │ │    │ ▓▓▓ Daily PnL                      │          │  │  │
│  │ │    │ ──── Running Max                   │          │  │  │
│  │ │    │ ─ ─ ─ Drawdown %                   │          │  │  │
│  │ │    └─────────────────────────────────────┘          │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 5.4.2 Top Loss Days Table                                 │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Table: Top 10 亏损天数                                │  │  │
│  │ │ Date       | Daily Loss | Rank                      │  │  │
│  │ │ 2026-01-15 | -$1,572.14 | 1                         │  │  │
│  │ │ 2026-01-22 | -$1,498.28 | 2                         │  │  │
│  │ │ ...                                                  │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 5.4.3 Loss Percentiles Card                               │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ ┌──────────┐  ┌──────────┐  ┌──────────┐         │  │  │
│  │ │ │P95 Loss  │  │P99 Loss  │  │Avg Loss  │         │  │  │
│  │ │ │$XX,XXX   │  │$XX,XXX   │  │$XX,XXX   │         │  │  │
│  │ │ └──────────┘  └──────────┘  └──────────┘         │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │ 5.4.4 Maximum Drawdown Card                               │  │
│  │ ┌─────────────────────────────────────────────────────┐  │  │
│  │ │ Maximum Drawdown: -$X,XXX.XX                         │  │  │
│  │ │ Date: 2026-01-22                                     │  │  │
│  │ └─────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                   │
└─────────────────────────────────────────────────────────────────┘
```

### 功能列表

| 功能ID | 组件名称 | 图表类型 | 数据来源 | 说明 |
|--------|---------|---------|---------|------|
| 5.3.2 | IVvsWinRateRiskChart | Scatter/Bar Chart | `metrics_risk_control.sql` 5.3.2 | IV vs 胜率（风险分析视角） |
| 5.3.3 | IVvsGrossProfitRiskChart | Bar Chart | `metrics_risk_control.sql` 5.3.3 | IV vs 毛利润（风险分析视角） |
| 5.4.1 | DailyPnLDrawdownChart | Composed Chart (Area + Line) | `metrics_risk_control.sql` 5.4.1 | 每日 PnL 与回撤 |
| 5.4.2 | TopLossDaysTable | Table | `metrics_risk_control.sql` 5.4.2 | Top 10 亏损天数 |
| 5.4.3 | LossPercentilesCard | Card | `metrics_risk_control.sql` 5.4.3 | P95/P99 日亏损分位数 |
| 5.4.4 | MaximumDrawdownCard | Card | `metrics_risk_control.sql` 5.4.4 | 最大回撤指标 |

### API 端点（需要实现）

- `GET /platform/risk-control/iv-vs-win-rate` - IV vs 胜率
- `GET /platform/risk-control/iv-vs-gross-profit` - IV vs 毛利润
- `GET /platform/risk-control/daily-pnl-drawdown?days=90` - 每日 PnL 与回撤
- `GET /platform/risk-control/top-loss-days?days=90&limit=10` - Top 亏损天数
- `GET /platform/risk-control/loss-percentiles?days=90` - P95/P99 日亏损分位数
- `GET /platform/risk-control/maximum-drawdown?days=90` - 最大回撤

---

## API 端点映射

### 完整 API 端点列表

#### PnL Overview (已实现)
- ✅ `GET /platform/pnl/yearly-progress`
- ✅ `GET /platform/pnl/yearly-progress-monthly`
- ✅ `GET /platform/pnl/gross-profit-rate-trend?period={day\|week\|month}&start_time={ts}&end_time={ts}`
- ✅ `GET /platform/pnl/house-edge-rate-trend?period={day\|week\|month}&start_time={ts}&end_time={ts}`
- ✅ `GET /platform/pnl/house-edge-rate-today`

#### User Growth (待实现)
- ⏳ `GET /platform/user-growth/dau-trend?period={day\|week\|month}`
- ⏳ `GET /platform/user-growth/dau-segment?period=day`
- ⏳ `GET /platform/user-growth/orders-per-dau?period={day\|week\|month}`
- ⏳ `GET /platform/user-growth/stake-per-order?period={day\|week\|month}`
- ⏳ `GET /platform/user-growth/orders-count?period={day\|week\|month}`
- ⏳ `GET /platform/user-growth/deposit?period={day\|week\|month}`
- ⏳ `GET /platform/user-growth/turnover-rate?period={day\|week\|month}`

#### Pricing & Winrate (待实现)
- ⏳ `GET /platform/pricing-winrate/win-rate-by-count?period={hour\|day\|week\|month}`
- ⏳ `GET /platform/pricing-winrate/win-rate-by-stake?period={hour\|day\|week\|month}`
- ⏳ `GET /platform/pricing-winrate/win-rate-by-timeframe`
- ⏳ `GET /platform/pricing-winrate/payout-rate?period={day\|week\|month}`
- ⏳ `GET /platform/pricing-winrate/payout-by-multiplier`
- ⏳ `GET /platform/pricing-winrate/iv-vs-win-rate`
- ⏳ `GET /platform/pricing-winrate/iv-vs-gross-profit`
- ⏳ `GET /platform/pricing-winrate/win-rate-alert`

#### Risk Control (待实现)
- ⏳ `GET /platform/risk-control/iv-vs-win-rate`
- ⏳ `GET /platform/risk-control/iv-vs-gross-profit`
- ⏳ `GET /platform/risk-control/daily-pnl-drawdown?days=90`
- ⏳ `GET /platform/risk-control/top-loss-days?days=90&limit=10`
- ⏳ `GET /platform/risk-control/loss-percentiles?days=90`
- ⏳ `GET /platform/risk-control/maximum-drawdown?days=90`

---

## 图表类型说明

### 1. Progress Bar (进度条)
- **用途**: 显示年度目标完成进度
- **示例**: YearlyProgressBar
- **库**: 自定义组件或 Recharts

### 2. Line Chart (折线图)
- **用途**: 显示趋势数据
- **示例**: DAU 趋势、Win Rate 趋势
- **库**: Recharts `LineChart`

### 3. Bar Chart (柱状图)
- **用途**: 显示分类数据对比
- **示例**: Orders Count、IV vs Gross Profit
- **库**: Recharts `BarChart`

### 4. Composed Chart (组合图)
- **用途**: 同时显示多种数据类型
- **示例**: Gross Profit Rate (Bar + Line)
- **库**: Recharts `ComposedChart`

### 5. Area Chart (面积图)
- **用途**: 显示累积数据
- **示例**: Deposit 趋势、DAU 切片
- **库**: Recharts `AreaChart`

### 6. Stacked Area Chart (堆叠面积图)
- **用途**: 显示分类数据的累积
- **示例**: DAU Segment (高频/中频/低频)
- **库**: Recharts `AreaChart` with `stackId`

### 7. Scatter Plot (散点图)
- **用途**: 显示两个变量的关系
- **示例**: IV vs Win Rate
- **库**: Recharts `ScatterChart`

### 8. Reference Lines (参考线)
- **用途**: 在图表中标记基准值或阈值
- **示例**: House Edge Rate 的 8% 基准线和 4% 警报线
- **库**: Recharts `ReferenceLine`

---

## 数据格式规范

### 时间序列数据格式

```typescript
interface TimeSeriesData {
  date: string;           // ISO date string: "2026-01-27"
  week_start?: string;    // For weekly data
  month_start?: string;   // For monthly data
  value: number;          // Main metric value
  // ... other fields
}
```

### 分类数据格式

```typescript
interface CategoryData {
  category: string;       // e.g., "high_frequency", "0-30s", "1.5x"
  value: number;
  count?: number;         // Optional: sample count
  // ... other fields
}
```

### 警报数据格式

```typescript
interface AlertData {
  is_alert: boolean;
  current_value: number;
  baseline_value: number;
  threshold_value?: number;
  deviation_pct?: number;
  alert_level?: 'normal' | 'warning' | 'critical';
}
```

---

## 实现优先级

### Phase 1: PnL Overview (已完成 ✅)
- [x] YearlyProgressBar
- [x] GrossProfitRateChart
- [x] HouseEdgeChart

### Phase 2: User Growth (高优先级)
- [ ] DAUTrendChart
- [ ] DAUSegmentChart
- [ ] OrdersPerDAUChart
- [ ] StakePerOrderChart
- [ ] OrdersCountChart
- [ ] DepositChart
- [ ] TurnoverRateChart

### Phase 3: Pricing & Winrate (中优先级)
- [ ] UserWinRateByCountChart
- [ ] UserWinRateByStakeChart
- [ ] WinRateByTimeframeChart
- [ ] PayoutRateChart
- [ ] IVvsWinRateChart
- [ ] IVvsGrossProfitChart
- [ ] WinRateAlertCard

### Phase 4: Risk Control (中优先级)
- [ ] IVvsWinRateRiskChart
- [ ] IVvsGrossProfitRiskChart
- [ ] DailyPnLDrawdownChart
- [ ] TopLossDaysTable
- [ ] LossPercentilesCard
- [ ] MaximumDrawdownCard

---

## 注意事项

1. **时间周期切换**: 所有趋势图都应支持 Day/Week/Month 切换（部分支持 Hourly）
2. **日期范围选择**: 重要图表应支持自定义日期范围
3. **数据刷新**: 所有图表应支持自动刷新（建议 30-60 秒）
4. **加载状态**: 所有图表应显示加载状态
5. **错误处理**: 所有图表应处理 API 错误并显示友好提示
6. **响应式设计**: 所有图表应适配不同屏幕尺寸
7. **颜色主题**: 遵循现有的暗色主题设计
8. **Tooltip**: 所有图表应提供详细的 Tooltip 信息

---

## 参考文件

### SQL 查询文件
- `manic_dashboard_sqls/metrics_pnl.sql` - PnL 相关查询
- `manic_dashboard_sqls/metrics_pricing_winrate.sql` - 定价与胜率相关查询
- `manic_dashboard_sqls/metrics_user_growth.sql` - 用户增长相关查询
- `manic_dashboard_sqls/metrics_risk_control.sql` - 风险控制相关查询

### 测试结果
- `manic_dashboard_sqls/tests/test_results/test_report_pnl_*.md`
- `manic_dashboard_sqls/tests/test_results/test_report_pricing_winrate_*.md`
- `manic_dashboard_sqls/tests/test_results/test_report_user_growth_*.md`
- `manic_dashboard_sqls/tests/test_results/test_report_risk_control_*.md`

### 现有组件
- `frontend/src/components/` - 现有 React 组件
- `frontend/src/api/client.ts` - API 客户端

---

## 模块功能统计

### 模块1: PnL 概览 (pnl-overview)
- **功能数量**: 3
- **图表类型**: Progress Bar, Composed Chart, Line Chart
- **API 端点**: 5 (已实现 ✅)

### 模块2: 用户增长 (user-growth)
- **功能数量**: 7
- **图表类型**: Line Chart, Stacked Area Chart, Bar Chart, Area Chart
- **API 端点**: 7 (待实现 ⏳)

### 模块3: 定价与胜率 (pricing-winrate)
- **功能数量**: 7
- **图表类型**: Line Chart, Bar Chart, Scatter Plot, Card
- **API 端点**: 8 (待实现 ⏳)

### 模块4: 风险控制 (risk-control)
- **功能数量**: 6
- **图表类型**: Scatter/Bar Chart, Composed Chart, Table, Card
- **API 端点**: 6 (待实现 ⏳)

**总计**: 23 个功能组件，26 个 API 端点

---

## 更新日志

- **2026-01-28**: 初始版本，包含4个模块的完整设计

---

**文档结束**
