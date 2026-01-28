-- ============================================================================
-- 新增指标 SQL 测试文档 - 用户增长与行为分析部分
-- ============================================================================
-- 
-- 说明：
-- 1. 这些 SQL 查询仅用于读取数据库，不修改数据库结构或数据
-- 2. 所有时间计算基于 UTC 0点
-- 3. 保留原始数值精度，不截断
-- 4. 按模块逐个测试
--
-- ============================================================================
-- 模块2：用户增长与行为分析 (user-growth)
-- ============================================================================

-- ============================================================================
-- 2.1 DAUTrendChart - DAU 趋势图
-- ============================================================================
-- 
-- 指标说明：
-- - DAU = at least one order per day = 每日完成至少一笔下单的用户数量
-- - 支持时间周期：Daily/Weekly/Monthly
--
-- 计算公式：
-- - DAU = COUNT(DISTINCT owner) WHERE kind = 'open_position' per day

-- 测试查询 2.1.1: DAU 趋势（按日期，最近30天）
-- ============================================================================
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
    COUNT(DISTINCT owner) AS dau
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
ORDER BY date;

-- 测试查询 2.1.2: WAU 趋势（按周，最近12周）
-- ============================================================================
SELECT 
    DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
    COUNT(DISTINCT owner) AS wau  -- Weekly Active Users
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
ORDER BY week_start;

-- 测试查询 2.1.3: MAU 趋势（按月，最近12个月）
-- ============================================================================
SELECT 
    DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
    COUNT(DISTINCT owner) AS mau  -- Monthly Active Users
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
ORDER BY month_start;

-- ============================================================================
-- 2.2 DAUSegmentChart - DAU 切片分类（高频/中频/低频）
-- ============================================================================
-- 
-- 指标说明：
-- - DAU 切片 = 按用户下单频率分层
-- - 高频：每日下单次数 >= 5
-- - 中频：每日下单次数 2-4
-- - 低频：每日下单次数 < 2

-- 测试查询 2.2.1: DAU 切片分类（按日期，最近30天）
-- ============================================================================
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

-- ============================================================================
-- 2.3 OrdersPerDAUChart - orders_per_dau 趋势
-- ============================================================================
-- 
-- 指标说明：
-- - orders_per_dau_<period> = 总下单次数 / DAU
-- - 按时间周期（Daily/Weekly/Monthly）计算
--
-- 计算公式：
-- - orders_per_dau = COUNT(*) / COUNT(DISTINCT owner)

-- 测试查询 2.3.1: orders_per_dau 趋势（按日期，最近30天）
-- ============================================================================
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

-- 测试查询 2.3.2: orders_per_wau 趋势（按周，最近12周）
-- ============================================================================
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

-- 测试查询 2.3.3: orders_per_mau 趋势（按月，最近12个月）
-- ============================================================================
SELECT 
    DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
    COUNT(*) AS total_orders,
    COUNT(DISTINCT owner) AS mau,
    CASE 
        WHEN COUNT(DISTINCT owner) > 0 
        THEN ROUND(COUNT(*)::numeric / COUNT(DISTINCT owner)::numeric, 2)
        ELSE 0 
    END AS orders_per_mau
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
ORDER BY month_start;

-- ============================================================================
-- 2.4 StakePerOrderChart - stake_per_order 趋势
-- ============================================================================
-- 
-- 指标说明：
-- - stake_per_order_<period> = Total Stake / 总下单次数
-- - 按时间周期（Daily/Weekly/Monthly）计算
--
-- 计算公式：
-- - stake_per_order = SUM(ui_amount) / COUNT(*)

-- 测试查询 2.4.1: stake_per_order 趋势（按日期，最近30天）
-- ============================================================================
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

-- 测试查询 2.4.2: stake_per_order 趋势（按周，最近12周）
-- ============================================================================
SELECT 
    DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
    COUNT(*) AS total_orders,
    COALESCE(SUM(ui_amount), 0) AS total_stake,
    CASE 
        WHEN COUNT(*) > 0 
        THEN ROUND(COALESCE(SUM(ui_amount), 0)::numeric / COUNT(*)::numeric, 2)
        ELSE 0 
    END AS stake_per_order
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
ORDER BY week_start;

