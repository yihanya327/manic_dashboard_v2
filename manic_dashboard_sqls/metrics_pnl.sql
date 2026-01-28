-- ============================================================================
-- 新增指标 SQL 测试文档 - PnL 部分
-- ============================================================================
-- 
-- 说明：
-- 1. 这些 SQL 查询仅用于读取数据库，不修改数据库结构或数据
-- 2. 所有时间计算基于 UTC 0点
-- 3. 保留原始数值精度，不截断
-- 4. 按模块逐个测试
--
-- 测试顺序：模块1（核心PnL概览）→ 模块2 → 模块3 → 模块4 → 模块5
--
-- ============================================================================
-- 模块1：核心PnL概览 (pnl-overview)
-- ============================================================================

-- ============================================================================
-- 1.1 YearlyProgressBar - 年度Revenue和Stake进度条
-- ============================================================================
-- 
-- 指标说明：
-- - Yearly Revenue = 从年初至今的累计 Revenue
-- - Yearly Stake = 从年初至今的累计 Stake
-- - 进度百分比 = (实际值 / 年度目标) * 100%
--
-- 计算公式：
-- - Stake = total_received = SUM(ui_amount) WHERE kind = 'open_position'
-- - Revenue = 失败仓位的stake - 获胜仓位的result_amount（纯赔付）
--   = SUM(stake WHERE result = 'Lose') - SUM(result_amount WHERE result = 'Won')

-- 测试查询 1.1.1: 年度 Stake（从年初至今）
-- ============================================================================
SELECT 
    EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint AS year_start_ts,
    TO_TIMESTAMP(EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint) AS year_start_readable,
    COALESCE(SUM(ui_amount), 0) AS yearly_stake,
    COUNT(*) AS yearly_order_count
FROM txn
WHERE kind = 'open_position'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint;

-- 测试查询 1.1.2: 年度 Payout（从年初至今）
-- ============================================================================
SELECT 
    COALESCE(SUM(ui_amount), 0) AS yearly_payout,
    COUNT(*) AS yearly_win_count
FROM txn
WHERE kind = 'position_result'
  AND metadata->>'result' = 'Won'
  AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint;

-- 测试查询 1.1.3: 年度 Revenue（完整计算）
-- ============================================================================
WITH yearly_positions AS (
    SELECT 
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
),
yearly_stake AS (
    SELECT 
        COALESCE(SUM(ui_amount), 0) AS total_stake,
        COUNT(*) AS order_count
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
),
yearly_payout AS (
    SELECT 
        COALESCE(SUM(ui_amount), 0) AS total_payout,
        COUNT(*) AS win_count
    FROM txn
    WHERE kind = 'position_result'
      AND metadata->>'result' = 'Won'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
),
yearly_revenue_calc AS (
    SELECT 
        COALESCE(SUM(CASE WHEN result = 'Lose' THEN stake_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN result = 'Won' THEN result_amount ELSE 0 END), 0) AS yearly_revenue
    FROM yearly_positions
)
SELECT 
    EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint AS year_start_ts,
    TO_TIMESTAMP(EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint) AS year_start_readable,
    NOW() AT TIME ZONE 'UTC' AS current_time,
    ys.total_stake AS yearly_stake,
    yp.total_payout AS yearly_payout,
    COALESCE(yrc.yearly_revenue, 0) AS yearly_revenue,
    ys.order_count AS yearly_order_count,
    yp.win_count AS yearly_win_count,
    -- 年度目标配置
    62897715.0 AS yearly_stake_target,      -- Total Stake 目标: $62,897,715
    5031817.0 AS yearly_revenue_target,     -- Revenue 目标: $5,031,817
    8.0 AS house_edge_rate_target_pct,      -- House Edge Rate 目标: 8%
    -- 进度百分比计算
    CASE 
        WHEN 62897715.0 > 0 
        THEN LEAST((ys.total_stake / 62897715.0 * 100)::numeric, 100.0)
        ELSE 0.0 
    END AS stake_progress_pct,
    CASE 
        WHEN 5031817.0 > 0 
        THEN LEAST((COALESCE(yrc.yearly_revenue, 0) / 5031817.0 * 100)::numeric, 100.0)
        ELSE 0.0 
    END AS revenue_progress_pct
