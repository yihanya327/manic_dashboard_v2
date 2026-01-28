-- ============================================================================
-- Dashboard SQL 函数集合
-- ============================================================================
-- 
-- 说明：
-- 1. 所有函数都提供两个版本：当日数据（_today）和历史数据（_historical）
-- 2. 当日数据：从今天 00:00:00 UTC 开始
-- 3. 历史数据：支持时间范围参数，默认全部历史数据
-- 4. Price Difference = spot_price - boundary_price (strike_price)
-- 

-- ============================================================================
-- 一、Leverage/Multiplier 分布
-- ============================================================================

-- 1.1 当日 Leverage 分布（原始数据，用于分组）
CREATE OR REPLACE FUNCTION get_leverage_distribution_raw_today()
RETURNS TABLE (
    multiplier numeric,
    position_count bigint,
    user_count bigint,
    volume numeric,
    avg_bet_amount numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    SELECT 
        COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
        COUNT(*)::bigint AS position_count,
        COUNT(DISTINCT t.owner)::bigint AS user_count,
        COALESCE(SUM(t.ui_amount), 0) AS volume,
        ROUND(COALESCE(AVG(t.ui_amount), 0)::numeric, 2) AS avg_bet_amount
    FROM txn t
    WHERE t.kind = 'open_position'
      AND t.ts >= today_start
    GROUP BY COALESCE((t.metadata->>'multiplier')::numeric, 1.0)
    ORDER BY multiplier;
END;
$$ LANGUAGE plpgsql;

-- 1.2 当日 Leverage 分布（分组后：1x单独，其他每10x一档：10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_leverage_distribution_today()
RETURNS TABLE (
    multiplier_bucket text,
    position_count bigint,
    user_count bigint,
    volume numeric,
    avg_bet_amount numeric,
    percentage_of_total numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH leverage_stats AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            COUNT(*) AS position_count,
            COUNT(DISTINCT t.owner) AS user_count,
            SUM(t.ui_amount) AS volume,
            AVG(t.ui_amount) AS avg_bet_amount
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
        GROUP BY COALESCE((t.metadata->>'multiplier')::numeric, 1.0)
    ),
    grouped_stats AS (
        SELECT 
            CASE 
                WHEN ls.multiplier = 1.0 THEN '1x'
                WHEN ls.multiplier > 1.0 AND ls.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(ls.multiplier / 10) * 10)::text || '-' || (FLOOR(ls.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket,
            ls.position_count,
            ls.user_count,
            ls.volume,
            ls.avg_bet_amount
        FROM leverage_stats ls
    ),
    aggregated_stats AS (
        SELECT 
            gs.multiplier_bucket AS mb,
            SUM(gs.position_count) AS pc,
            SUM(gs.user_count) AS uc,
            SUM(gs.volume) AS vol,
            AVG(gs.avg_bet_amount) AS aba
        FROM grouped_stats gs
        GROUP BY gs.multiplier_bucket
    ),
    total_stats AS (
        SELECT SUM(ags.pc) AS total_positions
        FROM aggregated_stats ags
    ),
    final_result AS (
        SELECT 
            ags.mb AS mb,
            ags.pc AS pc,
            ags.uc AS uc,
            COALESCE(ags.vol, 0) AS vol,
            ROUND(COALESCE(ags.aba, 0)::numeric, 2) AS aba,
            CASE 
                WHEN ts.total_positions > 0 THEN 
                    ROUND(ags.pc::numeric / ts.total_positions::numeric * 100, 2)::numeric
                ELSE 0::numeric
            END AS pot
        FROM aggregated_stats ags
        CROSS JOIN total_stats ts
    )
    SELECT 
        fr.mb AS multiplier_bucket,
        fr.pc::bigint AS position_count,
        fr.uc::bigint AS user_count,
        fr.vol::numeric AS volume,
        fr.aba::numeric AS avg_bet_amount,
        fr.pot::numeric AS percentage_of_total
    FROM final_result fr
    ORDER BY 
        CASE WHEN fr.mb = '1x' THEN 0 ELSE 1 END,
        CASE 
            WHEN fr.mb = '1x' THEN 0
            ELSE (regexp_split_to_array(fr.mb, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 1.3 历史 Leverage 分布（原始数据）
CREATE OR REPLACE FUNCTION get_leverage_distribution_raw_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier numeric,
    position_count bigint,
    user_count bigint,
    volume numeric,
    avg_bet_amount numeric
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
        COUNT(*)::bigint AS position_count,
        COUNT(DISTINCT t.owner)::bigint AS user_count,
        COALESCE(SUM(t.ui_amount), 0) AS volume,
        ROUND(COALESCE(AVG(t.ui_amount), 0)::numeric, 2) AS avg_bet_amount
    FROM txn t
    WHERE t.kind = 'open_position'
      AND (start_time IS NULL OR t.ts >= start_time)
      AND (end_time IS NULL OR t.ts <= end_time)
    GROUP BY COALESCE((t.metadata->>'multiplier')::numeric, 1.0)
    ORDER BY multiplier;
END;
$$ LANGUAGE plpgsql;

-- 1.4 历史 Leverage 分布（分组后：1x单独，其他每10x一档）
CREATE OR REPLACE FUNCTION get_leverage_distribution_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier_bucket text,
    position_count bigint,
    user_count bigint,
    volume numeric,
    avg_bet_amount numeric,
    percentage_of_total numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH leverage_stats AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            COUNT(*) AS position_count,
            COUNT(DISTINCT t.owner) AS user_count,
            SUM(t.ui_amount) AS volume,
            AVG(t.ui_amount) AS avg_bet_amount
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
        GROUP BY COALESCE((t.metadata->>'multiplier')::numeric, 1.0)
    ),
    grouped_stats AS (
        SELECT 
            CASE 
                WHEN ls.multiplier = 1.0 THEN '1x'
                WHEN ls.multiplier > 1.0 AND ls.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR((ls.multiplier - 1) / 10) * 10 + 10)::text || '-' || (FLOOR((ls.multiplier - 1) / 10) * 10 + 20)::text || 'x'
            END AS mb,
            ls.position_count,
            ls.user_count,
            ls.volume,
            ls.avg_bet_amount
        FROM leverage_stats ls
    ),
    aggregated_stats AS (
        SELECT 
            gs.mb AS multiplier_bucket,
            SUM(gs.position_count)::bigint AS position_count,
            SUM(gs.user_count)::bigint AS user_count,
            SUM(gs.volume) AS volume,
            AVG(gs.avg_bet_amount) AS avg_bet_amount
        FROM grouped_stats gs
        GROUP BY gs.mb
    ),
    total_stats AS (
        SELECT SUM(ags.position_count) AS total_positions
        FROM aggregated_stats ags
    )
    SELECT 
        ags.multiplier_bucket,
        ags.position_count::bigint,
        ags.user_count::bigint,
        COALESCE(ags.volume, 0)::numeric AS volume,
        ROUND(COALESCE(ags.avg_bet_amount, 0)::numeric, 2) AS avg_bet_amount,
        CASE 
            WHEN ts.total_positions > 0 THEN 
                ROUND(ags.position_count::numeric / ts.total_positions::numeric * 100, 2)
            ELSE 0
        END AS percentage_of_total
    FROM aggregated_stats ags
    CROSS JOIN total_stats ts
    ORDER BY 
        CASE WHEN ags.multiplier_bucket = '1x' THEN 0 ELSE 1 END,
        CASE 
            WHEN ags.multiplier_bucket = '1x' THEN 0
            ELSE (regexp_split_to_array(ags.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 二、Price Difference 统计（按 Multiplier）
-- ============================================================================

-- 2.1 当日 Price Difference 统计（按 Multiplier）
CREATE OR REPLACE FUNCTION get_price_difference_by_multiplier_today()
RETURNS TABLE (
    multiplier numeric,
    position_count bigint,
    asset text,
    direction text,
    avg_spot_price numeric,
    avg_strike_price numeric,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    min_price_diff numeric,
    max_price_diff numeric,
    stddev_price_diff numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            t.metadata->>'side' AS direction,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'boundary_price')::numeric AS strike_price,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    )
    SELECT 
        pd.multiplier,
        COUNT(*)::bigint AS position_count,
        pd.asset,
        pd.direction,
        ROUND(AVG(pd.spot_price)::numeric, 2) AS avg_spot_price,
        ROUND(AVG(pd.strike_price)::numeric, 2) AS avg_strike_price,
        ROUND(AVG(pd.price_diff)::numeric, 4) AS avg_price_diff,
        ROUND(AVG(pd.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pd.price_diff)::numeric, 4) AS median_price_diff,
        ROUND(MIN(pd.price_diff)::numeric, 4) AS min_price_diff,
        ROUND(MAX(pd.price_diff)::numeric, 4) AS max_price_diff,
        ROUND(STDDEV(pd.price_diff)::numeric, 4) AS stddev_price_diff
    FROM price_data pd
    GROUP BY pd.multiplier, pd.asset, pd.direction
    ORDER BY pd.multiplier, pd.asset, pd.direction;
END;
$$ LANGUAGE plpgsql;

-- 2.2 历史 Price Difference 统计（按 Multiplier）
CREATE OR REPLACE FUNCTION get_price_difference_by_multiplier_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier numeric,
    position_count bigint,
    asset text,
    direction text,
    avg_spot_price numeric,
    avg_strike_price numeric,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    min_price_diff numeric,
    max_price_diff numeric,
    stddev_price_diff numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            t.metadata->>'side' AS direction,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'boundary_price')::numeric AS strike_price,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    )
    SELECT 
        pd.multiplier,
        COUNT(*)::bigint AS position_count,
        pd.asset,
        pd.direction,
        ROUND(AVG(pd.spot_price)::numeric, 2) AS avg_spot_price,
        ROUND(AVG(pd.strike_price)::numeric, 2) AS avg_strike_price,
        ROUND(AVG(pd.price_diff)::numeric, 4) AS avg_price_diff,
        ROUND(AVG(pd.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pd.price_diff)::numeric, 4) AS median_price_diff,
        ROUND(MIN(pd.price_diff)::numeric, 4) AS min_price_diff,
        ROUND(MAX(pd.price_diff)::numeric, 4) AS max_price_diff,
        ROUND(STDDEV(pd.price_diff)::numeric, 4) AS stddev_price_diff
    FROM price_data pd
    GROUP BY pd.multiplier, pd.asset, pd.direction
    ORDER BY pd.multiplier, pd.asset, pd.direction;
END;
$$ LANGUAGE plpgsql;

-- 2.3 当日 Price Difference 汇总（按 Multiplier 区间和币种，移除标准差）
-- Multiplier 区间：1x, 10-20x, 20-30x, 30-40x, ...（每10x一档）
DROP FUNCTION IF EXISTS get_price_difference_summary_by_asset_today();
CREATE OR REPLACE FUNCTION get_price_difference_summary_by_asset_today()
RETURNS TABLE (
    multiplier_bucket text,
    asset_name text,
    position_count bigint,
    avg_spot_price numeric,
    avg_strike_price numeric,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    median_price_diff_pct numeric,
    min_price_diff numeric,
    max_price_diff numeric,
    percentage_of_total numeric
) AS $func$
    WITH today_start AS (
        SELECT EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint AS ts
    ),
    price_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset_name,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'boundary_price')::numeric AS strike_price,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t, today_start ts
        WHERE t.kind = 'open_position'
          AND t.ts >= ts.ts
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    ),
    price_data_with_bucket AS (
        SELECT 
            pd.multiplier,
            pd.asset_name,
            pd.spot_price,
            pd.strike_price,
            pd.price_diff,
            pd.price_diff_pct,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM price_data pd
    ),
    total_stats AS (
        SELECT 
            sub.asset_col AS asset_name,
            SUM(sub.position_count) AS total_positions
        FROM (
            SELECT 
                pdb.asset_name AS asset_col,
                COUNT(*) AS position_count
            FROM price_data_with_bucket pdb
            GROUP BY pdb.asset_name
        ) sub
        GROUP BY sub.asset_col
    ),
    aggregated_result AS (
        SELECT 
            pdb.multiplier_bucket,
            pdb.asset_name AS asset_col,
            COUNT(*)::bigint AS position_count,
            ROUND(AVG(pdb.spot_price)::numeric, 2) AS avg_spot_price,
            ROUND(AVG(pdb.strike_price)::numeric, 2) AS avg_strike_price,
            ROUND(AVG(pdb.price_diff)::numeric, 4) AS avg_price_diff,
            ROUND(AVG(pdb.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff)::numeric, 4) AS median_price_diff,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff_pct)::numeric, 4) AS median_price_diff_pct,
            ROUND(MIN(pdb.price_diff)::numeric, 4) AS min_price_diff,
            ROUND(MAX(pdb.price_diff)::numeric, 4) AS max_price_diff,
            ts.total_positions AS total_pos
        FROM price_data_with_bucket pdb
        JOIN total_stats ts ON pdb.asset_name = ts.asset_name
        GROUP BY pdb.multiplier_bucket, pdb.asset_name, ts.total_positions
    ),
    final_result AS (
        SELECT 
            ar.multiplier_bucket,
            ar.asset_col,
            ar.position_count,
            ar.avg_spot_price,
            ar.avg_strike_price,
            ar.avg_price_diff,
            ar.avg_price_diff_pct,
            ar.median_price_diff,
            ar.median_price_diff_pct,
            ar.min_price_diff,
            ar.max_price_diff,
            CASE 
                WHEN ar.total_pos > 0 THEN 
                    ROUND(ar.position_count::numeric / ar.total_pos::numeric * 100, 2)
                ELSE 0
            END AS percentage_of_total
        FROM aggregated_result ar
    )
    SELECT 
        fr.multiplier_bucket,
        fr.asset_col,
        fr.position_count,
        fr.avg_spot_price,
        fr.avg_strike_price,
        fr.avg_price_diff,
        fr.avg_price_diff_pct,
        fr.median_price_diff,
        fr.median_price_diff_pct,
        fr.min_price_diff,
        fr.max_price_diff,
        fr.percentage_of_total
    FROM final_result fr
    ORDER BY 2,
        CASE 
            WHEN fr.multiplier_bucket = '1x' THEN 0
            WHEN fr.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(fr.multiplier_bucket, '-'))[1]::numeric
        END;