-- 测试查询 2.4.3: stake_per_order 趋势（按月，最近12个月）
-- ============================================================================
SELECT 
    DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
    COUNT(*) AS total_orders,
    COALESCE(SUM(ui_amount), 0) AS total_stake,
    CASE 
        WHEN COUNT(*) > 0 
        THEN ROUND(COALESCE(SUM(ui_amount), 0)::numeric / COUNT(*)::numeric, 2)
        ELSE 0 
    END AS stake_per_order
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
ORDER BY month_start;

-- ============================================================================
-- 2.5 OrdersCountChart - orders_count 趋势
-- ============================================================================
-- 
-- 指标说明：
-- - orders_count_<period> = 按时间周期汇总的总下单次数
-- - 支持时间周期：Daily/Weekly/Monthly
--
-- 计算公式：
-- - orders_count = COUNT(*) WHERE kind = 'open_position'

-- 测试查询 2.5.1: orders_count 趋势（按日期，最近30天）
-- ============================================================================
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
    COUNT(*) AS orders_count
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
ORDER BY date;

-- 测试查询 2.5.2: orders_count 趋势（按周，最近12周）
-- ============================================================================
SELECT 
    DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
    COUNT(*) AS orders_count
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
ORDER BY week_start;

-- 测试查询 2.5.3: orders_count 趋势（按月，最近12个月）
-- ============================================================================
SELECT 
    DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
    COUNT(*) AS orders_count
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
ORDER BY month_start;

-- ============================================================================
-- 2.6 DepositChart - deposit 趋势
-- ============================================================================
-- 
-- 指标说明：
-- - deposit = 用户总存款（不考虑是否下注）
-- - 按时间周期汇总
--
-- 计算公式：
-- - deposit = SUM(amount) FROM deposit table

-- 测试查询 2.6.1: deposit 趋势（按日期，最近30天）
-- ============================================================================
SELECT 
    DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date AS date,
    COUNT(*) AS deposit_count,
    COALESCE(SUM(amount::numeric), 0) AS total_deposit
FROM deposit
WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date
ORDER BY date;

-- 测试查询 2.6.2: deposit 趋势（按周，最近12周）
-- ============================================================================
SELECT 
    DATE_TRUNC('week', TO_TIMESTAMP(timestamp))::date AS week_start,
    COUNT(*) AS deposit_count,
    COALESCE(SUM(amount::numeric), 0) AS total_deposit
FROM deposit
WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(timestamp))::date
ORDER BY week_start;

-- 测试查询 2.6.3: deposit 趋势（按月，最近12个月）
-- ============================================================================
SELECT 
    DATE_TRUNC('month', TO_TIMESTAMP(timestamp))::date AS month_start,
    COUNT(*) AS deposit_count,
    COALESCE(SUM(amount::numeric), 0) AS total_deposit
FROM deposit
WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(timestamp))::date
ORDER BY month_start;

-- ============================================================================
-- 2.7 TurnoverRateChart - turnover_rate 趋势
-- ============================================================================
-- 
-- 指标说明：
-- - turnover_rate_<period> = Total Stake / Total Deposit
-- - 按时间周期（Daily/Weekly/Monthly）计算
--
-- 计算公式：
-- - turnover_rate = SUM(stake) / SUM(deposit)

-- 测试查询 2.7.1: turnover_rate 趋势（按日期，最近30天）
-- ============================================================================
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