FROM yearly_stake ys, yearly_payout yp, yearly_revenue_calc yrc;

-- 测试查询 1.1.4: 年度数据按月汇总（用于趋势图）
-- ============================================================================
WITH monthly_stake AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        COALESCE(SUM(ui_amount), 0) AS monthly_stake,
        COUNT(*) AS monthly_order_count
    FROM txn
    WHERE kind = 'open_position'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
),
monthly_payout AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        COALESCE(SUM(ui_amount), 0) AS monthly_payout,
        COUNT(*) AS monthly_win_count
    FROM txn
    WHERE kind = 'position_result'
      AND metadata->>'result' = 'Won'
      AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
),
monthly_revenue_calc AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(t2.ts))::date AS month_start,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS monthly_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(t2.ts))::date
)
SELECT 
    COALESCE(ms.month_start, mp.month_start, mrc.month_start) AS month_start,
    COALESCE(ms.monthly_stake, 0) AS monthly_stake,
    COALESCE(mp.monthly_payout, 0) AS monthly_payout,
    COALESCE(mrc.monthly_revenue, 0) AS monthly_revenue,
    COALESCE(ms.monthly_order_count, 0) AS monthly_order_count,
    COALESCE(mp.monthly_win_count, 0) AS monthly_win_count
FROM monthly_stake ms
FULL OUTER JOIN monthly_payout mp ON ms.month_start = mp.month_start
FULL OUTER JOIN monthly_revenue_calc mrc ON COALESCE(ms.month_start, mp.month_start) = mrc.month_start
ORDER BY month_start;

-- ============================================================================
-- 1.2 GrossProfitRateChart - Gross Profit Rate 趋势图
-- ============================================================================
-- 
-- 指标说明：
-- - Gross Profit Rate = Gross Profit / Revenue
-- - Gross Profit = Revenue - 总可变成本
-- - 总可变成本 = Affiliate rebate + User rebate + Gas + Turnkey等
--
-- 计算公式：
-- - Revenue = 失败仓位的stake - 获胜仓位的result_amount（纯赔付）
-- - Gross Profit = Revenue - variable_costs
-- - Gross Profit Rate = Gross Profit / Revenue

-- 测试查询 1.2.1: Gross Profit Rate 趋势（按日期，最近30天）
-- ============================================================================
WITH daily_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
),
daily_stake_payout AS (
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
daily_revenue AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS daily_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date
),
daily_costs AS (
    -- Gas 成本（从 gas_wallet_balance 表，kind = 'withdraw' 表示消耗）
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS daily_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
)
SELECT 
    COALESCE(dr.date, dsp.date, dc.date) AS date,
    COALESCE(dsp.daily_stake, 0) AS daily_stake,
    COALESCE(dsp.daily_payout, 0) AS daily_payout,
    COALESCE(dr.daily_revenue, 0) AS daily_revenue,
    COALESCE(dc.daily_gas_cost, 0) AS daily_gas_cost,
    -- 注意：Affiliate rebate 和 User rebate 需要从其他表获取，这里假设为0
    0 AS daily_affiliate_rebate,
    0 AS daily_user_rebate,
    -- 总可变成本（目前只包含 Gas）
    COALESCE(dc.daily_gas_cost, 0) AS daily_variable_costs,
    -- Gross Profit
    COALESCE(dr.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0) AS daily_gross_profit,
    -- Gross Profit Rate (%)
    CASE 
        WHEN COALESCE(dr.daily_revenue, 0) > 0 
        THEN (COALESCE(dr.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0)) / dr.daily_revenue * 100
        ELSE 0 
    END AS gross_profit_rate_pct
