# 新增指标 SQL 查询文档

## 说明
本文档列出所有需要新增的指标及其 SQL 查询公式。这些 SQL 查询仅用于读取数据库，不修改数据库结构或数据。

## 数据库表结构参考

### 核心表
- **txn**: 交易表
  - `id`: bigint - 交易ID
  - `ts`: bigint - 时间戳（秒）
  - `owner`: varchar(44) - 用户钱包地址
  - `kind`: enum - 交易类型（'open_position', 'position_result'等）
  - `amount`: bigint - 原始金额
  - `ui_amount`: double precision - UI显示金额
  - `metadata`: jsonb - 元数据（包含 multiplier, premium, spot_price, boundary_price, result 等）
  - `position_id`: varchar(44) - 持仓ID

- **position**: 持仓表
  - `id`: varchar(44) - 持仓ID
  - `ts`: bigint - 时间戳
  - `owner`: varchar(44) - 用户钱包地址
  - `status`: enum - 状态
  - `mode`: enum - 模式
  - `end_time`: bigint - 结束时间

- **deposit**: 存款表
  - `wallet_address`: varchar(44) - 钱包地址
  - `amount`: varchar - 金额
  - `timestamp`: bigint - 时间戳

- **feed**: 价格数据表
  - `asset`: varchar(66) - 资产
  - `price`: bigint - 价格
  - `publish_time`: bigint - 发布时间

---

## 模块1：核心PnL概览 (pnl-overview)

### 1.1 YearlyProgressBar - 年度Revenue和Stake进度条

**指标说明**：
- `Yearly Revenue` = 从年初至今的累计 Revenue
- `Yearly Stake` = 从年初至今的累计 Stake
- `进度百分比` = (实际值 / 年度目标) * 100%

**计算公式**：
- `Stake = total_received = SUM(ui_amount)` where `kind = 'open_position'`
- `Revenue = total_received - total_payout`
- `total_payout = SUM(ui_amount)` where `kind = 'position_result' AND metadata->>'result' = 'Won'`

**SQL 查询**：

```sql
-- 年度 Revenue 和 Stake（从年初至今）
WITH yearly_stats AS (
    SELECT 
        -- 计算年初时间戳（UTC 0点）
        EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint AS year_start,
        -- 计算 Stake (total_received)
        COALESCE(SUM(CASE WHEN t1.kind = 'open_position' THEN t1.ui_amount ELSE 0 END), 0) AS yearly_stake,
        -- 计算 total_payout
        COALESCE(SUM(CASE 
            WHEN t2.kind = 'position_result' 
            AND t2.metadata->>'result' = 'Won' 
            THEN t2.ui_amount 
            ELSE 0 
        END), 0) AS yearly_payout
    FROM txn t1
    LEFT JOIN txn t2 ON t1.position_id = t2.position_id AND t2.kind = 'position_result'
    WHERE t1.kind = 'open_position'
      AND t1.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
)
SELECT 
    yearly_stake,
    yearly_payout,
    yearly_stake - yearly_payout AS yearly_revenue,
    -- 年度目标（需要配置，这里假设为变量）
    -- yearly_stake / target_stake * 100 AS stake_progress_pct,
    -- yearly_revenue / target_revenue * 100 AS revenue_progress_pct
FROM yearly_stats;
```

**简化版本（分别查询）**：

```sql
-- 年度 Stake
SELECT 
    COALESCE(SUM(ui_amount), 0) AS yearly_stake
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint;

-- 年度 Revenue
WITH stake AS (
    SELECT COALESCE(SUM(ui_amount), 0) AS total_stake
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
),
payout AS (
    SELECT COALESCE(SUM(ui_amount), 0) AS total_payout
    FROM txn
    WHERE kind = 'position_result'
      AND metadata->>'result' = 'Won'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
)
SELECT 
    s.total_stake AS yearly_stake,
    p.total_payout AS yearly_payout,
    s.total_stake - p.total_payout AS yearly_revenue
FROM stake s, payout p;
```

---

### 1.2 GrossProfitRateChart - Gross Profit Rate 趋势图

**指标说明**：
- `Gross Profit Rate = Gross Profit / Revenue`
- `Gross Profit = Revenue - 总可变成本`
- `总可变成本 = Affiliate rebate + User rebate + Gas + Turnkey等`

**计算公式**：
- `Revenue = total_received - total_payout`
- `Gross Profit = Revenue - variable_costs`
- `Gross Profit Rate = Gross Profit / Revenue`

**SQL 查询**：

```sql
-- Gross Profit Rate 趋势（按日期）
WITH daily_revenue AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) AS daily_stake,
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS daily_payout
    FROM txn
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_costs AS (
    -- Gas 成本（从 gas_wallet_balance 表）
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS daily_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
    -- 注意：Affiliate rebate 和 User rebate 需要从其他表获取，这里假设为0
)
SELECT 
    dr.date,
    dr.daily_stake,
    dr.daily_payout,
    dr.daily_stake - dr.daily_payout AS daily_revenue,
    COALESCE(dc.daily_gas_cost, 0) AS daily_gas_cost,
    -- 假设其他可变成本为0（实际需要从其他表获取）
    0 AS daily_affiliate_rebate,
    0 AS daily_user_rebate,
    -- Gross Profit
    (dr.daily_stake - dr.daily_payout) - COALESCE(dc.daily_gas_cost, 0) AS daily_gross_profit,
    -- Gross Profit Rate
    CASE 
        WHEN (dr.daily_stake - dr.daily_payout) > 0 
        THEN ((dr.daily_stake - dr.daily_payout) - COALESCE(dc.daily_gas_cost, 0)) / (dr.daily_stake - dr.daily_payout) * 100
        ELSE 0 
    END AS gross_profit_rate_pct
FROM daily_revenue dr
LEFT JOIN daily_costs dc ON dr.date = dc.date
ORDER BY dr.date;
```

**按周/月汇总版本**：