-- 测试查询 2.7.2: turnover_rate 趋势（按周，最近12周）
-- ============================================================================
WITH weekly_stake AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        COALESCE(SUM(ui_amount), 0) AS total_stake
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
),
weekly_deposit AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(timestamp))::date AS week_start,
        COALESCE(SUM(amount::numeric), 0) AS total_deposit
    FROM deposit
    WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(timestamp))::date
)
SELECT 
    COALESCE(ws.week_start, wd.week_start) AS week_start,
    COALESCE(ws.total_stake, 0) AS total_stake,
    COALESCE(wd.total_deposit, 0) AS total_deposit,
    CASE 
        WHEN COALESCE(wd.total_deposit, 0) > 0 
        THEN ROUND(COALESCE(ws.total_stake, 0)::numeric / wd.total_deposit::numeric * 100, 2)
        ELSE 0 
    END AS turnover_rate_pct
FROM weekly_stake ws
FULL OUTER JOIN weekly_deposit wd ON ws.week_start = wd.week_start
ORDER BY week_start;

-- 测试查询 2.7.3: turnover_rate 趋势（按月，最近12个月）
-- ============================================================================
WITH monthly_stake AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        COALESCE(SUM(ui_amount), 0) AS total_stake
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
),
monthly_deposit AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(timestamp))::date AS month_start,
        COALESCE(SUM(amount::numeric), 0) AS total_deposit
    FROM deposit
    WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(timestamp))::date
)
SELECT 
    COALESCE(ms.month_start, md.month_start) AS month_start,
    COALESCE(ms.total_stake, 0) AS total_stake,
    COALESCE(md.total_deposit, 0) AS total_deposit,
    CASE 
        WHEN COALESCE(md.total_deposit, 0) > 0 
        THEN ROUND(COALESCE(ms.total_stake, 0)::numeric / md.total_deposit::numeric * 100, 2)
        ELSE 0 
    END AS turnover_rate_pct
FROM monthly_stake ms
FULL OUTER JOIN monthly_deposit md ON ms.month_start = md.month_start
ORDER BY month_start;

-- ============================================================================
-- 测试完成说明
-- ============================================================================
-- 
-- 模块2（用户增长与行为分析）的测试查询已完成，包括：
-- 
-- 2.1 DAUTrendChart - DAU 趋势图
--   - 2.1.1: DAU 趋势（按日期，最近30天）
--   - 2.1.2: WAU 趋势（按周，最近12周）
--   - 2.1.3: MAU 趋势（按月，最近12个月）
--
-- 2.2 DAUSegmentChart - DAU 切片分类
--   - 2.2.1: DAU 切片分类（按日期，最近30天）
--
-- 2.3 OrdersPerDAUChart - orders_per_dau 趋势
--   - 2.3.1: orders_per_dau 趋势（按日期，最近30天）
--   - 2.3.2: orders_per_wau 趋势（按周，最近12周）
--   - 2.3.3: orders_per_mau 趋势（按月，最近12个月）
--
-- 2.4 StakePerOrderChart - stake_per_order 趋势
--   - 2.4.1: stake_per_order 趋势（按日期，最近30天）
--   - 2.4.2: stake_per_order 趋势（按周，最近12周）
--   - 2.4.3: stake_per_order 趋势（按月，最近12个月）
--
-- 2.5 OrdersCountChart - orders_count 趋势
--   - 2.5.1: orders_count 趋势（按日期，最近30天）
--   - 2.5.2: orders_count 趋势（按周，最近12周）
--   - 2.5.3: orders_count 趋势（按月，最近12个月）
--
-- 2.6 DepositChart - deposit 趋势
--   - 2.6.1: deposit 趋势（按日期，最近30天）
--   - 2.6.2: deposit 趋势（按周，最近12周）
--   - 2.6.3: deposit 趋势（按月，最近12个月）
--
-- 2.7 TurnoverRateChart - turnover_rate 趋势
--   - 2.7.1: turnover_rate 趋势（按日期，最近30天）
--   - 2.7.2: turnover_rate 趋势（按周，最近12周）
--   - 2.7.3: turnover_rate 趋势（按月，最近12个月）
--
-- 注意事项：
-- 1. 所有时间计算基于 UTC 0点
-- 2. deposit 表的数据需要确认字段名称和类型
-- 3. 高频/中频/低频的阈值可以根据实际情况调整
--
-- 下一步：测试模块3（定价与胜率）
