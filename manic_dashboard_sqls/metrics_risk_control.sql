-- ============================================================================
-- 模块5：Risk Control (风险控制)
-- ============================================================================
-- 
-- 本文件包含以下指标的 SQL 查询：
-- 5.3 High Volatility Monitor（高波动时间段监控）
-- 5.4 Tail Loss Analysis（尾部损益分析）
--
-- 注意：
-- - IV 数据存储在 txn.metadata->>'new_sigma2' 中
-- - 所有时间计算基于 UTC 0点
-- - 保留原始数值精度，不截断

-- ============================================================================
-- 5.3 High Volatility Monitor - 高波动时间段监控
-- ============================================================================
-- 
-- 指标说明：
-- - iv vs user win rate = 高波动时段的IV与用户胜率关系
-- - iv vs gross profit = 高波动时段的IV与Gross Profit关系

-- 测试查询 5.3.2: IV vs User Win Rate（最近30天）
-- ============================================================================
-- 注意：按 IV 数值分组（保留2位小数精度）
WITH position_data AS (
    SELECT 
        (t1.metadata->>'new_sigma2')::numeric AS iv_value,
        t1.ui_amount AS stake_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND (t1.metadata->>'new_sigma2') IS NOT NULL
      AND t1.ts >= EXTRACT(EPOCH FROM NOW() AT TIME ZONE 'UTC' - INTERVAL '30 days')::bigint
)
SELECT 
    ROUND(iv_value::numeric, 2) AS iv_value,
    COUNT(*) AS total_positions,
    COUNT(CASE WHEN result = 'Won' THEN 1 END) AS winning_positions,
    COALESCE(SUM(stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN result = 'Won' THEN stake_amount ELSE 0 END), 0) AS winning_stake,
    CASE 
        WHEN COUNT(*) > 0 
        THEN ROUND(COUNT(CASE WHEN result = 'Won' THEN 1 END)::numeric / COUNT(*)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_pct
FROM position_data
GROUP BY ROUND(iv_value::numeric, 2)
ORDER BY iv_value;

-- 测试查询 5.3.3: IV vs Gross Profit（最近30天）
-- ============================================================================
-- 注意：按 IV 数值分组（保留2位小数精度）
WITH position_data AS (
    SELECT 
        (t1.metadata->>'new_sigma2')::numeric AS iv_value,
        t1.ui_amount AS stake_amount,
        t2.metadata->>'result' AS result,
        CASE 
            WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount
            WHEN t2.metadata->>'result' = 'Won' THEN -t2.ui_amount
            ELSE 0
        END AS gross_profit
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND (t1.metadata->>'new_sigma2') IS NOT NULL
      AND t1.ts >= EXTRACT(EPOCH FROM NOW() AT TIME ZONE 'UTC' - INTERVAL '30 days')::bigint
)
SELECT 
    ROUND(iv_value::numeric, 2) AS iv_value,
    COUNT(*) AS total_positions,
    COALESCE(SUM(stake_amount), 0) AS total_stake,
    COALESCE(SUM(gross_profit), 0) AS total_gross_profit,
    CASE 
        WHEN COALESCE(SUM(stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(gross_profit), 0)::numeric / SUM(stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS gross_profit_rate_pct
FROM position_data
GROUP BY ROUND(iv_value::numeric, 2)
ORDER BY iv_value;

-- ============================================================================
-- 5.4 Tail Loss Analysis - 尾部损益分析
-- ============================================================================
-- 
-- 指标说明：
-- - Top loss hours/days = 亏损最大的小时/天数
-- - p95/p99 日亏损 = 95%/99%分位数的日亏损
-- - 最大回撤 = 以平台视角计算的最大回撤
-- - 呈现形式：图表 + table
--
-- 计算公式：
-- - 按小时/天汇总损益
-- - 计算分位数和最大回撤

-- 测试查询 5.4.1: Daily PnL with Drawdown（最近90天）
-- ============================================================================
WITH daily_revenue AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS daily_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '90 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date
),
cumulative_loss AS (
    SELECT 
        date,
        daily_revenue,
        -daily_revenue AS daily_loss,
        SUM(-daily_revenue) OVER (ORDER BY date) AS cumulative_loss
    FROM daily_revenue
),
running_max AS (
    SELECT 
        date,
        daily_revenue,
        daily_loss,
        cumulative_loss,
        MAX(cumulative_loss) OVER (ORDER BY date ROWS UNBOUNDED PRECEDING) AS running_max_cumulative_loss
    FROM cumulative_loss
)
SELECT 
    date,
    daily_revenue,
    daily_loss,
    cumulative_loss,
    cumulative_loss - running_max_cumulative_loss AS drawdown
FROM running_max
ORDER BY date;

-- 测试查询 5.4.2: Top Loss Days（最近90天，Top 10）
-- ============================================================================
WITH daily_revenue AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS daily_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '90 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date
),
daily_loss AS (
    SELECT 
        date,
        -daily_revenue AS daily_loss
    FROM daily_revenue
)
SELECT 
    date,
    daily_loss,
    ROW_NUMBER() OVER (ORDER BY daily_loss ASC) AS loss_rank
FROM daily_loss
ORDER BY daily_loss ASC
LIMIT 10;

-- 测试查询 5.4.3: P95/P99 Daily Loss（最近90天）
-- ============================================================================
WITH daily_revenue AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS daily_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '90 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date
),
daily_loss AS (
    SELECT 
        -daily_revenue AS daily_loss
    FROM daily_revenue
)
SELECT 
    PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY daily_loss) AS p95_daily_loss,
    PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY daily_loss) AS p99_daily_loss,
    MIN(daily_loss) AS min_daily_loss,
    MAX(daily_loss) AS max_daily_loss,
    AVG(daily_loss) AS avg_daily_loss