FROM daily_revenue dr
FULL OUTER JOIN daily_stake_payout dsp ON dr.date = dsp.date
FULL OUTER JOIN daily_costs dc ON COALESCE(dr.date, dsp.date) = dc.date
ORDER BY date;

-- 测试查询 1.2.2: Gross Profit Rate 趋势（按周，最近12周）
-- ============================================================================
WITH weekly_positions AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(t2.ts))::date AS week_start,
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
),
weekly_stake_payout AS (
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
),
weekly_revenue AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(t2.ts))::date AS week_start,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS weekly_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(t2.ts))::date
),
weekly_costs AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS weekly_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
)
SELECT 
    COALESCE(wr.week_start, wsp.week_start, wc.week_start) AS week_start,
    COALESCE(wsp.weekly_stake, 0) AS weekly_stake,
    COALESCE(wsp.weekly_payout, 0) AS weekly_payout,
    COALESCE(wr.weekly_revenue, 0) AS weekly_revenue,
    COALESCE(wc.weekly_gas_cost, 0) AS weekly_gas_cost,
    COALESCE(wc.weekly_gas_cost, 0) AS weekly_variable_costs,
    COALESCE(wr.weekly_revenue, 0) - COALESCE(wc.weekly_gas_cost, 0) AS weekly_gross_profit,
    CASE 
        WHEN COALESCE(wr.weekly_revenue, 0) > 0 
        THEN (COALESCE(wr.weekly_revenue, 0) - COALESCE(wc.weekly_gas_cost, 0)) / wr.weekly_revenue * 100
        ELSE 0 
    END AS gross_profit_rate_pct
FROM weekly_revenue wr
FULL OUTER JOIN weekly_stake_payout wsp ON wr.week_start = wsp.week_start
FULL OUTER JOIN weekly_costs wc ON COALESCE(wr.week_start, wsp.week_start) = wc.week_start
ORDER BY week_start;

-- 测试查询 1.2.3: Gross Profit Rate 趋势（按月，最近12个月）
-- ============================================================================
WITH monthly_positions AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(t2.ts))::date AS month_start,
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
),
monthly_stake_payout AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) AS monthly_stake,
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS monthly_payout
    FROM txn
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
),
monthly_revenue AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(t2.ts))::date AS month_start,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS monthly_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(t2.ts))::date
),
monthly_costs AS (
    SELECT 
        DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS monthly_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
    GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
)
SELECT 
    COALESCE(mr.month_start, msp.month_start, mc.month_start) AS month_start,
    COALESCE(msp.monthly_stake, 0) AS monthly_stake,
    COALESCE(msp.monthly_payout, 0) AS monthly_payout,
    COALESCE(mr.monthly_revenue, 0) AS monthly_revenue,
    COALESCE(mc.monthly_gas_cost, 0) AS monthly_gas_cost,
    COALESCE(mc.monthly_gas_cost, 0) AS monthly_variable_costs,
    COALESCE(mr.monthly_revenue, 0) - COALESCE(mc.monthly_gas_cost, 0) AS monthly_gross_profit,
    CASE 
        WHEN COALESCE(mr.monthly_revenue, 0) > 0 
        THEN (COALESCE(mr.monthly_revenue, 0) - COALESCE(mc.monthly_gas_cost, 0)) / mr.monthly_revenue * 100
        ELSE 0 
    END AS gross_profit_rate_pct
FROM monthly_revenue mr
FULL OUTER JOIN monthly_stake_payout msp ON mr.month_start = msp.month_start
FULL OUTER JOIN monthly_costs mc ON COALESCE(mr.month_start, msp.month_start) = mc.month_start
ORDER BY month_start;

-- ============================================================================
-- 1.3 HouseEdgeChart - House Edge Rate vs benchmark
-- ============================================================================
-- 
-- 指标说明：
-- - House Edge Rate = 平台总收入 / 用户总下注额 = Gross Profit / Stake
-- - 基准线：8%
-- - 报警阈值：低于4% = red flag（需要TG alert）
--
-- 计算公式：
-- - House Edge Rate = Gross Profit / Stake
-- - Gross Profit = Revenue - 总可变成本
-- - Revenue = 失败仓位的stake - 获胜仓位的result_amount（纯赔付）

