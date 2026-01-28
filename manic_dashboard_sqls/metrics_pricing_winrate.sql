-- ============================================================================
-- 新增指标 SQL 测试文档 - 定价与胜率部分
-- ============================================================================
-- 
-- 说明：
-- 1. 这些 SQL 查询仅用于读取数据库，不修改数据库结构或数据
-- 2. 所有时间计算基于 UTC 0点
-- 3. 保留原始数值精度，不截断
-- 4. 按模块逐个测试
--
-- ============================================================================
-- 模块3：定价与胜率 (pricing-winrate)
-- ============================================================================

-- ============================================================================
-- 3.1 UserWinRateByCountChart - user_win_rate_by_count 独立显示
-- ============================================================================
-- 
-- 指标说明：
-- - user_win_rate_by_count = winning_orders_count / total_orders
-- - 支持时间周期：Hourly/Daily/Weekly/Monthly
--
-- 计算公式：
-- - winning_orders_count = COUNT(*) WHERE kind = 'position_result' AND result = 'Won'
-- - total_orders = COUNT(*) WHERE kind = 'open_position'

-- 测试查询 3.1.1: user_win_rate_by_count 趋势（按日期，最近30天）
-- ============================================================================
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

-- 测试查询 3.1.2: user_win_rate_by_count 趋势（按周，最近12周）
-- ============================================================================
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        position_id,
        owner
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
)
SELECT 
    op.week_start,
    COUNT(DISTINCT op.position_id) AS total_orders,
    COALESCE(SUM(rp.is_win), 0) AS winning_orders_count,
    CASE 
        WHEN COUNT(DISTINCT op.position_id) > 0 
        THEN ROUND(COALESCE(SUM(rp.is_win), 0)::numeric / COUNT(DISTINCT op.position_id)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_by_count_pct
FROM opened_positions op
LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.week_start = rp.week_start
GROUP BY op.week_start
ORDER BY op.week_start;

-- 测试查询 3.1.3: user_win_rate_by_count 趋势（按月，最近12个月）
-- ============================================================================
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        position_id,
        owner
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
)
SELECT 
    op.month_start,
    COUNT(DISTINCT op.position_id) AS total_orders,
    COALESCE(SUM(rp.is_win), 0) AS winning_orders_count,
    CASE 
        WHEN COUNT(DISTINCT op.position_id) > 0 
        THEN ROUND(COALESCE(SUM(rp.is_win), 0)::numeric / COUNT(DISTINCT op.position_id)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_by_count_pct
FROM opened_positions op
LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.month_start = rp.month_start
GROUP BY op.month_start
ORDER BY op.month_start;

-- ============================================================================
-- 3.2 UserWinRateByStakeChart - user_win_rate_by_stake 独立显示
-- ============================================================================
-- 
-- 指标说明：
-- - user_win_rate_by_stake = winning_stake / total_stake（平台视角）
-- - 支持时间周期：Hourly/Daily/Weekly/Monthly
--
-- 计算公式：
-- - winning_stake = SUM(ui_amount) WHERE kind = 'open_position' AND result = 'Won'
-- - total_stake = SUM(ui_amount) WHERE kind = 'open_position'

-- 测试查询 3.2.1: user_win_rate_by_stake 趋势（按日期，最近30天）
-- ============================================================================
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

-- 测试查询 3.2.2: user_win_rate_by_stake 趋势（按周，最近12周）
-- ============================================================================
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        position_id,
        ui_amount AS stake_amount
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
)
SELECT 
    op.week_start,
    COALESCE(SUM(op.stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN rp.is_win = 1 THEN op.stake_amount ELSE 0 END), 0) AS winning_stake,
    CASE 
        WHEN COALESCE(SUM(op.stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(CASE WHEN rp.is_win = 1 THEN op.stake_amount ELSE 0 END), 0)::numeric / SUM(op.stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_by_stake_pct
FROM opened_positions op
LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.week_start = rp.week_start
GROUP BY op.week_start
ORDER BY op.week_start;

-- 测试查询 3.2.3: user_win_rate_by_stake 趋势（按月，最近12个月）
-- ============================================================================
WITH opened_positions AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        position_id,
        ui_amount AS stake_amount
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
),
resulted_positions AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        position_id,
        CASE WHEN metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
    FROM txn
    WHERE kind = 'position_result'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
)
SELECT 
    op.month_start,
    COALESCE(SUM(op.stake_amount), 0) AS total_stake,
    COALESCE(SUM(CASE WHEN rp.is_win = 1 THEN op.stake_amount ELSE 0 END), 0) AS winning_stake,
    CASE 
        WHEN COALESCE(SUM(op.stake_amount), 0) > 0 
        THEN ROUND(COALESCE(SUM(CASE WHEN rp.is_win = 1 THEN op.stake_amount ELSE 0 END), 0)::numeric / SUM(op.stake_amount)::numeric * 100, 2)
        ELSE 0 
    END AS user_win_rate_by_stake_pct