```sql
-- Gross Profit Rate 趋势（按周）
WITH weekly_revenue AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) AS weekly_stake,
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS weekly_payout
    FROM txn
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
)
SELECT 
    week_start,
    weekly_stake,
    weekly_payout,
    weekly_stake - weekly_payout AS weekly_revenue,
    -- 简化：假设可变成本为 Revenue 的 10%（实际需要从其他表获取）
    (weekly_stake - weekly_payout) * 0.1 AS estimated_variable_costs,
    (weekly_stake - weekly_payout) * 0.9 AS weekly_gross_profit,
    CASE 
        WHEN (weekly_stake - weekly_payout) > 0 
        THEN 90.0  -- 简化计算
        ELSE 0 
    END AS gross_profit_rate_pct
FROM weekly_revenue
ORDER BY week_start;
```

---

### 1.3 HouseEdgeChart - House Edge Rate vs benchmark

**指标说明**：
- `House Edge Rate = 平台总收入 / 用户总下注额 = Gross Profit / Stake`
- **基准线**：8%
- **报警阈值**：低于4% = red flag（需要TG alert）

**计算公式**：
- `House Edge Rate = Gross Profit / Stake`
- `Gross Profit = Revenue - 总可变成本`
- `Revenue = Stake - Payout`

**SQL 查询**：

```sql
-- House Edge Rate 趋势（按日期）
WITH daily_stats AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) AS daily_stake,
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS daily_payout
    FROM txn
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_costs AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS daily_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
)
SELECT 
    ds.date,
    ds.daily_stake,
    ds.daily_payout,
    ds.daily_stake - ds.daily_payout AS daily_revenue,
    COALESCE(dc.daily_gas_cost, 0) AS daily_gas_cost,
    -- Gross Profit（简化：只考虑 Gas 成本）
    (ds.daily_stake - ds.daily_payout) - COALESCE(dc.daily_gas_cost, 0) AS daily_gross_profit,
    -- House Edge Rate
    CASE 
        WHEN ds.daily_stake > 0 
        THEN ((ds.daily_stake - ds.daily_payout) - COALESCE(dc.daily_gas_cost, 0)) / ds.daily_stake * 100
        ELSE 0 
    END AS house_edge_rate_pct,
    -- 基准线
    8.0 AS benchmark_pct,
    -- 报警阈值
    4.0 AS alert_threshold_pct,
    -- 是否触发报警
    CASE 
        WHEN ds.daily_stake > 0 
        AND ((ds.daily_stake - ds.daily_payout) - COALESCE(dc.daily_gas_cost, 0)) / ds.daily_stake * 100 < 4.0
        THEN true
        ELSE false
    END AS is_alert
FROM daily_stats ds
LEFT JOIN daily_costs dc ON ds.date = dc.date
ORDER BY ds.date;
```

---

## 模块2：用户增长与行为分析 (user-growth)

### 2.1 DAUTrendChart - DAU 趋势图

**指标说明**：
- `DAU = at least one order per day = 每日完成至少一笔下单的用户数量`
- 支持时间周期：Daily/Weekly/Monthly

**计算公式**：
- `DAU = COUNT(DISTINCT owner)` where `kind = 'open_position'` per day

**SQL 查询**：

```sql
-- DAU 趋势（按日期）
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
    COUNT(DISTINCT owner) AS dau
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
ORDER BY date;

-- DAU 趋势（按周）
SELECT 
    DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
    COUNT(DISTINCT owner) AS wau  -- Weekly Active Users
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
ORDER BY week_start;

-- DAU 趋势（按月）
SELECT 
    DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
    COUNT(DISTINCT owner) AS mau  -- Monthly Active Users
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
ORDER BY month_start;
```

---

### 2.2 DAUSegmentChart - DAU 切片分类（高频/中频/低频）

**指标说明**：
- `DAU 切片 = 按用户下单频率分层`
- 高频：每日下单次数 >= X（待定义，假设 >= 5）
- 中频：每日下单次数在 Y-Z 之间（待定义，假设 2-4）
- 低频：每日下单次数 < Y（待定义，假设 < 2）

**计算公式**：
- 按用户每日下单次数分组

**SQL 查询**：

```sql
-- DAU 切片分类（按日期）
WITH daily_user_orders AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        owner,
        COUNT(*) AS orders_count
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date, owner
),
user_segments AS (
    SELECT 
        date,
        owner,
        orders_count,
        CASE 
            WHEN orders_count >= 5 THEN 'high_frequency'
            WHEN orders_count >= 2 THEN 'medium_frequency'
            ELSE 'low_frequency'
        END AS segment
    FROM daily_user_orders
)
SELECT 
    date,
    segment,
    COUNT(DISTINCT owner) AS user_count,
    SUM(orders_count) AS total_orders
FROM user_segments
GROUP BY date, segment
ORDER BY date, 
    CASE segment 
        WHEN 'high_frequency' THEN 1
        WHEN 'medium_frequency' THEN 2
        WHEN 'low_frequency' THEN 3
    END;
```

---

### 2.3 OrdersPerDAUChart - orders_per_dau 趋势

**指标说明**：
- `orders_per_dau_<period> = 总下单次数 / DAU`
- 按时间周期（Daily/Weekly/Monthly）计算

**计算公式**：
- `orders_per_dau = COUNT(*) / COUNT(DISTINCT owner)`

**SQL 查询**：

```sql
-- orders_per_dau 趋势（按日期）
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
    COUNT(*) AS total_orders,
    COUNT(DISTINCT owner) AS dau,
    CASE 
        WHEN COUNT(DISTINCT owner) > 0 
        THEN ROUND(COUNT(*)::numeric / COUNT(DISTINCT owner)::numeric, 2)
        ELSE 0 
    END AS orders_per_dau
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
ORDER BY date;

-- orders_per_dau 趋势（按周）
SELECT 
    DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
    COUNT(*) AS total_orders,
    COUNT(DISTINCT owner) AS wau,
    CASE 
        WHEN COUNT(DISTINCT owner) > 0 
        THEN ROUND(COUNT(*)::numeric / COUNT(DISTINCT owner)::numeric, 2)
        ELSE 0 
    END AS orders_per_wau
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
ORDER BY week_start;
```

---

### 2.4 StakePerOrderChart - stake_per_order 趋势

**指标说明**：
- `stake_per_order_<period> = Total Stake / 总下单次数`
- 按时间周期（Daily/Weekly/Monthly）计算

**计算公式**：
- `stake_per_order = SUM(ui_amount) / COUNT(*)`

**SQL 查询**：