$func$ LANGUAGE sql;

-- 2.4 当日 Price Difference 汇总（按 Multiplier 分组：1x, 1-10x, 10-20x, ...）
CREATE OR REPLACE FUNCTION get_price_difference_summary_today()
RETURNS TABLE (
    multiplier_bucket text,
    position_count bigint,
    avg_spot_price numeric,
    avg_strike_price numeric,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    median_price_diff_pct numeric,
    min_price_diff numeric,
    max_price_diff numeric,
    percentage_of_total numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'boundary_price')::numeric AS strike_price,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    ),
    price_data_with_bucket AS (
        SELECT 
            pd.multiplier,
            pd.spot_price,
            pd.strike_price,
            pd.price_diff,
            pd.price_diff_pct,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM price_data pd
    ),
    total_stats AS (
        SELECT COUNT(*) AS total_positions
        FROM price_data_with_bucket
    ),
    aggregated_result AS (
        SELECT 
            pdb.multiplier_bucket,
            COUNT(*)::bigint AS position_count,
            ROUND(AVG(pdb.spot_price)::numeric, 2) AS avg_spot_price,
            ROUND(AVG(pdb.strike_price)::numeric, 2) AS avg_strike_price,
            ROUND(AVG(pdb.price_diff)::numeric, 4) AS avg_price_diff,
            ROUND(AVG(pdb.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff)::numeric, 4) AS median_price_diff,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff_pct)::numeric, 4) AS median_price_diff_pct,
            ROUND(MIN(pdb.price_diff)::numeric, 4) AS min_price_diff,
            ROUND(MAX(pdb.price_diff)::numeric, 4) AS max_price_diff,
            ts.total_positions AS total_pos
        FROM price_data_with_bucket pdb
        CROSS JOIN total_stats ts
        GROUP BY pdb.multiplier_bucket, ts.total_positions
    ),
    final_result AS (
        SELECT 
            ar.multiplier_bucket,
            ar.position_count,
            ar.avg_spot_price,
            ar.avg_strike_price,
            ar.avg_price_diff,
            ar.avg_price_diff_pct,
            ar.median_price_diff,
            ar.median_price_diff_pct,
            ar.min_price_diff,
            ar.max_price_diff,
            CASE 
                WHEN ar.total_pos > 0 THEN 
                    ROUND(ar.position_count::numeric / ar.total_pos::numeric * 100, 2)::numeric
                ELSE 0::numeric
            END AS percentage_of_total
        FROM aggregated_result ar
    )
    SELECT 
        fr.multiplier_bucket,
        fr.position_count,
        fr.avg_spot_price,
        fr.avg_strike_price,
        fr.avg_price_diff,
        fr.avg_price_diff_pct,
        fr.median_price_diff,
        fr.median_price_diff_pct,
        fr.min_price_diff,
        fr.max_price_diff,
        fr.percentage_of_total
    FROM final_result fr
    ORDER BY 
        CASE WHEN fr.multiplier_bucket = '1x' THEN 0 ELSE 1 END,
        CASE 
            WHEN fr.multiplier_bucket = '1x' THEN 0
            WHEN fr.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(fr.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 2.6 历史 Price Difference 汇总（按 Multiplier 分组：1x, 1-10x, 10-20x, ...）
CREATE OR REPLACE FUNCTION get_price_difference_summary_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier_bucket text,
    position_count bigint,
    avg_spot_price numeric,
    avg_strike_price numeric,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    median_price_diff_pct numeric,
    min_price_diff numeric,
    max_price_diff numeric,
    percentage_of_total numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'boundary_price')::numeric AS strike_price,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    ),
    price_data_with_bucket AS (
        SELECT 
            pd.multiplier,
            pd.spot_price,
            pd.strike_price,
            pd.price_diff,
            pd.price_diff_pct,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM price_data pd
    ),
    total_stats AS (
        SELECT COUNT(*) AS total_positions
        FROM price_data_with_bucket
    ),
    aggregated_result AS (
        SELECT 
            pdb.multiplier_bucket,
            COUNT(*)::bigint AS position_count,
            ROUND(AVG(pdb.spot_price)::numeric, 2) AS avg_spot_price,
            ROUND(AVG(pdb.strike_price)::numeric, 2) AS avg_strike_price,
            ROUND(AVG(pdb.price_diff)::numeric, 4) AS avg_price_diff,
            ROUND(AVG(pdb.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff)::numeric, 4) AS median_price_diff,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff_pct)::numeric, 4) AS median_price_diff_pct,
            ROUND(MIN(pdb.price_diff)::numeric, 4) AS min_price_diff,
            ROUND(MAX(pdb.price_diff)::numeric, 4) AS max_price_diff,
            ts.total_positions AS total_pos
        FROM price_data_with_bucket pdb
        CROSS JOIN total_stats ts
        GROUP BY pdb.multiplier_bucket, ts.total_positions
    ),
    final_result AS (
        SELECT 
            ar.multiplier_bucket,
            ar.position_count,
            ar.avg_spot_price,
            ar.avg_strike_price,
            ar.avg_price_diff,
            ar.avg_price_diff_pct,
            ar.median_price_diff,
            ar.median_price_diff_pct,
            ar.min_price_diff,
            ar.max_price_diff,
            CASE 
                WHEN ar.total_pos > 0 THEN 
                    ROUND(ar.position_count::numeric / ar.total_pos::numeric * 100, 2)::numeric
                ELSE 0::numeric
            END AS percentage_of_total
        FROM aggregated_result ar
    )
    SELECT 
        fr.multiplier_bucket,
        fr.position_count,
        fr.avg_spot_price,
        fr.avg_strike_price,
        fr.avg_price_diff,
        fr.avg_price_diff_pct,
        fr.median_price_diff,
        fr.median_price_diff_pct,
        fr.min_price_diff,
        fr.max_price_diff,
        fr.percentage_of_total
    FROM final_result fr
    ORDER BY 
        CASE WHEN fr.multiplier_bucket = '1x' THEN 0 ELSE 1 END,
        CASE 
            WHEN fr.multiplier_bucket = '1x' THEN 0
            WHEN fr.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(fr.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 三、胜率统计（按 Multiplier）
-- ============================================================================

-- 3.1 当日胜率统计（按 Multiplier 区间：1x, 10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_winrate_by_multiplier_today()
RETURNS TABLE (
    multiplier_bucket text,
    total_positions bigint,
    win_count bigint,
    loss_count bigint,
    winrate_percentage numeric,
    total_profit_loss numeric,
    platform_profit_order_ratio numeric,
    platform_loss_order_ratio numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH position_results AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            t2.metadata->>'result' AS result,
            t1.ui_amount AS bet_amount,
            t2.ui_amount AS result_amount,
            CASE 
                WHEN t2.metadata->>'result' = 'Won' THEN 1 
                ELSE 0 
            END AS is_win
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND t2.ts >= today_start
    ),
    position_results_with_bucket AS (
        SELECT 
            pr.*,
            CASE 
                WHEN pr.multiplier = 1.0 THEN '1x'
                WHEN pr.multiplier > 1.0 AND pr.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pr.multiplier / 10) * 10)::text || '-' || (FLOOR(pr.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket,
            -- 根据 business_indicators_by_mode.sql 的注释：
            -- position_result 的 ui_amount：
            --   - 用户赢了：ui_amount > 0，是纯赔付（不含本金）
            --   - 用户输了：ui_amount < 0，是损失的本金（负数）
            -- 平台盈亏计算（与 business_indicators_by_mode.sql 一致）：
            --   payin = SUM(CASE WHEN ui_amount < 0 THEN ABS(ui_amount) ELSE 0 END) - 用户输掉的本金
            --   payout = SUM(CASE WHEN ui_amount > 0 THEN ui_amount ELSE 0 END) - 平台支付的纯赔付
            --   平台盈利 = payin - payout
            CASE 
                WHEN pr.is_win = 1 THEN -pr.result_amount  -- 平台支付纯赔付（负数，亏损）
                ELSE ABS(pr.result_amount)                  -- 平台获得本金（正数，盈利），result_amount < 0
            END AS profit_loss
        FROM position_results pr
    )
    SELECT 
        prb.multiplier_bucket,
        COUNT(*)::bigint AS total_positions,
        SUM(prb.is_win)::bigint AS win_count,
        (COUNT(*) - SUM(prb.is_win))::bigint AS loss_count,
        CASE 
            WHEN COUNT(*) > 0 THEN 
                ROUND(SUM(prb.is_win)::numeric / COUNT(*)::numeric * 100, 2)::numeric
            ELSE 0::numeric
        END AS winrate_percentage,
        COALESCE(SUM(prb.profit_loss), 0)::numeric AS total_profit_loss,
        -- 平台盈利订单数比例 = 用户亏损订单数比例（用户输了，平台盈利）
        CASE 
            WHEN COUNT(*) > 0 THEN 
                ROUND((COUNT(*) - SUM(prb.is_win))::numeric / COUNT(*)::numeric * 100, 2)::numeric
            ELSE 0::numeric
        END AS platform_profit_order_ratio,
        -- 平台亏损订单数比例 = 用户盈利订单数比例（用户赢了，平台亏损）
        CASE 
            WHEN COUNT(*) > 0 THEN 
                ROUND(SUM(prb.is_win)::numeric / COUNT(*)::numeric * 100, 2)::numeric
            ELSE 0::numeric
        END AS platform_loss_order_ratio
    FROM position_results_with_bucket prb
    GROUP BY prb.multiplier_bucket
    ORDER BY 
        CASE WHEN prb.multiplier_bucket = '1x' THEN 0 
             WHEN prb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN prb.multiplier_bucket = '1x' THEN 0
            WHEN prb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(prb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 3.2 历史胜率统计（按 Multiplier 区间：1x, 10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_winrate_by_multiplier_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier_bucket text,
    total_positions bigint,
    win_count bigint,
    loss_count bigint,
    winrate_percentage numeric,
    total_profit_loss numeric,
    avg_profit_per_win numeric,
    avg_loss_per_loss numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH position_results AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            t2.metadata->>'result' AS result,
            t1.ui_amount AS bet_amount,
            t2.ui_amount AS result_amount,
            CASE 
                WHEN t2.metadata->>'result' = 'Won' THEN 1 
                ELSE 0 
            END AS is_win
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND (start_time IS NULL OR t2.ts >= start_time)
          AND (end_time IS NULL OR t2.ts <= end_time)
    ),
    position_results_with_bucket AS (
        SELECT 
            pr.*,
            CASE 
                WHEN pr.multiplier = 1.0 THEN '1x'
                WHEN pr.multiplier > 1.0 AND pr.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pr.multiplier / 10) * 10)::text || '-' || (FLOOR(pr.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket,
            -- 根据 business_indicators_by_mode.sql 的注释：
            -- position_result 的 ui_amount：
            --   - 用户赢了：ui_amount > 0，是纯赔付（不含本金）
            --   - 用户输了：ui_amount < 0，是损失的本金（负数）
            -- 平台盈亏计算（与 business_indicators_by_mode.sql 一致）：
            --   payin = SUM(CASE WHEN ui_amount < 0 THEN ABS(ui_amount) ELSE 0 END) - 用户输掉的本金
            --   payout = SUM(CASE WHEN ui_amount > 0 THEN ui_amount ELSE 0 END) - 平台支付的纯赔付
            --   平台盈利 = payin - payout
            CASE 
                WHEN pr.is_win = 1 THEN -pr.result_amount  -- 平台支付纯赔付（负数，亏损）
                ELSE ABS(pr.result_amount)                  -- 平台获得本金（正数，盈利），result_amount < 0
            END AS profit_loss
        FROM position_results pr
    )
    SELECT 
        prb.multiplier_bucket,
        COUNT(*)::bigint AS total_positions,
        SUM(prb.is_win)::bigint AS win_count,
        (COUNT(*) - SUM(prb.is_win))::bigint AS loss_count,
        CASE 
            WHEN COUNT(*) > 0 THEN 
                ROUND(SUM(prb.is_win)::numeric / COUNT(*)::numeric * 100, 2)::numeric
            ELSE 0::numeric
        END AS winrate_percentage,
        COALESCE(SUM(prb.profit_loss), 0)::numeric AS total_profit_loss,
        -- 平台盈利订单数比例 = 用户亏损订单数比例（用户输了，平台盈利）
        CASE 
            WHEN COUNT(*) > 0 THEN 
                ROUND((COUNT(*) - SUM(prb.is_win))::numeric / COUNT(*)::numeric * 100, 2)::numeric
            ELSE 0::numeric
        END AS platform_profit_order_ratio,
        -- 平台亏损订单数比例 = 用户盈利订单数比例（用户赢了，平台亏损）
        CASE 
            WHEN COUNT(*) > 0 THEN 
                ROUND(SUM(prb.is_win)::numeric / COUNT(*)::numeric * 100, 2)::numeric
            ELSE 0::numeric
        END AS platform_loss_order_ratio
    FROM position_results_with_bucket prb
    GROUP BY prb.multiplier_bucket
    ORDER BY 
        CASE WHEN prb.multiplier_bucket = '1x' THEN 0 
             WHEN prb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN prb.multiplier_bucket = '1x' THEN 0
            WHEN prb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(prb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 四、赔率统计（按 Multiplier）
-- ============================================================================

-- 4.1 当日赔率统计（按 Multiplier 区间：1x, 10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_odds_by_multiplier_today()
RETURNS TABLE (
    multiplier_bucket text,
    position_count bigint,
    avg_odds numeric,
    median_odds numeric,
    avg_odds_filtered numeric,
    min_odds numeric,
    max_odds numeric,
    outlier_count bigint,
    volume numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH position_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t.metadata->>'premium')::numeric AS premium,
            CASE 
                WHEN (t.metadata->>'premium')::numeric > 0 
                THEN 1.0 / (t.metadata->>'premium')::numeric 
                ELSE NULL 
            END AS odds,
            t.ui_amount AS bet_amount
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
    ),
    position_data_with_bucket AS (
        SELECT 
            pd.*,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM position_data pd
    )
    SELECT 
        pdb.multiplier_bucket,
        COUNT(*)::bigint AS position_count,
        ROUND(COALESCE(AVG(pdb.odds), 0)::numeric, 4)::numeric AS avg_odds,
        ROUND(COALESCE(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.odds), 0)::numeric, 4)::numeric AS median_odds,
        ROUND(COALESCE(AVG(CASE WHEN pdb.premium >= 0.01 AND pdb.odds <= 100 THEN pdb.odds END), 0)::numeric, 4)::numeric AS avg_odds_filtered,
        ROUND(COALESCE(MIN(pdb.odds), 0)::numeric, 4)::numeric AS min_odds,
        ROUND(COALESCE(MAX(pdb.odds), 0)::numeric, 4)::numeric AS max_odds,
        COUNT(CASE WHEN pdb.premium < 0.01 OR pdb.odds > 100 THEN 1 END)::bigint AS outlier_count,
        COALESCE(SUM(pdb.bet_amount), 0)::numeric AS volume
    FROM position_data_with_bucket pdb
    WHERE pdb.odds IS NOT NULL
    GROUP BY pdb.multiplier_bucket
    ORDER BY 
        CASE WHEN pdb.multiplier_bucket = '1x' THEN 0 
             WHEN pdb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN pdb.multiplier_bucket = '1x' THEN 0
            WHEN pdb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(pdb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 4.2 历史赔率统计（按 Multiplier 区间：1x, 10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_odds_by_multiplier_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier_bucket text,
    position_count bigint,
    avg_odds numeric,
    median_odds numeric,
    avg_odds_filtered numeric,
    min_odds numeric,
    max_odds numeric,
    outlier_count bigint,
    volume numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH position_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t.metadata->>'premium')::numeric AS premium,
            CASE 
                WHEN (t.metadata->>'premium')::numeric > 0 
                THEN 1.0 / (t.metadata->>'premium')::numeric 
                ELSE NULL 
            END AS odds,
            t.ui_amount AS bet_amount
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
    ),
    position_data_with_bucket AS (
        SELECT 
            pd.*,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM position_data pd
    )
    SELECT 
        pdb.multiplier_bucket,
        COUNT(*)::bigint AS position_count,
        ROUND(COALESCE(AVG(pdb.odds), 0)::numeric, 4)::numeric AS avg_odds,
        ROUND(COALESCE(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.odds), 0)::numeric, 4)::numeric AS median_odds,
        ROUND(COALESCE(AVG(CASE WHEN pdb.premium >= 0.01 AND pdb.odds <= 100 THEN pdb.odds END), 0)::numeric, 4)::numeric AS avg_odds_filtered,
        ROUND(COALESCE(MIN(pdb.odds), 0)::numeric, 4)::numeric AS min_odds,
        ROUND(COALESCE(MAX(pdb.odds), 0)::numeric, 4)::numeric AS max_odds,
        COUNT(CASE WHEN pdb.premium < 0.01 OR pdb.odds > 100 THEN 1 END)::bigint AS outlier_count,
        COALESCE(SUM(pdb.bet_amount), 0)::numeric AS volume
    FROM position_data_with_bucket pdb
    WHERE pdb.odds IS NOT NULL
    GROUP BY pdb.multiplier_bucket
    ORDER BY 
        CASE WHEN pdb.multiplier_bucket = '1x' THEN 0 
             WHEN pdb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN pdb.multiplier_bucket = '1x' THEN 0
            WHEN pdb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(pdb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 五、Win 情况下的 Payout Rate (Odds) 统计（按 Multiplier）
-- ============================================================================

-- 5.1 当日 Win 情况下的 Payout Rate 平均值（按 Multiplier 区间：1x, 10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_win_payout_rate_by_multiplier_today()
RETURNS TABLE (
    multiplier_bucket text,
    win_count bigint,
    avg_payout_rate numeric,
    median_payout_rate numeric,
    min_payout_rate numeric,
    max_payout_rate numeric,
    total_payout_amount numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH win_positions AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t1.metadata->>'premium')::numeric AS premium,
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN 1.0 / (t1.metadata->>'premium')::numeric 
                ELSE NULL 
            END AS payout_rate,
            t2.ui_amount AS payout_amount
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND t2.ts >= today_start
          AND t2.metadata->>'result' = 'Won'
          AND (t1.metadata->>'premium')::numeric > 0
    ),
    win_positions_with_bucket AS (
        SELECT 
            wp.*,
            CASE 
                WHEN wp.multiplier = 1.0 THEN '1x'
                WHEN wp.multiplier > 1.0 AND wp.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(wp.multiplier / 10) * 10)::text || '-' || (FLOOR(wp.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM win_positions wp
    )
    SELECT 
        wpb.multiplier_bucket,
        COUNT(*)::bigint AS win_count,
        ROUND(COALESCE(AVG(wpb.payout_rate), 0)::numeric, 4)::numeric AS avg_payout_rate,
        ROUND(COALESCE(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY wpb.payout_rate), 0)::numeric, 4)::numeric AS median_payout_rate,
        ROUND(COALESCE(MIN(wpb.payout_rate), 0)::numeric, 4)::numeric AS min_payout_rate,
        ROUND(COALESCE(MAX(wpb.payout_rate), 0)::numeric, 4)::numeric AS max_payout_rate,
        COALESCE(SUM(wpb.payout_amount), 0)::numeric AS total_payout_amount
    FROM win_positions_with_bucket wpb
    WHERE wpb.payout_rate IS NOT NULL
    GROUP BY wpb.multiplier_bucket
    ORDER BY 
        CASE WHEN wpb.multiplier_bucket = '1x' THEN 0 
             WHEN wpb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN wpb.multiplier_bucket = '1x' THEN 0
            WHEN wpb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(wpb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 5.2 历史 Win 情况下的 Payout Rate 平均值（按 Multiplier 区间：1x, 10-20x, 20-30x, ...）
CREATE OR REPLACE FUNCTION get_win_payout_rate_by_multiplier_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier_bucket text,
    win_count bigint,
    avg_payout_rate numeric,
    median_payout_rate numeric,
    min_payout_rate numeric,
    max_payout_rate numeric,
    total_payout_amount numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH win_positions AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t1.metadata->>'premium')::numeric AS premium,
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN 1.0 / (t1.metadata->>'premium')::numeric 
                ELSE NULL 
            END AS payout_rate,
            t2.ui_amount AS payout_amount
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND (start_time IS NULL OR t2.ts >= start_time)
          AND (end_time IS NULL OR t2.ts <= end_time)
          AND t2.metadata->>'result' = 'Won'
          AND (t1.metadata->>'premium')::numeric > 0
    ),
    win_positions_with_bucket AS (
        SELECT 
            wp.*,
            CASE 
                WHEN wp.multiplier = 1.0 THEN '1x'
                WHEN wp.multiplier > 1.0 AND wp.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(wp.multiplier / 10) * 10)::text || '-' || (FLOOR(wp.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM win_positions wp
    )
    SELECT 
        wpb.multiplier_bucket,
        COUNT(*)::bigint AS win_count,
        ROUND(COALESCE(AVG(wpb.payout_rate), 0)::numeric, 4)::numeric AS avg_payout_rate,
        ROUND(COALESCE(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY wpb.payout_rate), 0)::numeric, 4)::numeric AS median_payout_rate,
        ROUND(COALESCE(MIN(wpb.payout_rate), 0)::numeric, 4)::numeric AS min_payout_rate,
        ROUND(COALESCE(MAX(wpb.payout_rate), 0)::numeric, 4)::numeric AS max_payout_rate,
        COALESCE(SUM(wpb.payout_amount), 0)::numeric AS total_payout_amount
    FROM win_positions_with_bucket wpb
    WHERE wpb.payout_rate IS NOT NULL
    GROUP BY wpb.multiplier_bucket
    ORDER BY 
        CASE WHEN wpb.multiplier_bucket = '1x' THEN 0 
             WHEN wpb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN wpb.multiplier_bucket = '1x' THEN 0
            WHEN wpb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(wpb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 六、Price Difference 分布分析
-- ============================================================================

-- 6.1 当日 Price Difference 分布（按区间）
CREATE OR REPLACE FUNCTION get_price_difference_distribution_today()
RETURNS TABLE (
    multiplier numeric,
    price_diff_range text,
    position_count bigint,
    percentage numeric,
    avg_winrate numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t1.metadata->>'spot_price')::numeric - (t1.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t1.metadata->>'spot_price')::numeric > 0 
                THEN ((t1.metadata->>'spot_price')::numeric - (t1.metadata->>'boundary_price')::numeric) / (t1.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct,
            t1.position_id
        FROM txn t1
        WHERE t1.kind = 'open_position'
          AND t1.ts >= today_start
          AND (t1.metadata->>'spot_price') IS NOT NULL
          AND (t1.metadata->>'boundary_price') IS NOT NULL
    ),
    price_buckets AS (
        SELECT 
            pd.multiplier,
            CASE 
                WHEN pd.price_diff_pct < -1 THEN '< -1%'
                WHEN pd.price_diff_pct < -0.5 THEN '-1% to -0.5%'
                WHEN pd.price_diff_pct < 0 THEN '-0.5% to 0%'
                WHEN pd.price_diff_pct = 0 THEN '0%'
                WHEN pd.price_diff_pct <= 0.5 THEN '0% to 0.5%'
                WHEN pd.price_diff_pct <= 1 THEN '0.5% to 1%'
                ELSE '> 1%'
            END AS price_diff_range,
            pd.position_id
        FROM price_data pd
    ),
    winrate_data AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            CASE 
                WHEN (t1.metadata->>'spot_price')::numeric > 0 
                THEN ((t1.metadata->>'spot_price')::numeric - (t1.metadata->>'boundary_price')::numeric) / (t1.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct,
            CASE WHEN t2.metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND t2.ts >= today_start
          AND (t1.metadata->>'spot_price') IS NOT NULL
          AND (t1.metadata->>'boundary_price') IS NOT NULL
    ),
    winrate_buckets AS (
        SELECT 
            wd.multiplier,
            CASE 
                WHEN wd.price_diff_pct < -1 THEN '< -1%'
                WHEN wd.price_diff_pct < -0.5 THEN '-1% to -0.5%'
                WHEN wd.price_diff_pct < 0 THEN '-0.5% to 0%'
                WHEN wd.price_diff_pct = 0 THEN '0%'
                WHEN wd.price_diff_pct <= 0.5 THEN '0% to 0.5%'
                WHEN wd.price_diff_pct <= 1 THEN '0.5% to 1%'
                ELSE '> 1%'
            END AS price_diff_range,
            wd.is_win
        FROM winrate_data wd
    )
    SELECT 
        pb.multiplier,
        pb.price_diff_range,
        COUNT(*)::bigint AS position_count,
        CASE 
            WHEN SUM(COUNT(*)) OVER (PARTITION BY pb.multiplier) > 0 THEN 
                ROUND(COUNT(*)::numeric / SUM(COUNT(*)) OVER (PARTITION BY pb.multiplier)::numeric * 100, 2)
            ELSE 0
        END AS percentage,
        CASE 
            WHEN COUNT(wb.is_win) > 0 THEN 
                ROUND(SUM(wb.is_win)::numeric / COUNT(wb.is_win)::numeric * 100, 2)
            ELSE 0
        END AS avg_winrate
    FROM price_buckets pb
    LEFT JOIN winrate_buckets wb ON pb.multiplier = wb.multiplier AND pb.price_diff_range = wb.price_diff_range
    GROUP BY pb.multiplier, pb.price_diff_range
    ORDER BY pb.multiplier, 
        CASE pb.price_diff_range
            WHEN '< -1%' THEN 1
            WHEN '-1% to -0.5%' THEN 2
            WHEN '-0.5% to 0%' THEN 3
            WHEN '0%' THEN 4
            WHEN '0% to 0.5%' THEN 5
            WHEN '0.5% to 1%' THEN 6
            WHEN '> 1%' THEN 7
        END;
END;
$$ LANGUAGE plpgsql;

-- 6.2 历史 Price Difference 分布（按区间）
CREATE OR REPLACE FUNCTION get_price_difference_distribution_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier numeric,
    price_diff_range text,
    position_count bigint,
    percentage numeric,
    avg_winrate numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            (t1.metadata->>'spot_price')::numeric - (t1.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t1.metadata->>'spot_price')::numeric > 0 
                THEN ((t1.metadata->>'spot_price')::numeric - (t1.metadata->>'boundary_price')::numeric) / (t1.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct,
            t1.position_id
        FROM txn t1
        WHERE t1.kind = 'open_position'
          AND (start_time IS NULL OR t1.ts >= start_time)
          AND (end_time IS NULL OR t1.ts <= end_time)
          AND (t1.metadata->>'spot_price') IS NOT NULL
          AND (t1.metadata->>'boundary_price') IS NOT NULL
    ),
    price_buckets AS (
        SELECT 
            pd.multiplier,
            CASE 
                WHEN pd.price_diff_pct < -1 THEN '< -1%'
                WHEN pd.price_diff_pct < -0.5 THEN '-1% to -0.5%'
                WHEN pd.price_diff_pct < 0 THEN '-0.5% to 0%'
                WHEN pd.price_diff_pct = 0 THEN '0%'
                WHEN pd.price_diff_pct <= 0.5 THEN '0% to 0.5%'
                WHEN pd.price_diff_pct <= 1 THEN '0.5% to 1%'
                ELSE '> 1%'
            END AS price_diff_range,
            pd.position_id
        FROM price_data pd
    ),
    winrate_data AS (
        SELECT 
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            CASE 
                WHEN (t1.metadata->>'spot_price')::numeric > 0 
                THEN ((t1.metadata->>'spot_price')::numeric - (t1.metadata->>'boundary_price')::numeric) / (t1.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct,
            CASE WHEN t2.metadata->>'result' = 'Won' THEN 1 ELSE 0 END AS is_win
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND (start_time IS NULL OR t2.ts >= start_time)
          AND (end_time IS NULL OR t2.ts <= end_time)
          AND (t1.metadata->>'spot_price') IS NOT NULL
          AND (t1.metadata->>'boundary_price') IS NOT NULL
    ),
    winrate_buckets AS (
        SELECT 
            wd.multiplier,
            CASE 
                WHEN wd.price_diff_pct < -1 THEN '< -1%'
                WHEN wd.price_diff_pct < -0.5 THEN '-1% to -0.5%'
                WHEN wd.price_diff_pct < 0 THEN '-0.5% to 0%'
                WHEN wd.price_diff_pct = 0 THEN '0%'
                WHEN wd.price_diff_pct <= 0.5 THEN '0% to 0.5%'
                WHEN wd.price_diff_pct <= 1 THEN '0.5% to 1%'
                ELSE '> 1%'
            END AS price_diff_range,
            wd.is_win
        FROM winrate_data wd
    )
    SELECT 
        pb.multiplier,
        pb.price_diff_range,
        COUNT(*)::bigint AS position_count,
        CASE 
            WHEN SUM(COUNT(*)) OVER (PARTITION BY pb.multiplier) > 0 THEN 
                ROUND(COUNT(*)::numeric / SUM(COUNT(*)) OVER (PARTITION BY pb.multiplier)::numeric * 100, 2)
        ELSE 0
        END AS percentage,
        CASE 
            WHEN COUNT(wb.is_win) > 0 THEN 
                ROUND(SUM(wb.is_win)::numeric / COUNT(wb.is_win)::numeric * 100, 2)
            ELSE 0
        END AS avg_winrate
    FROM price_buckets pb
    LEFT JOIN winrate_buckets wb ON pb.multiplier = wb.multiplier AND pb.price_diff_range = wb.price_diff_range
    GROUP BY pb.multiplier, pb.price_diff_range
    ORDER BY pb.multiplier, 
        CASE pb.price_diff_range
            WHEN '< -1%' THEN 1
            WHEN '-1% to -0.5%' THEN 2
            WHEN '-0.5% to 0%' THEN 3
            WHEN '0%' THEN 4
            WHEN '0% to 0.5%' THEN 5
            WHEN '0.5% to 1%' THEN 6
            WHEN '> 1%' THEN 7
        END;
END;
$$ LANGUAGE plpgsql;


-- ============================================================================
-- 七、Price Difference 每日趋势（按币种）
-- ============================================================================

-- 7.1 当日 Price Difference 每日趋势（按币种）
CREATE OR REPLACE FUNCTION get_price_difference_trend_by_asset_today()
RETURNS TABLE (
    day_period date,
    asset text,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    median_price_diff_pct numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC(''day'', NOW() AT TIME ZONE ''UTC''))::bigint;
    
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            DATE(to_timestamp(t.ts)) AS day_period,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    )
    SELECT 
        pd.day_period,
        pd.asset,
        ROUND(AVG(pd.price_diff)::numeric, 4) AS avg_price_diff,
        ROUND(AVG(pd.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pd.price_diff)::numeric, 4) AS median_price_diff,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pd.price_diff_pct)::numeric, 4) AS median_price_diff_pct
    FROM price_data pd
    GROUP BY pd.day_period, pd.asset
    ORDER BY pd.day_period, pd.asset;
