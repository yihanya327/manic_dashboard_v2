"""
测试 metrics_pricing_winrate.sql 中的所有查询
生成测试报告
"""
import asyncio
import json
import sys
from datetime import datetime
from pathlib import Path

# 添加上一级目录到路径，以便导入 connect_manic_db
sys.path.insert(0, str(Path(__file__).parent.parent))
from connect_manic_db import ManicDBConnection, USE_SSH_TUNNEL


# 测试查询定义
TEST_QUERIES = [
    {
        "id": "3.1.1",
        "name": "user_win_rate_by_count 趋势（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "3.1.2",
        "name": "user_win_rate_by_count 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "3.1.3",
        "name": "user_win_rate_by_count 趋势（按月，最近12个月）",
        "query": """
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
        """
    },
    {
        "id": "3.2.1",
        "name": "user_win_rate_by_stake 趋势（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "3.2.2",
        "name": "user_win_rate_by_stake 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "3.2.3",
        "name": "user_win_rate_by_stake 趋势（按月，最近12个月）",
        "query": """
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
        """
    },
    {
        "id": "3.3.1",
        "name": "user_win_rate_by_timeframe（按时间段分组）",
        "query": """
WITH opened_positions AS (
    SELECT 
        t1.position_id,
        t1.ui_amount AS stake_amount,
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
        """
    },
    {
        "id": "3.4.1",
        "name": "Payout (by stake 加权平均) 趋势（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "3.4.2",
        "name": "Payout by multiplier（按倍数分组）",
        "query": """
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
        """
    },
    {
        "id": "3.5.1",
        "name": "IV vs user win rate（按IV区间分组）",
        "query": """
WITH position_iv AS (
    SELECT 
        t1.position_id,
        t1.ui_amount AS stake_amount,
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
        """
    },
    {
        "id": "3.6.1",
        "name": "IV vs Gross Profit（按IV区间分组）",
        "query": """
WITH position_iv AS (
    SELECT 
        DATE_TRUNC('day', TO_TIMESTAMP(t1.ts))::date AS date,
        t1.position_id,
        t1.ui_amount AS stake_amount,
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
        """
    },
    {
        "id": "3.7.1",
        "name": "预警系统 - 检查 win rate 和 payout 是否偏离基准（今日）",
        "query": """
WITH current_stats AS (
    SELECT 
        COUNT(CASE WHEN t2.metadata->>'result' = 'Won' THEN 1 END)::numeric / 
        NULLIF(COUNT(DISTINCT t1.position_id), 0) AS current_win_rate_by_count,
        COALESCE(SUM(CASE WHEN t2.metadata->>'result' = 'Won' THEN t1.ui_amount ELSE 0 END), 0)::numeric / 
        NULLIF(SUM(t1.ui_amount), 0) AS current_win_rate_by_stake,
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
    COALESCE(cs.current_win_rate_by_count, 0) AS current_win_rate_by_count,
    COALESCE(cs.current_win_rate_by_stake, 0) AS current_win_rate_by_stake,
    COALESCE(cs.current_payout_rate, 0) AS current_payout_rate,
    COALESCE(bs.baseline_win_rate_by_count, 0) AS baseline_win_rate_by_count,
    COALESCE(bs.baseline_win_rate_by_stake, 0) AS baseline_win_rate_by_stake,
    COALESCE(bs.baseline_payout_rate, 0) AS baseline_payout_rate,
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
    CASE 
        WHEN COALESCE(cs.current_win_rate_by_stake, 0) > 0 AND COALESCE(cs.current_payout_rate, 0) > 0
        THEN ROUND(((1 - cs.current_win_rate_by_stake * cs.current_payout_rate) * 100)::numeric, 2)
        ELSE 0 
    END AS calculated_house_edge_rate_pct,
    CASE 
        WHEN ABS(COALESCE(cs.current_win_rate_by_count, 0) - COALESCE(bs.baseline_win_rate_by_count, 0)) / NULLIF(COALESCE(bs.baseline_win_rate_by_count, 0), 0) > 0.1 
        OR ABS(COALESCE(cs.current_win_rate_by_stake, 0) - COALESCE(bs.baseline_win_rate_by_stake, 0)) / NULLIF(COALESCE(bs.baseline_win_rate_by_stake, 0), 0) > 0.1
        OR ABS(COALESCE(cs.current_payout_rate, 0) - COALESCE(bs.baseline_payout_rate, 0)) / NULLIF(COALESCE(bs.baseline_payout_rate, 0), 0) > 0.1
        THEN true
        ELSE false
    END AS is_alert
FROM current_stats cs, baseline_stats bs;
        """
    }
]

def format_value(value):
    """格式化值以便显示"""
    if value is None:
        return "NULL"
    if isinstance(value, (int, float)):
        if isinstance(value, float):
            return f"{value:.6f}"
        return str(value)
    if isinstance(value, (dict, list)):
        return json.dumps(value, default=str)
    return str(value)