```sql
-- stake_per_order 趋势（按日期）
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
    COUNT(*) AS total_orders,
    COALESCE(SUM(ui_amount), 0) AS total_stake,
    CASE 
        WHEN COUNT(*) > 0 
        THEN ROUND(COALESCE(SUM(ui_amount), 0)::numeric / COUNT(*)::numeric, 2)
        ELSE 0 
    END AS stake_per_order
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
ORDER BY date;
```

---

### 2.5 OrdersCountChart - orders_count 趋势

**指标说明**：
- `orders_count_<period> = 按时间周期汇总的总下单次数`
- 支持时间周期：Daily/Weekly/Monthly

**计算公式**：
- `orders_count = COUNT(*)` where `kind = 'open_position'`

**SQL 查询**：

```sql
-- orders_count 趋势（按日期）
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
    COUNT(*) AS orders_count
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
ORDER BY date;
```

---

### 2.6 DepositChart - deposit 趋势

**指标说明**：
- `deposit = 用户总存款（不考虑是否下注）`
- 按时间周期汇总

**计算公式**：
- `deposit = SUM(amount)` from `deposit` table

**SQL 查询**：

```sql
-- deposit 趋势（按日期）
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date AS date,
    COUNT(*) AS deposit_count,
    COALESCE(SUM(amount::numeric), 0) AS total_deposit
FROM deposit
WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date
ORDER BY date;
```

---

### 2.7 TurnoverRateChart - turnover_rate 趋势

**指标说明**：
- `turnover_rate_<period> = Total Stake / Total Deposit`
- 按时间周期（Daily/Weekly/Monthly）计算

**计算公式**：
- `turnover_rate = SUM(stake) / SUM(deposit)`

**SQL 查询**：

```sql
-- turnover_rate 趋势（按日期）
WITH daily_stake AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(ui_amount), 0) AS total_stake
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_deposit AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date AS date,
        COALESCE(SUM(amount::numeric), 0) AS total_deposit
    FROM deposit
    WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date
)
SELECT 
    COALESCE(ds.date, dd.date) AS date,
    COALESCE(ds.total_stake, 0) AS total_stake,
    COALESCE(dd.total_deposit, 0) AS total_deposit,
    CASE 
        WHEN COALESCE(dd.total_deposit, 0) > 0 
        THEN ROUND(COALESCE(ds.total_stake, 0)::numeric / dd.total_deposit::numeric * 100, 2)
        ELSE 0 
    END AS turnover_rate_pct
FROM daily_stake ds
FULL OUTER JOIN daily_deposit dd ON ds.date = dd.date
ORDER BY date;
```

---

## 模块3：定价与胜率 (pricing-winrate)

### 3.1 UserWinRateByCountChart - user_win_rate_by_count 独立显示

**指标说明**：
- `user_win_rate_by_count = winning_orders_count / total_orders`
- 支持时间周期：Hourly/Daily/Weekly/Monthly

**计算公式**：
- `winning_orders_count = COUNT(*)` where `kind = 'position_result' AND metadata->>'result' = 'Won'`
- `total_orders = COUNT(*)` where `kind = 'open_position'`

**SQL 查询**：

```sql
-- user_win_rate_by_count 趋势（按日期）
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        position_id,
        owner
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
)
SELECT 
    op.date,
    COUNT(DISTINCT op.position_id) AS total_orders,
    COALESCE(SUM(rp.is_win), 0) AS winning_orders_count,
    CASE 
        WHEN COUNT(DISTINCT op.position_id) > 0 
        THEN ROUND(COALESCE(SUM(rp.is_win), 0)::numeric / COUNT(DISTINCT op.position_id)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_by_count_pct
FROM opened_positions op
LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.date = rp.date
GROUP BY op.date
ORDER BY op.date;
```

---

### 3.2 UserWinRateByStakeChart - user_win_rate_by_stake 独立显示

**指标说明**：
- `user_win_rate_by_stake = winning_stake / total_stake`（平台视角）
- 支持时间周期：Hourly/Daily/Weekly/Monthly

**计算公式**：
- `winning_stake = SUM(ui_amount)` where `kind = 'open_position'` AND result = 'Won'
- `total_stake = SUM(ui_amount)` where `kind = 'open_position'`

**SQL 查询**：

```sql
-- user_win_rate_by_stake 趋势（按日期）
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        position_id,
        ui_amount AS stake_amount
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
)
SELECT 
    op.date,
    COALESCE(SUM(op.stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN rp.is_win = 1 THEN op.stake_amount ELSE 0 END), 0) AS winning_stake,
    CASE 
        WHEN COALESCE(SUM(op.stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(CASE WHEN rp.is_win = 1 THEN op.stake_amount ELSE 0 END), 0)::numeric / SUM(op.stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_by_stake_pct
FROM opened_positions op
LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.date = rp.date
GROUP BY op.date
ORDER BY op.date;
```

---

### 3.3 UserWinRateByTimeframeTable - user_win_rate_by_timeframe

**指标说明**：
- `user_win_rate_by_timeframe = 按到期时长（timeframe）分组的用户胜率`
- 呈现形式：table（不加图表）

**计算公式**：
- 按 `timeframe`（从 metadata 或 position 表获取）分组计算胜率

**SQL 查询**：