FROM opened_positions op
LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id AND op.month_start = rp.month_start
GROUP BY op.month_start
ORDER BY op.month_start;

-- ============================================================================
-- 3.3 UserWinRateByTimeframeTable - user_win_rate_by_timeframe
-- ============================================================================
-- 
-- 指标说明：
-- - user_win_rate_by_timeframe = 按到期时长（timeframe）分组的用户胜率
-- - 呈现形式：table（不加图表）
--
-- 计算公式：
-- - 按 timeframe（从 metadata 或 position 表获取）分组计算胜率

-- 测试查询 3.3.1: user_win_rate_by_timeframe（按时间段分组）
-- ============================================================================
-- 注意：按30秒为一组进行分组：30s, 30-60s, 60-90s, ..., 90-300s
WITH opened_positions AS (
    SELECT 
        t1.position_id,
        t1.ui_amount AS stake_amount,
        -- 从 metadata 获取 timeframe（秒），如果没有则从 position 表计算
        COALESCE(
            (t1.metadata->>'timeframe')::bigint,
            (p.end_time - t1.ts)  -- 计算秒数
        ) AS timeframe_seconds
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
        op.timeframe_seconds,
        CASE 
            WHEN op.timeframe_seconds < 30 THEN '0-30s'
            WHEN op.timeframe_seconds < 60 THEN '30-60s'
            WHEN op.timeframe_seconds < 90 THEN '60-90s'
            WHEN op.timeframe_seconds < 120 THEN '90-120s'
            WHEN op.timeframe_seconds < 150 THEN '120-150s'
            WHEN op.timeframe_seconds < 180 THEN '150-180s'
            WHEN op.timeframe_seconds < 210 THEN '180-210s'
            WHEN op.timeframe_seconds < 240 THEN '210-240s'
            WHEN op.timeframe_seconds < 270 THEN '240-270s'
            WHEN op.timeframe_seconds < 300 THEN '270-300s'
            ELSE '>300s'
        END AS timeframe_bucket,
        rp.is_win
    FROM opened_positions op
    LEFT JOIN resulted_positions rp ON op.position_id = rp.position_id
    WHERE op.timeframe_seconds IS NOT NULL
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
        WHEN '0-30s' THEN 1
        WHEN '30-60s' THEN 2
        WHEN '60-90s' THEN 3
        WHEN '90-120s' THEN 4
        WHEN '120-150s' THEN 5
        WHEN '150-180s' THEN 6
        WHEN '180-210s' THEN 7
        WHEN '210-240s' THEN 8
        WHEN '240-270s' THEN 9
        WHEN '270-300s' THEN 10
        WHEN '>300s' THEN 11
    END;

-- ============================================================================
-- 3.4 PayoutChart - Payout（by stake 加权平均）独立显示
-- ============================================================================
-- 
-- 指标说明：
-- - Payout (by stake 加权平均) = Σ(payout_if_win * stake) / Σ(stake)
-- - payout_if_win = 当用户预测正确时，平台支付的赔率（如 1.85）
-- - 支持按multiplier切片
--
-- 计算公式：
-- - payout_rate = 1 / premium (从 metadata 获取)
-- - weighted_avg_payout = Σ(payout_rate * stake) / Σ(stake)

-- 测试查询 3.4.1: Payout (by stake 加权平均) 趋势（按日期，最近30天）
-- ============================================================================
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

-- 测试查询 3.4.2: Payout by multiplier（按倍数分组）
-- ============================================================================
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

-- ============================================================================
-- 3.5 IVvsWinRateChart - iv vs user win rate
-- ============================================================================
-- 
-- 指标说明：
-- - IV (Implied Volatility) vs user_win_rate 的关系图表
-- - 用于分析高波动时段的影响
--
-- 计算公式：
-- - IV 需要从其他数据源获取（可能需要从 feed 表或外部API）
-- - 按 IV 区间分组，计算对应的 user_win_rate

-- 测试查询 3.5.1: IV vs user win rate（按IV区间分组）
-- ============================================================================
-- 注意：使用 new_sigma2 作为 IV (Implied Volatility) 的指标
-- new_sigma2 存储在 txn.metadata->>'new_sigma2' 中
WITH position_iv AS (
    SELECT 
        t1.position_id,
        t1.ui_amount AS stake_amount,
        -- 使用 new_sigma2 作为 IV 指标
        COALESCE((t1.metadata->>'new_sigma2')::numeric, NULL) AS iv_value,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND (t1.metadata->>'new_sigma2') IS NOT NULL
),
iv_buckets AS (
    SELECT 
        position_id,
        stake_amount,
        iv_value,
        CASE 
            WHEN iv_value < 0.1 THEN '< 0.1'
            WHEN iv_value < 0.2 THEN '0.1-0.2'
            WHEN iv_value < 0.3 THEN '0.2-0.3'
            WHEN iv_value < 0.5 THEN '0.3-0.5'
            WHEN iv_value < 0.7 THEN '0.5-0.7'
            ELSE '> 0.7'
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
    ROUND(AVG(iv_value)::numeric, 4) AS avg_iv_value
FROM iv_buckets
GROUP BY iv_bucket
ORDER BY 
    CASE iv_bucket
        WHEN '< 0.1' THEN 1
        WHEN '0.1-0.2' THEN 2
        WHEN '0.2-0.3' THEN 3
        WHEN '0.3-0.5' THEN 4
        WHEN '0.5-0.7' THEN 5
        WHEN '> 0.7' THEN 6
    END;

-- ============================================================================
-- 3.6 IVvsGrossProfitChart - iv vs gross profit
-- ============================================================================
-- 
-- 指标说明：
-- - IV (Implied Volatility) vs Gross Profit 的关系图表
-- - 用于分析高波动时段的影响
--
-- 计算公式：
-- - 按 IV 区间分组，计算对应的 Gross Profit

-- 测试查询 3.6.1: IV vs Gross Profit（按IV区间分组）
-- ============================================================================
-- 注意：使用 new_sigma2 作为 IV (Implied Volatility) 的指标
WITH position_iv AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t1.ts))::date AS date,
        t1.position_id,
        t1.ui_amount AS stake_amount,
        -- 使用 new_sigma2 作为 IV 指标
        COALESCE((t1.metadata->>'new_sigma2')::numeric, NULL) AS iv_value,
        t2.ui_amount AS payout_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND (t1.metadata->>'new_sigma2') IS NOT NULL
),
iv_buckets AS (
    SELECT 
        date,
        position_id,
        stake_amount,
        iv_value,
        CASE 
            WHEN iv_value < 0.1 THEN '< 0.1'
            WHEN iv_value < 0.2 THEN '0.1-0.2'
            WHEN iv_value < 0.3 THEN '0.2-0.3'
            WHEN iv_value < 0.5 THEN '0.3-0.5'
            WHEN iv_value < 0.7 THEN '0.5-0.7'
            ELSE '> 0.7'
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
    ROUND(AVG(iv_value)::numeric, 4) AS avg_iv_value
FROM iv_buckets
GROUP BY iv_bucket
ORDER BY 
    CASE iv_bucket
        WHEN '< 0.1' THEN 1
        WHEN '0.1-0.2' THEN 2
        WHEN '0.2-0.3' THEN 3
        WHEN '0.3-0.5' THEN 4
        WHEN '0.5-0.7' THEN 5
        WHEN '> 0.7' THEN 6
    END;

-- ============================================================================
-- 3.7 AlertSystem - 预警系统组件
-- ============================================================================
-- 
-- 指标说明：
-- - 预警触发条件1：整体win rate或某一组用户的数据偏离基准线
-- - 预警触发条件2：整体payout或某一组用户的数据偏离基准线
-- - House edge rate 验证：1 - user_win_rate * payout_rate = House_edge_rate
-- - 报警方式：TG alert
--
-- 计算公式：
-- - 需要定义基准线和阈值
-- - 计算当前值与基准线的偏差

-- 测试查询 3.7.1: 预警系统 - 检查 win rate 和 payout 是否偏离基准（今日）
-- ============================================================================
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
    NOW() AT TIME ZONE 'UTC' AS check_time,
    -- 当前值
    COALESCE(cs.current_win_rate_by_count, 0) AS current_win_rate_by_count,
    COALESCE(cs.current_win_rate_by_stake, 0) AS current_win_rate_by_stake,
    COALESCE(cs.current_payout_rate, 0) AS current_payout_rate,
    -- 基准值
    COALESCE(bs.baseline_win_rate_by_count, 0) AS baseline_win_rate_by_count,
    COALESCE(bs.baseline_win_rate_by_stake, 0) AS baseline_win_rate_by_stake,
    COALESCE(bs.baseline_payout_rate, 0) AS baseline_payout_rate,
    -- 偏差（百分比）
    CASE 
        WHEN COALESCE(bs.baseline_win_rate_by_count, 0) > 0 
        THEN ROUND(((COALESCE(cs.current_win_rate_by_count, 0) - bs.baseline_win_rate_by_count) / bs.baseline_win_rate_by_count * 100)::numeric, 2)
        ELSE 0 
    END AS win_rate_by_count_deviation_pct,
    CASE 
        WHEN COALESCE(bs.baseline_win_rate_by_stake, 0) > 0 
        THEN ROUND(((COALESCE(cs.current_win_rate_by_stake, 0) - bs.baseline_win_rate_by_stake) / bs.baseline_win_rate_by_stake * 100)::numeric, 2)
        ELSE 0 
    END AS win_rate_by_stake_deviation_pct,
    CASE 
        WHEN COALESCE(bs.baseline_payout_rate, 0) > 0 
        THEN ROUND(((COALESCE(cs.current_payout_rate, 0) - bs.baseline_payout_rate) / bs.baseline_payout_rate * 100)::numeric, 2)
        ELSE 0 
    END AS payout_rate_deviation_pct,
    -- House Edge 验证
    CASE 
        WHEN COALESCE(cs.current_win_rate_by_stake, 0) > 0 AND COALESCE(cs.current_payout_rate, 0) > 0
        THEN ROUND(((1 - cs.current_win_rate_by_stake * cs.current_payout_rate) * 100)::numeric, 2)
        ELSE 0 
    END AS calculated_house_edge_rate_pct,
    -- 是否触发报警（假设阈值：偏差 > 10%）
    CASE 
        WHEN ABS(COALESCE(cs.current_win_rate_by_count, 0) - COALESCE(bs.baseline_win_rate_by_count, 0)) / NULLIF(COALESCE(bs.baseline_win_rate_by_count, 0), 0) > 0.1 
        OR ABS(COALESCE(cs.current_win_rate_by_stake, 0) - COALESCE(bs.baseline_win_rate_by_stake, 0)) / NULLIF(COALESCE(bs.baseline_win_rate_by_stake, 0), 0) > 0.1
        OR ABS(COALESCE(cs.current_payout_rate, 0) - COALESCE(bs.baseline_payout_rate, 0)) / NULLIF(COALESCE(bs.baseline_payout_rate, 0), 0) > 0.1
        THEN true
        ELSE false
    END AS is_alert
FROM current_stats cs, baseline_stats bs;

-- ============================================================================
-- 测试完成说明
-- ============================================================================
-- 
-- 模块3（定价与胜率）的测试查询已完成，包括：
-- 
-- 3.1 UserWinRateByCountChart - user_win_rate_by_count 独立显示
--   - 3.1.1: 按日期（最近30天）
--   - 3.1.2: 按周（最近12周）
--   - 3.1.3: 按月（最近12个月）
--
-- 3.2 UserWinRateByStakeChart - user_win_rate_by_stake 独立显示
--   - 3.2.1: 按日期（最近30天）
--   - 3.2.2: 按周（最近12周）
--   - 3.2.3: 按月（最近12个月）
--
-- 3.3 UserWinRateByTimeframeTable - user_win_rate_by_timeframe
--   - 3.3.1: 按时间段分组
--
-- 3.4 PayoutChart - Payout（by stake 加权平均）独立显示
--   - 3.4.1: 按日期（最近30天）
--   - 3.4.2: 按倍数分组
--
-- 3.5 IVvsWinRateChart - iv vs user win rate
--   - 3.5.1: 按IV区间分组
--
-- 3.6 IVvsGrossProfitChart - iv vs gross profit
--   - 3.6.1: 按IV区间分组
--
-- 3.7 AlertSystem - 预警系统组件
--   - 3.7.1: 检查 win rate 和 payout 是否偏离基准（今日）
--
-- 注意事项：
-- 1. 所有时间计算基于 UTC 0点
-- 2. IV 数据需要确认是否存储在 metadata 中，或需要从其他表关联
-- 3. 预警系统的阈值可以根据实际情况调整
--
-- 下一步：测试模块4（成本与分润能力）