END;
$$ LANGUAGE plpgsql;

-- 7.2 历史 Price Difference 每日趋势（按币种）
CREATE OR REPLACE FUNCTION get_price_difference_trend_by_asset_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    day_period date,
    asset text,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    median_price_diff_pct numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH price_data AS (
        SELECT 
            DATE(to_timestamp(t.ts)) AS day_period,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    )
    SELECT 
        pd.day_period,
        pd.asset,
        ROUND(AVG(pd.price_diff)::numeric, 4) AS avg_price_diff,
        ROUND(AVG(pd.price_diff_pct)::numeric, 4) AS avg_price_diff_pct,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pd.price_diff)::numeric, 4) AS median_price_diff,
        ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pd.price_diff_pct)::numeric, 4) AS median_price_diff_pct
    FROM price_data pd
    GROUP BY pd.day_period, pd.asset
    ORDER BY pd.day_period, pd.asset;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 八、订单数量按 Multiplier 分组趋势
-- ============================================================================

-- 8.1 订单数量按 Multiplier 分组趋势（包含订单数量和 volume）
CREATE OR REPLACE FUNCTION get_orders_by_multiplier_trend(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    day_period date,
    multiplier_bucket text,
    order_count bigint,
    volume numeric
) AS $$
BEGIN
    RETURN QUERY
    WITH position_data AS (
        SELECT 
            DATE(to_timestamp(t.ts)) AS day_period,
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            COALESCE((t.metadata->>'premium_amount')::numeric, t.ui_amount, 0) AS premium_amount
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
    ),
    position_data_with_bucket AS (
        SELECT 
            pd.*,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM position_data pd
    )
    SELECT 
        pdb.day_period,
        pdb.multiplier_bucket,
        COUNT(*)::bigint AS order_count,
        COALESCE(SUM(pdb.premium_amount), 0)::numeric AS volume
    FROM position_data_with_bucket pdb
    GROUP BY pdb.day_period, pdb.multiplier_bucket
    ORDER BY pdb.day_period,
        CASE WHEN pdb.multiplier_bucket = '1x' THEN 0 
             WHEN pdb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN pdb.multiplier_bucket = '1x' THEN 0
            WHEN pdb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(pdb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 九、订单数量按币种、小时和 Multiplier 分组（今日数据）
-- ============================================================================

-- 9.1 订单数量按币种、小时和 Multiplier 分组（今日数据，包含订单数量和 volume）
CREATE OR REPLACE FUNCTION get_orders_by_asset_hour_multiplier_today()
RETURNS TABLE (
    hour_period timestamp with time zone,
    asset text,
    multiplier_bucket text,
    order_count bigint,
    volume numeric
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint;
    
    RETURN QUERY
    WITH position_data AS (
        SELECT 
            DATE_TRUNC('hour', to_timestamp(t.ts)) AS hour_period,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            COALESCE((t.metadata->>'premium_amount')::numeric, t.ui_amount, 0) AS premium_amount
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
    ),
    position_data_with_bucket AS (
        SELECT 
            pd.*,
            CASE 
                WHEN pd.multiplier = 1.0 THEN '1x'
                WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
            END AS multiplier_bucket
        FROM position_data pd
    )
    SELECT 
        pdb.hour_period,
        pdb.asset,
        pdb.multiplier_bucket,
        COUNT(*)::bigint AS order_count,
        COALESCE(SUM(pdb.premium_amount), 0)::numeric AS volume
    FROM position_data_with_bucket pdb
    GROUP BY pdb.hour_period, pdb.asset, pdb.multiplier_bucket
    ORDER BY pdb.hour_period, pdb.asset,
        CASE WHEN pdb.multiplier_bucket = '1x' THEN 0 
             WHEN pdb.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN pdb.multiplier_bucket = '1x' THEN 0
            WHEN pdb.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(pdb.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 8.3 平台总盈亏历史趋势（按 Multiplier 分组）
CREATE OR REPLACE FUNCTION get_platform_profit_by_odds_trend(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    day_period date,
    odds_category text,
    platform_profit numeric,
    position_count bigint
) AS $$
BEGIN
    RETURN QUERY
    WITH position_results AS (
        SELECT 
            DATE(to_timestamp(t2.ts)) AS day_period,
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN 1.0 / (t1.metadata->>'premium')::numeric 
                ELSE NULL 
            END AS odds,
            t2.ui_amount AS result_amount,
            CASE 
                WHEN t2.metadata->>'result' = 'Won' THEN 1 
                ELSE 0 
            END AS is_win
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND (start_time IS NULL OR t2.ts >= start_time)
          AND (end_time IS NULL OR t2.ts <= end_time)
    ),
    position_results_with_category AS (
        SELECT 
            pr.*,
            CASE 
                WHEN pr.odds < 5 THEN '低赔率 (< 5)'
                WHEN pr.odds >= 5 AND pr.odds <= 20 THEN '中赔率 (5-20)'
                WHEN pr.odds > 20 THEN '高赔率 (> 20)'
                ELSE '未知'
            END AS odds_category,
            -- 平台盈亏计算
            CASE 
                WHEN pr.is_win = 1 THEN -pr.result_amount  -- 平台支付纯赔付（负数，亏损）
                ELSE ABS(pr.result_amount)                  -- 平台获得本金（正数，盈利），result_amount < 0
            END AS profit_loss
        FROM position_results pr
        WHERE pr.odds IS NOT NULL
    )
    SELECT 
        prc.day_period,
        prc.odds_category,
        COALESCE(SUM(prc.profit_loss)::numeric, 0) AS platform_profit,
        COUNT(*)::bigint AS position_count
    FROM position_results_with_category prc
    GROUP BY prc.day_period, prc.odds_category
    ORDER BY prc.day_period, prc.odds_category;
END;
$$ LANGUAGE plpgsql;

-- 8.4 平台总盈亏历史趋势（按 Multiplier 分组）
CREATE OR REPLACE FUNCTION get_platform_profit_trend_by_multiplier(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    day_period date,
    multiplier_bucket text,
    platform_profit numeric,
    position_count bigint
) AS $$
BEGIN
    RETURN QUERY
    WITH position_results AS (
        SELECT 
            DATE(to_timestamp(t2.ts)) AS day_period,
            COALESCE((t1.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            t2.ui_amount AS result_amount,
            CASE 
                WHEN t2.metadata->>'result' = 'Won' THEN 1 
                ELSE 0 
            END AS is_win
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND (start_time IS NULL OR t2.ts >= start_time)
          AND (end_time IS NULL OR t2.ts <= end_time)
    ),
    position_results_with_bucket AS (
        SELECT 
            pr.*,
            CASE 
                WHEN pr.multiplier = 1.0 THEN '1x'
                ELSE (FLOOR((pr.multiplier - 1) / 10) * 10 + 10)::text || '-' || (FLOOR((pr.multiplier - 1) / 10) * 10 + 20)::text || 'x'
            END AS multiplier_bucket,
            -- 平台盈亏计算
            CASE 
                WHEN pr.is_win = 1 THEN -pr.result_amount  -- 平台支付纯赔付（负数，亏损）
                ELSE ABS(pr.result_amount)                  -- 平台获得本金（正数，盈利），result_amount < 0
            END AS profit_loss
        FROM position_results pr
    )
    SELECT 
        prc.day_period,
        prc.multiplier_bucket,
        COALESCE(SUM(prc.profit_loss)::numeric, 0) AS platform_profit,
        COUNT(*)::bigint AS position_count
    FROM position_results_with_bucket prc
    GROUP BY prc.day_period, prc.multiplier_bucket
    ORDER BY prc.day_period, 
        CASE WHEN prc.multiplier_bucket = '1x' THEN 0 
             WHEN prc.multiplier_bucket = '1-10x' THEN 1
             ELSE 2 END,
        CASE 
            WHEN prc.multiplier_bucket = '1x' THEN 0
            WHEN prc.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(prc.multiplier_bucket, '-'))[1]::numeric
        END;
END;
$$ LANGUAGE plpgsql;

-- 2.3.1 历史 Price Difference 汇总（按 Multiplier 区间和币种）
DROP FUNCTION IF EXISTS get_price_difference_summary_by_asset_historical(bigint, bigint);
CREATE OR REPLACE FUNCTION get_price_difference_summary_by_asset_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    multiplier_bucket text,
    asset_name text,
    position_count bigint,
    avg_spot_price numeric,
    avg_strike_price numeric,
    avg_price_diff numeric,
    avg_price_diff_pct numeric,
    median_price_diff numeric,
    median_price_diff_pct numeric,
    min_price_diff numeric,
    max_price_diff numeric,
    percentage_of_total numeric
) AS $func$
    WITH price_data AS (
        SELECT 
            COALESCE((t.metadata->>'multiplier')::numeric, 1.0) AS multiplier,
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset_name,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'boundary_price')::numeric AS strike_price,
            (t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric AS price_diff,
            CASE 
                WHEN (t.metadata->>'spot_price')::numeric > 0 
                THEN ((t.metadata->>'spot_price')::numeric - (t.metadata->>'boundary_price')::numeric) / (t.metadata->>'spot_price')::numeric * 100
                ELSE NULL
            END AS price_diff_pct
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'boundary_price') IS NOT NULL
    ),
     price_data_with_bucket AS (
         SELECT 
             pd.multiplier,
             pd.asset_name,
             pd.spot_price,
             pd.strike_price,
             pd.price_diff,
             pd.price_diff_pct,
             CASE 
                 WHEN pd.multiplier = 1.0 THEN '1x'
                 WHEN pd.multiplier > 1.0 AND pd.multiplier < 10.0 THEN '1-10x'
                 ELSE (FLOOR(pd.multiplier / 10) * 10)::text || '-' || (FLOOR(pd.multiplier / 10) * 10 + 10)::text || 'x'
             END AS multiplier_bucket
         FROM price_data pd
     ),
    total_stats AS (
        SELECT 
            sub.asset_col AS asset_name,
            SUM(sub.position_count) AS total_positions
        FROM (
            SELECT 
                pdb.asset_name AS asset_col,
                COUNT(*) AS position_count
            FROM price_data_with_bucket pdb
            GROUP BY pdb.asset_name
        ) sub
        GROUP BY sub.asset_col
    ),
    aggregated_data AS (
        SELECT 
            pdb.multiplier_bucket AS mb,
            pdb.asset_name AS asset_col,
            COUNT(*)::bigint AS pc,
            ROUND(AVG(pdb.spot_price)::numeric, 2) AS asp,
            ROUND(AVG(pdb.strike_price)::numeric, 2) AS astp,
            ROUND(AVG(pdb.price_diff)::numeric, 4) AS apd,
            ROUND(AVG(pdb.price_diff_pct)::numeric, 4) AS apdp,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff)::numeric, 4) AS mpd,
            ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pdb.price_diff_pct)::numeric, 4) AS mpdp,
            ROUND(MIN(pdb.price_diff)::numeric, 4) AS minpd,
            ROUND(MAX(pdb.price_diff)::numeric, 4) AS maxpd,
            ts.total_positions AS tp
        FROM price_data_with_bucket pdb
        JOIN total_stats ts ON pdb.asset_name = ts.asset_name
        GROUP BY pdb.multiplier_bucket, pdb.asset_name, ts.total_positions
    ),
    final_result AS (
        SELECT 
            ad.mb AS multiplier_bucket,
            ad.asset_col::text AS asset_val,
            ad.pc AS position_count,
            ad.asp AS avg_spot_price,
            ad.astp AS avg_strike_price,
            ad.apd AS avg_price_diff,
            ad.apdp AS avg_price_diff_pct,
            ad.mpd AS median_price_diff,
            ad.mpdp AS median_price_diff_pct,
            ad.minpd AS min_price_diff,
            ad.maxpd AS max_price_diff,
            CASE 
                WHEN ad.tp > 0 THEN 
                    ROUND(ad.pc::numeric / ad.tp::numeric * 100, 2)::numeric
                ELSE 0::numeric
            END AS percentage_of_total
        FROM aggregated_data ad
    )
    SELECT 
        fr.multiplier_bucket,
        fr.asset_val,
        fr.position_count,
        fr.avg_spot_price,
        fr.avg_strike_price,
        fr.avg_price_diff,
        fr.avg_price_diff_pct,
        fr.median_price_diff,
        fr.median_price_diff_pct,
        fr.min_price_diff,
        fr.max_price_diff,
        fr.percentage_of_total
    FROM final_result fr
    ORDER BY 2,
        CASE 
            WHEN fr.multiplier_bucket = '1x' THEN 0
            WHEN fr.multiplier_bucket = '1-10x' THEN 1
            ELSE (regexp_split_to_array(fr.multiplier_bucket, '-'))[1]::numeric
        END;