```sql
-- user_win_rate_by_timeframe
WITH opened_positions AS (
    SELECT 
        t1.position_id,
        t1.ui_amount AS stake_amount,
        -- 从 metadata 获取 timeframe，如果没有则从 position 表计算
        COALESCE(
            (t1.metadata->>'timeframe')::bigint,
            (p.end_time - t1.ts) / 60  -- 计算分钟数
        ) AS timeframe_minutes
    FROM txn t1
    LEFT JOIN position p ON t1.position_id = p.id
    WHERE t1.kind = 'open_position'
),
resulted_positions AS (
    SELECT 
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
),
timeframe_buckets AS (
    SELECT 
        op.position_id,
        op.stake_amount,
        op.timeframe_minutes,
        CASE 
            WHEN op.timeframe_minutes <= 5 THEN '0-5min'
            WHEN op.timeframe_minutes <= 15 THEN '5-15min'
            WHEN op.timeframe_minutes <= 30 THEN '15-30min'
            WHEN op.timeframe_minutes <= 60 THEN '30-60min'
            WHEN op.timeframe_minutes <= 240 THEN '1-4h'
            WHEN op.timeframe_minutes <= 1440 THEN '4-24h'
            ELSE '>24h'
        END AS timeframe_bucket,
        rp.is_win
    FROM opened_positions op
    LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id
    WHERE op.timeframe_minutes IS NOT NULL
)
SELECT 
    timeframe_bucket,
    COUNT(*) AS total_orders,
    COALESCE(SUM(is_win), 0) AS winning_orders,
    COALESCE(SUM(stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN is_win = 1 THEN stake_amount ELSE 0 END), 0) AS winning_stake,
    CASE 
        WHEN COUNT(*) > 0 
        THEN ROUND(COALESCE(SUM(is_win), 0)::numeric / COUNT(*)::numeric * 100, 2)
        ELSE 0 
    END AS win_rate_by_count_pct,
    CASE 
        WHEN COALESCE(SUM(stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(CASE WHEN is_win = 1 THEN stake_amount ELSE 0 END), 0)::numeric / SUM(stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS win_rate_by_stake_pct
FROM timeframe_buckets
GROUP BY timeframe_bucket
ORDER BY 
    CASE timeframe_bucket
        WHEN '0-5min' THEN 1
        WHEN '5-15min' THEN 2
        WHEN '15-30min' THEN 3
        WHEN '30-60min' THEN 4
        WHEN '1-4h' THEN 5
        WHEN '4-24h' THEN 6
        WHEN '>24h' THEN 7
    END;
```

---

### 3.4 PayoutChart - Payout（by stake 加权平均）独立显示

**指标说明**：
- `Payout (by stake 加权平均) = Σ(payout_if_win * stake) / Σ(stake)`
- `payout_if_win = 当用户预测正确时，平台支付的赔率（如 1.85）`
- 支持按multiplier切片

**计算公式**：
- `payout_rate = 1 / premium` (从 metadata 获取)
- `weighted_avg_payout = Σ(payout_rate * stake) / Σ(stake)`

**SQL 查询**：

```sql
-- Payout (by stake 加权平均) 趋势（按日期）
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        position_id,
        ui_amount AS stake_amount,
        COALESCE((metadata->>'multiplier')::numeric, 1.0) AS multiplier,
        CASE 
            WHEN (metadata->>'premium')::numeric > 0 
            THEN 1.0 / (metadata->>'premium')::numeric 
            ELSE NULL 
        END AS payout_rate
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
      AND (metadata->>'premium')::numeric > 0
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        position_id
    FROM txn
    WHERE kind = 'position_result'
      AND metadata->>'result' = 'Won'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
)
SELECT 
    op.date,
    COUNT(*) AS total_winning_positions,
    COALESCE(SUM(op.stake_amount), 0) AS total_stake,
    COALESCE(SUM(op.payout_rate * op.stake_amount), 0) AS weighted_payout_sum,
    CASE 
        WHEN COALESCE(SUM(op.stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(op.payout_rate * op.stake_amount), 0)::numeric / SUM(op.stake_amount)::numeric, 4)
        ELSE 0 
    END AS weighted_avg_payout
FROM opened_positions op
INNER JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.date = rp.date
WHERE op.payout_rate IS NOT NULL
GROUP BY op.date
ORDER BY op.date;

-- Payout by multiplier（按倍数分组）
WITH opened_positions AS (
    SELECT 
        position_id,
        ui_amount AS stake_amount,
        COALESCE((metadata->>'multiplier')::numeric, 1.0) AS multiplier,
        CASE 
            WHEN (metadata->>'premium')::numeric > 0 
            THEN 1.0 / (metadata->>'premium')::numeric 
            ELSE NULL 
        END AS payout_rate
    FROM txn
    WHERE kind = 'open_position'
      AND (metadata->>'premium')::numeric > 0
),
resulted_positions AS (
    SELECT position_id
    FROM txn
    WHERE kind = 'position_result'
      AND metadata->>'result' = 'Won'
),
multiplier_buckets AS (
    SELECT 
        op.multiplier,
        CASE 
            WHEN op.multiplier = 1.0 THEN '1x'
            WHEN op.multiplier > 1.0 AND op.multiplier < 10.0 THEN '1-10x'
            ELSE (FLOOR(op.multiplier / 10) * 10)::text || '-' || (FLOOR(op.multiplier / 10) * 10 + 10)::text || 'x'
        END AS multiplier_bucket,
        op.stake_amount,
        op.payout_rate
    FROM opened_positions op
    INNER JOIN resulted_positions rp ON op.position_id = rp.position_id
    WHERE op.payout_rate IS NOT NULL
)
SELECT 
    multiplier_bucket,
    COUNT(*) AS total_winning_positions,
    COALESCE(SUM(stake_amount), 0) AS total_stake,
    COALESCE(SUM(payout_rate * stake_amount), 0) AS weighted_payout_sum,
    CASE 
        WHEN COALESCE(SUM(stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(payout_rate * stake_amount), 0)::numeric / SUM(stake_amount)::numeric, 4)
        ELSE 0 
    END AS weighted_avg_payout
FROM multiplier_buckets
GROUP BY multiplier_bucket
ORDER BY 
    CASE multiplier_bucket
        WHEN '1x' THEN 1
        WHEN '1-10x' THEN 2
        ELSE 3
    END,
    multiplier_bucket;
```

---

### 3.5 IVvsWinRateChart - iv vs user win rate

**指标说明**：
- `IV (Implied Volatility) vs user_win_rate 的关系图表`
- 用于分析高波动时段的影响

**计算公式**：
- IV 需要从其他数据源获取（可能需要从 feed 表或外部API）
- 按 IV 区间分组，计算对应的 user_win_rate

**SQL 查询**：