-- 测试查询 1.3.1: House Edge Rate 趋势（按日期，最近30天）
-- ============================================================================
WITH daily_positions AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
),
daily_stake_payout AS (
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
daily_stats AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date AS date,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS daily_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
    GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(t2.ts))::date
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
    COALESCE(ds.date, dsp.date, dc.date) AS date,
    COALESCE(dsp.daily_stake, 0) AS daily_stake,
    COALESCE(dsp.daily_payout, 0) AS daily_payout,
    COALESCE(ds.daily_revenue, 0) AS daily_revenue,
    COALESCE(dc.daily_gas_cost, 0) AS daily_gas_cost,
    -- Gross Profit（简化：只考虑 Gas 成本）
    COALESCE(ds.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0) AS daily_gross_profit,
    -- House Edge Rate (%)
    CASE 
        WHEN COALESCE(dsp.daily_stake, 0) > 0 
        THEN (COALESCE(ds.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0)) / dsp.daily_stake * 100
        ELSE 0 
    END AS house_edge_rate_pct,
    -- 基准线
    8.0 AS benchmark_pct,
    -- 报警阈值
    4.0 AS alert_threshold_pct,
    -- 是否触发报警
    CASE 
        WHEN COALESCE(dsp.daily_stake, 0) > 0 
        AND (COALESCE(ds.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0)) / dsp.daily_stake * 100 < 4.0
        THEN true
        ELSE false
    END AS is_alert
FROM daily_stats ds
FULL OUTER JOIN daily_stake_payout dsp ON ds.date = dsp.date
FULL OUTER JOIN daily_costs dc ON COALESCE(ds.date, dsp.date) = dc.date
ORDER BY date;

-- 测试查询 1.3.2: House Edge Rate 趋势（按周，最近12周）
-- ============================================================================
WITH weekly_positions AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(t2.ts))::date AS week_start,
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
),
weekly_stake_payout AS (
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
),
weekly_stats AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(t2.ts))::date AS week_start,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS weekly_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(t2.ts))::date
),
weekly_costs AS (
    SELECT 
        DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS weekly_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
    GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
)
SELECT 
    COALESCE(ws.week_start, wsp.week_start, wc.week_start) AS week_start,
    COALESCE(wsp.weekly_stake, 0) AS weekly_stake,
    COALESCE(wsp.weekly_payout, 0) AS weekly_payout,
    COALESCE(ws.weekly_revenue, 0) AS weekly_revenue,
    COALESCE(wc.weekly_gas_cost, 0) AS weekly_gas_cost,
    COALESCE(ws.weekly_revenue, 0) - COALESCE(wc.weekly_gas_cost, 0) AS weekly_gross_profit,
    CASE 
        WHEN COALESCE(wsp.weekly_stake, 0) > 0 
        THEN (COALESCE(ws.weekly_revenue, 0) - COALESCE(wc.weekly_gas_cost, 0)) / wsp.weekly_stake * 100
        ELSE 0 
    END AS house_edge_rate_pct,
    8.0 AS benchmark_pct,
    4.0 AS alert_threshold_pct,
    CASE 
        WHEN COALESCE(wsp.weekly_stake, 0) > 0 
        AND (COALESCE(ws.weekly_revenue, 0) - COALESCE(wc.weekly_gas_cost, 0)) / wsp.weekly_stake * 100 < 4.0
        THEN true
        ELSE false
    END AS is_alert
FROM weekly_stats ws
FULL OUTER JOIN weekly_stake_payout wsp ON ws.week_start = wsp.week_start
FULL OUTER JOIN weekly_costs wc ON COALESCE(ws.week_start, wsp.week_start) = wc.week_start
ORDER BY week_start;