$func$ LANGUAGE sql;

-- ============================================================================
-- 十、Price vs New Sigma2 趋势分析（按币种）
-- ============================================================================

-- 10.1 当日 Price vs New Sigma2 趋势（按币种）
CREATE OR REPLACE FUNCTION get_price_sigma2_trend_today()
RETURNS TABLE (
    asset text,
    spot_price numeric,
    new_sigma2 numeric,
    position_count bigint,
    avg_premium numeric,
    hour_period timestamp with time zone
) AS $$
DECLARE
    today_start bigint;
BEGIN
    today_start := EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC'))::bigint;
    
    RETURN QUERY
    WITH position_data AS (
        SELECT 
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'new_sigma2')::numeric AS new_sigma2,
            (t.metadata->>'premium')::numeric AS premium,
            DATE_TRUNC('hour', to_timestamp(t.ts)) AS hour_period
        FROM txn t
        WHERE t.kind = 'open_position'
          AND t.ts >= today_start
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'new_sigma2') IS NOT NULL
    )
    SELECT 
        pd.asset,
        ROUND(AVG(pd.spot_price)::numeric, 2) AS spot_price,
        ROUND(AVG(pd.new_sigma2)::numeric, 6) AS new_sigma2,
        COUNT(*)::bigint AS position_count,
        ROUND(AVG(pd.premium)::numeric, 6) AS avg_premium,
        pd.hour_period
    FROM position_data pd
    WHERE pd.asset != 'UNKNOWN'
    GROUP BY pd.asset, pd.hour_period
    ORDER BY pd.asset, pd.hour_period;