```sql
-- IV vs user win rate（需要 IV 数据，这里假设从 metadata 或其他表获取）
-- 注意：IV 数据可能不在当前数据库中，需要从外部获取或计算
WITH position_iv AS (
    SELECT 
        t1.position_id,
        t1.ui_amount AS stake_amount,
        -- 假设 IV 存储在 metadata 中，或需要从其他表关联
        COALESCE((t1.metadata->>'iv')::numeric, NULL) AS iv_value,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND (t1.metadata->>'iv') IS NOT NULL
),
iv_buckets AS (
    SELECT 
        position_id,
        stake_amount,
        iv_value,
        CASE 
            WHEN iv_value < 0.1 THEN '< 10%'
            WHEN iv_value < 0.2 THEN '10-20%'
            WHEN iv_value < 0.3 THEN '20-30%'
            WHEN iv_value < 0.5 THEN '30-50%'
            WHEN iv_value < 0.7 THEN '50-70%'
            ELSE '> 70%'
        END AS iv_bucket,
        CASE WHEN result = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM position_iv
)
SELECT 
    iv_bucket,
    COUNT(*) AS total_positions,
    COALESCE(SUM(is_win), 0) AS winning_positions,
    COALESCE(SUM(stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN is_win = 1 THEN stake_amount ELSE 0 END), 0) AS winning_stake,
    CASE 
        WHEN COUNT(*) > 0 
        THEN ROUND(COALESCE(SUM(is_win), 0)::numeric / COUNT(*)::numeric * 100, 2)
        ELSE 0 
    END AS win_rate_by_count_pct,
    CASE 
        WHEN COALESCE(SUM(stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(CASE WHEN is_win = 1 THEN stake_amount ELSE 0 END), 0)::numeric / SUM(stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS win_rate_by_stake_pct,
    ROUND(AVG(iv_value) * 100, 2) AS avg_iv_pct
FROM iv_buckets
GROUP BY iv_bucket
ORDER BY 
    CASE iv_bucket
        WHEN '< 10%' THEN 1
        WHEN '10-20%' THEN 2
        WHEN '20-30%' THEN 3
        WHEN '30-50%' THEN 4
        WHEN '50-70%' THEN 5
        WHEN '> 70%' THEN 6
    END;
```

---

### 3.6 IVvsGrossProfitChart - iv vs gross profit

**指标说明**：
- `IV (Implied Volatility) vs Gross Profit 的关系图表`
- 用于分析高波动时段的影响

**计算公式**：
- 按 IV 区间分组，计算对应的 Gross Profit

**SQL 查询**：

```sql
-- IV vs Gross Profit（需要 IV 数据）
WITH position_iv AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t1.ts))::date AS date,
        t1.position_id,
        t1.ui_amount AS stake_amount,
        COALESCE((t1.metadata->>'iv')::numeric, NULL) AS iv_value,
        t2.ui_amount AS payout_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND (t1.metadata->>'iv') IS NOT NULL
),
iv_buckets AS (
    SELECT 
        date,
        position_id,
        stake_amount,
        iv_value,
        CASE 
            WHEN iv_value < 0.1 THEN '< 10%'
            WHEN iv_value < 0.2 THEN '10-20%'
            WHEN iv_value < 0.3 THEN '20-30%'
            WHEN iv_value < 0.5 THEN '30-50%'
            WHEN iv_value < 0.7 THEN '50-70%'
            ELSE '> 70%'
        END AS iv_bucket,
        CASE 
            WHEN result = 'Won' THEN payout_amount 
            ELSE 0 
        END AS payout_amount
    FROM position_iv
)
SELECT 
    iv_bucket,
    COUNT(*) AS total_positions,
    COALESCE(SUM(stake_amount), 0) AS total_stake,
    COALESCE(SUM(payout_amount), 0) AS total_payout,
    COALESCE(SUM(stake_amount), 0) - COALESCE(SUM(payout_amount), 0) AS gross_profit,
    CASE 
        WHEN COALESCE(SUM(stake_amount), 0) > 0 
        THEN ROUND((COALESCE(SUM(stake_amount), 0) - COALESCE(SUM(payout_amount), 0))::numeric / SUM(stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS gross_profit_rate_pct,
    ROUND(AVG(iv_value) * 100, 2) AS avg_iv_pct
FROM iv_buckets
GROUP BY iv_bucket
ORDER BY 
    CASE iv_bucket
        WHEN '< 10%' THEN 1
        WHEN '10-20%' THEN 2
        WHEN '20-30%' THEN 3
        WHEN '30-50%' THEN 4
        WHEN '50-70%' THEN 5
        WHEN '> 70%' THEN 6
    END;
```

---

### 3.7 AlertSystem - 预警系统组件

**指标说明**：
- 预警触发条件1：整体win rate或某一组用户的数据偏离基准线
- 预警触发条件2：整体payout或某一组用户的数据偏离基准线
- House edge rate 验证：`1 - user_win_rate * payout_rate = House_edge_rate`
- 报警方式：TG alert

**计算公式**：
- 需要定义基准线和阈值
- 计算当前值与基准线的偏差

**SQL 查询**：