FROM daily_loss;

-- 测试查询 5.4.4: Maximum Drawdown（最近90天）
-- ============================================================================
WITH daily_revenue AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS daily_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '90 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date
),
cumulative_loss AS (
    SELECT 
        date,
        daily_revenue,
        -daily_revenue AS daily_loss,
        SUM(-daily_revenue) OVER (ORDER BY date) AS cumulative_loss
    FROM daily_revenue
),
running_max AS (
    SELECT 
        date,
        cumulative_loss,
        MAX(cumulative_loss) OVER (ORDER BY date ROWS UNBOUNDED PRECEDING) AS running_max_cumulative_loss
    FROM cumulative_loss
),
drawdown_calc AS (
    SELECT 
        date,
        cumulative_loss - running_max_cumulative_loss AS drawdown
    FROM running_max
),
min_drawdown AS (
    SELECT MIN(drawdown) AS min_dd
    FROM drawdown_calc
)
SELECT 
    dc.drawdown AS maximum_drawdown,
    dc.date AS max_drawdown_date
FROM drawdown_calc dc
CROSS JOIN min_drawdown md
WHERE dc.drawdown = md.min_dd
LIMIT 1;

-- ============================================================================
-- 测试完成说明
-- ============================================================================
-- 
-- 本文件包含 6 个测试查询：
-- 5.3 High Volatility Monitor（2个查询）
--   5.3.2 IV vs User Win Rate（最近30天）
--   5.3.3 IV vs Gross Profit（最近30天）
--
-- 5.4 Tail Loss Analysis（4个查询）
--   5.4.1 Daily PnL with Drawdown（最近90天）
--   5.4.2 Top Loss Days（最近90天，Top 10）
--   5.4.3 P95/P99 Daily Loss（最近90天）
--   5.4.4 Maximum Drawdown（最近90天）
--
-- 注意事项：
-- 1. IV 数据存储在 txn.metadata->>'new_sigma2' 中
-- 2. 所有时间计算基于 UTC 0点
-- 3. 保留原始数值精度，不截断