END;
$$ LANGUAGE plpgsql;

-- 10.2 历史 Price vs New Sigma2 趋势（按币种）
CREATE OR REPLACE FUNCTION get_price_sigma2_trend_historical(
    start_time bigint DEFAULT NULL,
    end_time bigint DEFAULT NULL
)
RETURNS TABLE (
    asset text,
    spot_price numeric,
    new_sigma2 numeric,
    position_count bigint,
    avg_premium numeric,
    hour_period timestamp with time zone
) AS $$
BEGIN
    RETURN QUERY
    WITH position_data AS (
        SELECT 
            CASE 
                WHEN t.metadata->'feed_id' = '[239, 13, 139, 111, 218, 44, 235, 164, 29, 161, 93, 64, 149, 209, 218, 57, 42, 13, 47, 142, 208, 198, 199, 188, 15, 76, 250, 200, 194, 128, 181, 109]'::jsonb THEN 'SOL'
                WHEN t.metadata->'feed_id' = '[230, 45, 246, 200, 180, 168, 95, 225, 166, 125, 180, 77, 193, 45, 229, 219, 51, 15, 122, 198, 107, 114, 220, 101, 138, 254, 223, 15, 74, 65, 91, 67]'::jsonb THEN 'BTC'
                WHEN t.metadata->'feed_id' = '[255, 97, 73, 26, 147, 17, 18, 221, 241, 189, 129, 71, 205, 27, 100, 19, 117, 247, 159, 88, 37, 18, 109, 102, 84, 128, 135, 70, 52, 253, 10, 206]'::jsonb THEN 'ETH'
                ELSE 'UNKNOWN'
            END AS asset,
            (t.metadata->>'spot_price')::numeric AS spot_price,
            (t.metadata->>'new_sigma2')::numeric AS new_sigma2,
            (t.metadata->>'premium')::numeric AS premium,
            DATE_TRUNC('hour', to_timestamp(t.ts)) AS hour_period
        FROM txn t
        WHERE t.kind = 'open_position'
          AND (start_time IS NULL OR t.ts >= start_time)
          AND (end_time IS NULL OR t.ts <= end_time)
          AND (t.metadata->>'spot_price') IS NOT NULL
          AND (t.metadata->>'new_sigma2') IS NOT NULL
    )
    SELECT 
        pd.asset,
        ROUND(AVG(pd.spot_price)::numeric, 2) AS spot_price,
        ROUND(AVG(pd.new_sigma2)::numeric, 6) AS new_sigma2,
        COUNT(*)::bigint AS position_count,
        ROUND(AVG(pd.premium)::numeric, 6) AS avg_premium,
        pd.hour_period
    FROM position_data pd
    WHERE pd.asset != 'UNKNOWN'
    GROUP BY pd.asset, pd.hour_period
    ORDER BY pd.asset, pd.hour_period;
END;
$$ LANGUAGE plpgsql;