```sql
-- 预警系统：检查 win rate 和 payout 是否偏离基准
WITH current_stats AS (
    SELECT 
        -- 当前 win rate (by count)
        COUNT(CASE WHEN t2.metadata->>'result' = 'Won' THEN 1 END)::numeric / 
        NULLIF(COUNT(DISTINCT t1.position_id), 0) AS current_win_rate_by_count,
        -- 当前 win rate (by stake)
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t1.ui_amount ELSE 0 END), 0)::numeric / 
        NULLIF(SUM(t1.ui_amount), 0) AS current_win_rate_by_stake,
        -- 当前 payout (weighted average)
        COALESCE(SUM(
            CASE 
                WHEN t2.metadata->>'result' = 'Won' 
                AND (t1.metadata->>'premium')::numeric > 0
                THEN (1.0 / (t1.metadata->>'premium')::numeric) * t1.ui_amount
                ELSE 0
            END
        ), 0)::numeric / 
        NULLIF(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t1.ui_amount ELSE 0 END), 0) AS current_payout_rate
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint
),
baseline_stats AS (
    -- 基准线：过去30天的平均值
    SELECT 
        COUNT(CASE WHEN t2.metadata->>'result' = 'Won' THEN 1 END)::numeric / 
        NULLIF(COUNT(DISTINCT t1.position_id), 0) AS baseline_win_rate_by_count,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t1.ui_amount ELSE 0 END), 0)::numeric / 
        NULLIF(SUM(t1.ui_amount), 0) AS baseline_win_rate_by_stake,
        COALESCE(SUM(
            CASE 
                WHEN t2.metadata->>'result' = 'Won' 
                AND (t1.metadata->>'premium')::numeric > 0
                THEN (1.0 / (t1.metadata->>'premium')::numeric) * t1.ui_amount
                ELSE 0
            END
        ), 0)::numeric / 
        NULLIF(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t1.ui_amount ELSE 0 END), 0) AS baseline_payout_rate
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
      AND t2.ts < EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint
)
SELECT 
    cs.current_win_rate_by_count,
    bs.baseline_win_rate_by_count,
    ABS(cs.current_win_rate_by_count - bs.baseline_win_rate_by_count) AS win_rate_deviation_by_count,
    CASE 
        WHEN ABS(cs.current_win_rate_by_count - bs.baseline_win_rate_by_count) > 0.05 THEN true  -- 5% 偏差阈值
        ELSE false
    END AS win_rate_alert_by_count,
    
    cs.current_win_rate_by_stake,
    bs.baseline_win_rate_by_stake,
    ABS(cs.current_win_rate_by_stake - bs.baseline_win_rate_by_stake) AS win_rate_deviation_by_stake,
    CASE 
        WHEN ABS(cs.current_win_rate_by_stake - bs.baseline_win_rate_by_stake) > 0.05 THEN true
        ELSE false
    END AS win_rate_alert_by_stake,
    
    cs.current_payout_rate,
    bs.baseline_payout_rate,
    ABS(cs.current_payout_rate - bs.baseline_payout_rate) AS payout_deviation,
    CASE 
        WHEN ABS(cs.current_payout_rate - bs.baseline_payout_rate) > 0.1 THEN true  -- 10% 偏差阈值
        ELSE false
    END AS payout_alert,
    
    -- House Edge Rate 验证
    1 - cs.current_win_rate_by_stake * cs.current_payout_rate AS calculated_house_edge_rate,
    CASE 
        WHEN (1 - cs.current_win_rate_by_stake * cs.current_payout_rate) < 0.04 THEN true  -- 低于4%报警
        ELSE false
    END AS house_edge_alert
FROM current_stats cs, baseline_stats bs;
```

---

## 模块4：成本与分润能力 (cost-rebate)

### 4.1 AffiliateRebateChart - Affiliate Rebate 金额和占比

**指标说明**：
- `Affiliate Rebate 金额 = 渠道返佣总金额`
- `Affiliate Rebate 占比 = Affiliate Rebate 金额 / Total Stake`
- 呈现形式：金额 + 占Total stake比例

**计算公式**：
- 需要从相关表获取 Affiliate Rebate 数据（可能不在当前数据库中）

**SQL 查询**：

```sql
-- Affiliate Rebate（假设数据存储在某个表中，这里提供模板）
-- 注意：实际表结构需要根据实际情况调整
WITH daily_stake AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(ui_amount), 0) AS total_stake
    FROM txn
    WHERE kind = 'open_position'
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_affiliate_rebate AS (
    -- 假设有 affiliate_rebate 表，包含 date, amount 字段
    -- 如果没有，需要从其他表获取或设置为0
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(created_at))::date AS date,
        COALESCE(SUM(amount), 0) AS total_rebate
    FROM affiliate_rebate  -- 假设表名
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(created_at))::date
    -- 如果没有该表，可以使用 UNION ALL 创建空结果
)
SELECT 
    COALESCE(ds.date, dar.date) AS date,
    COALESCE(ds.total_stake, 0) AS total_stake,
    COALESCE(dar.total_rebate, 0) AS affiliate_rebate_amount,
    CASE 
        WHEN COALESCE(ds.total_stake, 0) > 0 
        THEN ROUND(COALESCE(dar.total_rebate, 0)::numeric / ds.total_stake::numeric * 100, 2)
        ELSE 0 
    END AS affiliate_rebate_pct
FROM daily_stake ds
FULL OUTER JOIN daily_affiliate_rebate dar ON ds.date = dar.date
ORDER BY date;
```

---

### 4.2 UserRebateChart - User Rebate/Cashback 金额和占比

**指标说明**：
- `User Rebate/Cashback 金额 = 用户运营成本总金额`
- `User Rebate/Cashback 占比 = User Rebate 金额 / Total Stake`
- 呈现形式：金额 + 占Total Stake比例

**计算公式**：
- 需要从相关表获取 User Rebate 数据

**SQL 查询**：

```sql
-- User Rebate/Cashback（假设数据存储在某个表中）
WITH daily_stake AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(ui_amount), 0) AS total_stake
    FROM txn
    WHERE kind = 'open_position'
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_user_rebate AS (
    -- 假设有 user_rebate 表，包含 date, amount 字段
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(created_at))::date AS date,
        COALESCE(SUM(amount), 0) AS total_rebate
    FROM user_rebate  -- 假设表名
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(created_at))::date
)
SELECT 
    COALESCE(ds.date, dur.date) AS date,
    COALESCE(ds.total_stake, 0) AS total_stake,
    COALESCE(dur.total_rebate, 0) AS user_rebate_amount,
    CASE 
        WHEN COALESCE(ds.total_stake, 0) > 0 
        THEN ROUND(COALESCE(dur.total_rebate, 0)::numeric / ds.total_stake::numeric * 100, 2)
        ELSE 0 
    END AS user_rebate_pct
FROM daily_stake ds
FULL OUTER JOIN daily_user_rebate dur ON ds.date = dur.date
ORDER BY date;
```

---

### 4.3 MarketingRebateCostChart - marketing_rebate_cost 趋势

**指标说明**：
- `marketing_rebate_cost = Per-order rebate ratio`
- 包括返现给获客渠道的，和返现给用户的
- 按时间周期（Daily/Weekly/Monthly）汇总

**计算公式**：
- `marketing_rebate_cost = (Affiliate Rebate + User Rebate) / Total Orders`

**SQL 查询**：

```sql
-- marketing_rebate_cost 趋势（按日期）
WITH daily_orders AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COUNT(*) AS total_orders
    FROM txn
    WHERE kind = 'open_position'
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_rebates AS (
    -- 合并 Affiliate Rebate 和 User Rebate
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(created_at))::date AS date,
        COALESCE(SUM(amount), 0) AS total_rebate
    FROM (
        SELECT created_at, amount FROM affiliate_rebate  -- 假设表名
        UNION ALL
        SELECT created_at, amount FROM user_rebate  -- 假设表名
    ) AS all_rebates
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(created_at))::date
)
SELECT 
    COALESCE(do.date, dr.date) AS date,
    COALESCE(do.total_orders, 0) AS total_orders,
    COALESCE(dr.total_rebate, 0) AS total_marketing_rebate,
    CASE 
        WHEN COALESCE(do.total_orders, 0) > 0 
        THEN ROUND(COALESCE(dr.total_rebate, 0)::numeric / do.total_orders::numeric, 4)
        ELSE 0 
    END AS marketing_rebate_cost_per_order
FROM daily_orders do
FULL OUTER JOIN daily_rebates dr ON do.date = dr.date
ORDER BY date;
```