async def run_test():
    """运行所有测试查询"""
    db_manager = ManicDBConnection(use_ssh_tunnel=USE_SSH_TUNNEL)
    
    # 创建测试结果目录
    test_results_dir = Path(__file__).parent / "test_results"
    test_results_dir.mkdir(exist_ok=True)
    
    # 生成报告文件名
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    report_file = test_results_dir / f"test_report_pricing_winrate_{timestamp}.md"
    json_file = test_results_dir / f"test_report_pricing_winrate_{timestamp}.json"
    
    results = {
        "test_time": datetime.now().isoformat(),
        "total_queries": len(TEST_QUERIES),
        "passed": 0,
        "failed": 0,
        "queries": []
    }
    
    report_lines = []
    report_lines.append("# 定价与胜率 Metrics SQL 测试报告\n")
    report_lines.append(f"**测试时间**: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
    report_lines.append(f"**测试文件**: `metrics_pricing_winrate.sql`\n")
    report_lines.append(f"**总查询数**: {len(TEST_QUERIES)}\n\n")
    report_lines.append("---\n\n")
    
    try:
        await db_manager.connect()
        print(f"数据库连接成功，开始测试...\n")
        
        for i, test_query in enumerate(TEST_QUERIES, 1):
            query_id = test_query["id"]
            query_name = test_query["name"]
            query_sql = test_query["query"]
            
            print(f"[{i}/{len(TEST_QUERIES)}] 测试查询 {query_id}: {query_name}")
            
            query_result = {
                "id": query_id,
                "name": query_name,
                "status": "unknown",
                "error": None,
                "execution_time_ms": None,
                "row_count": 0,
                "sample_data": []
            }
            
            try:
                import time
                start_time = time.time()
                
                rows = await db_manager.execute_query(query_sql)
                
                execution_time = (time.time() - start_time) * 1000  # 转换为毫秒
                
                query_result["status"] = "success"
                query_result["execution_time_ms"] = round(execution_time, 2)
                query_result["row_count"] = len(rows)
                
                # 保存前5条数据作为示例
                for row in rows[:5]:
                    row_dict = {}
                    for key, value in row.items():
                        row_dict[key] = format_value(value)
                    query_result["sample_data"].append(row_dict)
                
                results["passed"] += 1
                print(f"  ✓ 成功 - 返回 {len(rows)} 行，耗时 {execution_time:.2f}ms\n")
                
            except Exception as e:
                query_result["status"] = "failed"
                query_result["error"] = str(e)
                results["failed"] += 1
                print(f"  ✗ 失败 - {str(e)}\n")
            
            results["queries"].append(query_result)
            
            # 生成报告内容
            report_lines.append(f"## 查询 {query_id}: {query_name}\n\n")
            report_lines.append(f"**状态**: {'✅ 成功' if query_result['status'] == 'success' else '❌ 失败'}\n\n")
            
            if query_result["status"] == "success":
                report_lines.append(f"- **执行时间**: {query_result['execution_time_ms']} ms\n")
                report_lines.append(f"- **返回行数**: {query_result['row_count']}\n\n")
                
                if query_result["row_count"] > 0:
                    report_lines.append("### 示例数据（前5条）\n\n")
                    report_lines.append("```\n")
                    
                    # 显示表头
                    if query_result["sample_data"]:
                        headers = list(query_result["sample_data"][0].keys())
                        header_line = " | ".join(headers)
                        report_lines.append(header_line + "\n")
                        report_lines.append("-" * len(header_line) + "\n")
                        
                        # 显示数据行
                        for row in query_result["sample_data"]:
                            row_values = [str(row.get(h, ""))[:50] for h in headers]  # 限制每列长度
                            report_lines.append(" | ".join(row_values) + "\n")
                    
                    report_lines.append("```\n\n")
            else:
                report_lines.append(f"**错误信息**:\n\n")
                report_lines.append(f"```\n{query_result['error']}\n```\n\n")
            
            report_lines.append("---\n\n")
        
        # 生成总结
        report_lines.append("## 测试总结\n\n")
        report_lines.append(f"- **总查询数**: {results['total_queries']}\n")
        report_lines.append(f"- **成功**: {results['passed']} ✅\n")
        report_lines.append(f"- **失败**: {results['failed']} ❌\n")
        report_lines.append(f"- **成功率**: {results['passed'] / results['total_queries'] * 100:.1f}%\n\n")
        
        if results["failed"] == 0:
            report_lines.append("🎉 **所有查询测试通过！**\n")
        else:
            report_lines.append("⚠️ **部分查询测试失败，请检查错误信息。**\n")
        
    except Exception as e:
        error_msg = f"测试过程中发生错误: {str(e)}"
        print(f"\n{error_msg}\n")
        report_lines.append(f"## 测试错误\n\n{error_msg}\n")
        results["error"] = error_msg
        
    finally:
        await db_manager.close()
    
    # 写入报告文件
    with open(report_file, 'w', encoding='utf-8') as f:
        f.writelines(report_lines)
    
    # 写入 JSON 文件
    with open(json_file, 'w', encoding='utf-8') as f:
        json.dump(results, f, indent=2, ensure_ascii=False)
    
    print(f"\n测试完成！")
    print(f"报告已保存到: {report_file}")
    print(f"JSON 数据已保存到: {json_file}")
    print(f"\n测试结果: {results['passed']}/{results['total_queries']} 成功")


if __name__ == '__main__':
    asyncio.run(run_test())