-- 测试查询 1.3.3: House Edge Rate 当前值（今日）
-- ============================================================================
WITH today_positions AS (
    SELECT 
        t1.ui_amount AS stake_amount,
        t2.ui_amount AS result_amount,
        t2.metadata->>'result' AS result
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint
),
today_stake_payout AS (
    SELECT 
        COALESCE(SUM(CASE WHEN kind = 'open_position' THEN ui_amount ELSE 0 END), 0) AS today_stake,
        COALESCE(SUM(CASE 
            WHEN kind = 'position_result' 
            AND metadata->>'result' = 'Won' 
            THEN ui_amount 
            ELSE 0 
        END), 0) AS today_payout
    FROM txn
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint
),
today_stats AS (
    SELECT 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Lose' THEN t1.ui_amount ELSE 0 END), 0) - 
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t2.ui_amount ELSE 0 END), 0) AS today_revenue
    FROM txn t1
    JOIN txn t2 ON t1.position_id = t2.position_id
    WHERE t1.kind = 'open_position'
      AND t2.kind = 'position_result'
      AND t2.ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint
),
today_costs AS (
    SELECT 
        COALESCE(SUM(CASE WHEN kind = 'withdraw' THEN balance ELSE 0 END), 0) AS today_gas_cost
    FROM gas_wallet_balance
    WHERE ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint
)
SELECT 
    TO_TIMESTAMP(EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint) AS today_start,
    NOW() AT TIME ZONE 'UTC' AS current_time,
    tsp.today_stake,
    tsp.today_payout,
    COALESCE(ts.today_revenue, 0) AS today_revenue,
    COALESCE(tc.today_gas_cost, 0) AS today_gas_cost,
    COALESCE(ts.today_revenue, 0) - COALESCE(tc.today_gas_cost, 0) AS today_gross_profit,
    CASE 
        WHEN tsp.today_stake > 0 
        THEN (COALESCE(ts.today_revenue, 0) - COALESCE(tc.today_gas_cost, 0)) / tsp.today_stake * 100
        ELSE 0 
    END AS house_edge_rate_pct,
    8.0 AS benchmark_pct,
    4.0 AS alert_threshold_pct,
    CASE 
        WHEN tsp.today_stake > 0 
        AND (COALESCE(ts.today_revenue, 0) - COALESCE(tc.today_gas_cost, 0)) / tsp.today_stake * 100 < 4.0
        THEN true
        ELSE false
    END AS is_alert
FROM today_stats ts, today_stake_payout tsp, today_costs tc;

-- ============================================================================
-- 测试完成说明
-- ============================================================================
-- 
-- 模块1（核心PnL概览）的测试查询已完成，包括：
-- 
-- 1.1 YearlyProgressBar - 年度Revenue和Stake进度条
--   - 1.1.1: 年度 Stake
--   - 1.1.2: 年度 Payout
--   - 1.1.3: 年度 Revenue（完整计算）
--   - 1.1.4: 年度数据按月汇总
--
-- 1.2 GrossProfitRateChart - Gross Profit Rate 趋势图
--   - 1.2.1: 按日期（最近30天）
--   - 1.2.2: 按周（最近12周）
--   - 1.2.3: 按月（最近12个月）
--
-- 1.3 HouseEdgeChart - House Edge Rate vs benchmark
--   - 1.3.1: 按日期（最近30天）
--   - 1.3.2: 按周（最近12周）
--   - 1.3.3: 当前值（今日）
--
-- 注意事项：
-- 1. Gas 成本从 gas_wallet_balance 表获取（kind = 'withdraw'）
-- 2. Affiliate rebate 和 User rebate 目前假设为0，需要从其他表获取
-- 3. 年度目标已配置：
--    - Total Stake 目标: $62,897,715
--    - Revenue 目标: $5,031,817
--    - House Edge Rate 目标: 8%
-- 4. 所有时间计算基于 UTC 0点
--
-- 下一步：测试模块2（用户增长与行为分析）