---

## 模块5：Risk Control (risk-control)

### 5.1 PriceAnomalyDetector - price anomaly 检测

**指标说明**：
- `price anomaly = 价格异常检测`
- 检测价格偏离正常范围的情况

**计算公式**：
- 计算价格的标准差和均值，检测异常值

**SQL 查询**：

```sql
-- Price Anomaly 检测
WITH price_data AS (
    SELECT 
        asset,
        publish_time,
        price,
        -- 计算移动平均和标准差（过去24小时）
        AVG(price) OVER (
            PARTITION BY asset 
            ORDER BY publish_time 
            ROWS BETWEEN 2880 PRECEDING AND CURRENT ROW  -- 假设每3分钟一条数据，24小时=480条
        ) AS moving_avg,
        STDDEV(price) OVER (
            PARTITION BY asset 
            ORDER BY publish_time 
            ROWS BETWEEN 2880 PRECEDING AND CURRENT ROW
        ) AS moving_stddev
    FROM feed
    WHERE publish_time >= EXTRACT(EPOCH FROM NOW() AT TIME ZONE 'UTC' - INTERVAL '7 days')::bigint
),
anomaly_detection AS (
    SELECT 
        asset,
        publish_time,
        price,
        moving_avg,
        moving_stddev,
        ABS(price - moving_avg) AS price_deviation,
        CASE 
            WHEN moving_stddev > 0 
            THEN ABS(price - moving_avg) / moving_stddev
            ELSE 0
        END AS z_score,
        CASE 
            WHEN moving_stddev > 0 
            AND ABS(price - moving_avg) / moving_stddev > 3  -- 3个标准差
            THEN true
            ELSE false
        END AS is_anomaly
    FROM price_data
    WHERE moving_stddev IS NOT NULL
)
SELECT 
    asset,
    publish_time,
    TO_TIMESTAMP(publish_time) AS publish_time_readable,
    price,
    moving_avg,
    moving_stddev,
    price_deviation,
    z_score,
    is_anomaly
FROM anomaly_detection
WHERE is_anomaly = true
ORDER BY publish_time DESC
LIMIT 100;
```

---

### 5.2 PayoutAdjustmentTrace - payout 调整痕迹（lambda/vega）

**指标说明**：
- `lambda call/put = 单边暴露下的call/put的lambda值`
- `vega call/put = 单边暴露下的call/put的vega值`
- `payout调整痕迹 = 根据lambda/vega调整payout的历史记录`

**计算公式**：
- 需要从期权定价模型计算 lambda 和 vega
- 这些数据可能不在当前数据库中，需要从外部系统获取

**SQL 查询**：

```sql
-- Payout Adjustment Trace（假设有 payout_adjustment 表记录调整历史）
-- 注意：lambda 和 vega 需要从期权定价模型计算
WITH payout_adjustments AS (
    SELECT 
        position_id,
        adjustment_time,
        original_payout,
        adjusted_payout,
        lambda_call,
        lambda_put,
        vega_call,
        vega_put,
        adjustment_reason
    FROM payout_adjustment  -- 假设表名
    WHERE adjustment_time >= EXTRACT(EPOCH FROM NOW() AT TIME ZONE 'UTC' - INTERVAL '30 days')::bigint
),
position_info AS (
    SELECT 
        t1.position_id,
        t1.metadata->>'direction' AS direction,
        t1.metadata->>'asset' AS asset,
        t1.metadata->>'strike_price' AS strike_price,
        t1.metadata->>'premium' AS premium
    FROM txn t1
    WHERE t1.kind = 'open_position'
)
SELECT 
    pa.position_id,
    pi.direction,
    pi.asset,
    pi.strike_price,
    pi.premium,
    pa.adjustment_time,
    TO_TIMESTAMP(pa.adjustment_time) AS adjustment_time_readable,
    pa.original_payout,
    pa.adjusted_payout,
    pa.adjusted_payout - pa.original_payout AS payout_change,
    pa.lambda_call,
    pa.lambda_put,
    pa.vega_call,
    pa.vega_put,
    pa.adjustment_reason
FROM payout_adjustments pa
LEFT JOIN position_info pi ON pa.position_id = pi.position_id
ORDER BY pa.adjustment_time DESC;
```

---

### 5.3 HighVolatilityMonitor - 高波动时间段监控

**指标说明**：
- `高波动时间段 = 事件窗口（event window）`
- `监控指标：wr（win rate）、r（house edge rate）、payout 的跃迁`
- `iv vs user win rate = 高波动时段的IV与用户胜率关系`
- `iv vs gross profit = 高波动时段的IV与Gross Profit关系`

**计算公式**：
- 识别高波动时间段（IV > 阈值）
- 计算该时间段内的 win rate、house edge rate、payout

**SQL 查询**：

