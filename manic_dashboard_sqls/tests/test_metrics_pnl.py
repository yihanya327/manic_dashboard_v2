"""
测试 metrics_pnl.sql 中的所有查询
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
        "id": "1.1.1",
        "name": "年度 Stake（从年初至今）",
        "query": """
            SELECT 
                EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint AS year_start_ts,
                TO_TIMESTAMP(EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint) AS year_start_readable,
                COALESCE(SUM(ui_amount), 0) AS yearly_stake,
                COUNT(*) AS yearly_order_count
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint;
        """
    },
    {
        "id": "1.1.2",
        "name": "年度 Payout（从年初至今）",
        "query": """
            SELECT 
                COALESCE(SUM(ui_amount), 0) AS yearly_payout,
                COUNT(*) AS yearly_win_count
            FROM txn
            WHERE kind = 'position_result'
              AND metadata->>'result' = 'Won'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('year', NOW() AT TIME ZONE 'UTC'))::bigint;
        """
    },
    {
        "id": "1.1.3",
        "name": "年度 Revenue（完整计算）",
        "query": """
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
        """
    },
    {
        "id": "1.1.4",
        "name": "年度数据按月汇总（用于趋势图）",
        "query": """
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
        """
    },
    {
        "id": "1.2.1",
        "name": "Gross Profit Rate 趋势（按日期，最近30天）",
        "query": """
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
                0 AS daily_affiliate_rebate,
                0 AS daily_user_rebate,
                COALESCE(dc.daily_gas_cost, 0) AS daily_variable_costs,
                COALESCE(dr.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0) AS daily_gross_profit,
                CASE 
                    WHEN COALESCE(dr.daily_revenue, 0) > 0 
                    THEN (COALESCE(dr.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0)) / dr.daily_revenue * 100
                    ELSE 0 
                END AS gross_profit_rate_pct
            FROM daily_revenue dr
            FULL OUTER JOIN daily_stake_payout dsp ON dr.date = dsp.date
            FULL OUTER JOIN daily_costs dc ON COALESCE(dr.date, dsp.date) = dc.date
            ORDER BY date;
        """
    },
    {
        "id": "1.2.2",
        "name": "Gross Profit Rate 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "1.2.3",
        "name": "Gross Profit Rate 趋势（按月，最近12个月）",
        "query": """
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
        """
    },
    {
        "id": "1.3.1",
        "name": "House Edge Rate 趋势（按日期，最近30天）",
        "query": """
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
                COALESCE(ds.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0) AS daily_gross_profit,
                CASE 
                    WHEN COALESCE(dsp.daily_stake, 0) > 0 
                    THEN (COALESCE(ds.daily_revenue, 0) - COALESCE(dc.daily_gas_cost, 0)) / dsp.daily_stake * 100
                    ELSE 0 
                END AS house_edge_rate_pct,
                8.0 AS benchmark_pct,
                4.0 AS alert_threshold_pct,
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
        """
    },
    {
        "id": "1.3.2",
        "name": "House Edge Rate 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "1.3.3",
        "name": "House Edge Rate 当前值（今日）",
        "query": """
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
    report_file = test_results_dir / f"test_report_pnl_{timestamp}.md"
    json_file = test_results_dir / f"test_report_pnl_{timestamp}.json"
    
    results = {
        "test_time": datetime.now().isoformat(),
        "total_queries": len(TEST_QUERIES),
        "passed": 0,
        "failed": 0,
        "queries": []
    }
    
    report_lines = []
    report_lines.append("# PnL Metrics SQL 测试报告\n")
    report_lines.append(f"**测试时间**: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
    report_lines.append(f"**测试文件**: `metrics_pnl.sql`\n")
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