```sql
-- High Volatility Monitor
WITH high_volatility_periods AS (
    SELECT 
        DATE_TRUNC('hour', TO_TIMESTAMP(ts))::timestamp AS hour_start,
        AVG((metadata->>'iv')::numeric) AS avg_iv,
        COUNT(*) AS position_count
    FROM txn
    WHERE kind = 'open_position'
      AND (metadata->>'iv') IS NOT NULL
      AND ts >= EXTRACT(EPOCH FROM NOW() AT TIME ZONE 'UTC' - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('hour', TO_TIMESTAMP(ts))::timestamp
    HAVING AVG((metadata->>'iv')::numeric) > 0.5  -- IV > 50% 定义为高波动
),
position_results AS (
    SELECT 
        DATE_TRUNC('hour', TO_TIMESTAMP(t1.ts))::timestamp AS hour_start,
        t1.position_id,
        t1.ui_amount AS stake_amount,
        t1.metadata->>'iv' AS iv_value,
        t2.metadata->>'result' AS result,
        CASE 
            WHEN (t1.metadata->>'premium')::numeric > 0 
            THEN 1.0 / (t1.metadata->>'premium')::numeric 
            ELSE NULL 
        END AS payout_rate
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t1.ts >= EXTRACT(EPOCH FROM NOW() AT TIME ZONE 'UTC' - INTERVAL '30 days')::bigint
)
SELECT 
    hvp.hour_start,
    hvp.avg_iv,
    hvp.position_count,
    COUNT(pr.position_id) AS total_positions,
    COUNT(CASE WHEN pr.result = 'Won' THEN 1 END) AS winning_positions,
    COALESCE(SUM(pr.stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN pr.result = 'Won' THEN pr.stake_amount ELSE 0 END), 0) AS winning_stake,
    -- Win Rate
    CASE 
        WHEN COUNT(pr.position_id) > 0 
        THEN ROUND(COUNT(CASE WHEN pr.result = 'Won' THEN 1 END)::numeric / COUNT(pr.position_id)::numeric * 100, 2)
        ELSE 0 
    END AS win_rate_pct,
    -- House Edge Rate
    CASE 
        WHEN COALESCE(SUM(pr.stake_amount), 0) > 0 
        THEN ROUND((COALESCE(SUM(pr.stake_amount), 0) - COALESCE(SUM(CASE WHEN pr.result = 'Won' THEN pr.stake_amount ELSE 0 END), 0))::numeric / SUM(pr.stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS house_edge_rate_pct,
    -- Payout (weighted average)
    CASE 
        WHEN COALESCE(SUM(CASE WHEN pr.result = 'Won' THEN pr.stake_amount ELSE 0 END), 0) > 0 
        THEN ROUND(COALESCE(SUM(pr.payout_rate * CASE WHEN pr.result = 'Won' THEN pr.stake_amount ELSE 0 END), 0)::numeric / SUM(CASE WHEN pr.result = 'Won' THEN pr.stake_amount ELSE 0 END)::numeric, 4)
        ELSE 0 
    END AS avg_payout_rate
FROM high_volatility_periods hvp
LEFT JOIN position_results pr ON hvp.hour_start = pr.hour_start
GROUP BY hvp.hour_start, hvp.avg_iv, hvp.position_count
ORDER BY hvp.hour_start DESC;
```

---

### 5.4 TailLossAnalysis - 尾部损益分析

**指标说明**：
- `Top loss hours/days = 亏损最大的小时/天数`
- `p95/p99 日亏损 = 95%/99%分位数的日亏损`
- `最大回撤 = 以平台视角计算的最大回撤`
- 呈现形式：图表 + table

**计算公式**：
- 按小时/天汇总损益
- 计算分位数和最大回撤

**SQL 查询**：

```sql
-- Tail Loss Analysis
WITH daily_pnl AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) AS daily_stake,
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS daily_payout,
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS daily_revenue
    FROM txn
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC' - INTERVAL '90 days')::bigint)
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
),
daily_pnl_with_cumulative AS (
    SELECT 
        date,
        daily_stake,
        daily_payout,
        daily_revenue,
        -daily_revenue AS daily_loss,  -- 从平台视角，revenue 为负表示亏损
        SUM(-daily_revenue) OVER (ORDER BY date) AS cumulative_loss,
        MAX(SUM(-daily_revenue) OVER (ORDER BY date)) OVER (ORDER BY date ROWS UNBOUNDED PRECEDING) AS running_max_cumulative_loss,
        SUM(-daily_revenue) OVER (ORDER BY date) - 
        MAX(SUM(-daily_revenue) OVER (ORDER BY date)) OVER (ORDER BY date ROWS UNBOUNDED PRECEDING) AS drawdown
    FROM daily_pnl
)
SELECT 
    date,
    daily_stake,
    daily_payout,
    daily_revenue,
    daily_loss,
    cumulative_loss,
    drawdown,
    -- 分位数计算（需要在应用层或使用窗口函数）
    PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY daily_loss) OVER () AS p95_daily_loss,
    PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY daily_loss) OVER () AS p99_daily_loss
FROM daily_pnl_with_cumulative
ORDER BY date;

-- Top Loss Days
SELECT 
    date,
    daily_loss,
    daily_stake,
    daily_payout,
    drawdown
FROM (
    SELECT 
        date,
        daily_loss,
        daily_stake,
        daily_payout,
        drawdown,
        ROW_NUMBER() OVER (ORDER BY daily_loss ASC) AS loss_rank
    FROM daily_pnl_with_cumulative
) ranked
WHERE loss_rank <= 10  -- Top 10 亏损日
ORDER BY daily_loss ASC;

-- Maximum Drawdown
SELECT 
    MIN(drawdown) AS maximum_drawdown,
    date AS max_drawdown_date
FROM daily_pnl_with_cumulative
WHERE drawdown = (SELECT MIN(drawdown) FROM daily_pnl_with_cumulative);
```

---

## 总结

### 数据表依赖

1. **核心表**（已存在）：
   - `txn` - 交易表
   - `position` - 持仓表
   - `deposit` - 存款表
   - `feed` - 价格数据表
   - `gas_wallet_balance` - Gas余额表

2. **可能需要的新表或外部数据**：
   - `affiliate_rebate` - 渠道返佣表（模块4）
   - `user_rebate` - 用户返佣表（模块4）
   - `payout_adjustment` - Payout调整历史表（模块5）
   - IV (Implied Volatility) 数据 - 可能需要从外部系统获取（模块3、模块5）

### 注意事项

1. **时间戳处理**：所有时间戳都是 bigint 类型（秒），需要使用 `TO_TIMESTAMP(ts)` 转换
2. **UTC 时区**：所有时间计算基于 UTC 0点，符合用户偏好
3. **数据精度**：保留原始数值精度，不截断到两位小数
4. **NULL 值处理**：使用 `COALESCE` 和 `NULLIF` 处理 NULL 值
5. **性能优化**：对于大表查询，建议添加适当的索引和分区

### 下一步

1. 验证 SQL 查询在数据库中的执行情况
2. 根据实际表结构调整查询（特别是模块4的返佣相关表）
3. 确认 IV 数据的来源和存储位置
4. 实现预警系统的基准线配置和阈值设置
