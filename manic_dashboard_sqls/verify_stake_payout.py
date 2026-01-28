"""
验证 Stake 和 Payout 的计算逻辑
"""
import asyncio
from connect_manic_db import db_manager


async def verify_stake_payout():
    """验证 Stake 和 Payout 的计算"""
    try:
        await db_manager.connect()
        import asyncio
        await asyncio.sleep(2)
        
        print("=" * 80)
        print("验证 Stake 和 Payout 的计算逻辑")
        print("=" * 80)
        print()
        
        # 1. 检查一个成功的仓位，看看 payout 是否包含本金
        print("1. 检查成功的仓位（payout 是否包含本金）")
        print("-" * 80)
        query1 = """
        SELECT 
            t1.position_id,
            t1.ts AS open_ts,
            TO_TIMESTAMP(t1.ts) AS open_time,
            t1.owner,
            t1.ui_amount AS stake_amount,
            t1.metadata->>'premium' AS premium,
            t1.metadata->>'multiplier' AS multiplier,
            t1.metadata->>'direction' AS direction,
            t1.metadata->>'asset' AS asset,
            t2.ts AS result_ts,
            TO_TIMESTAMP(t2.ts) AS result_time,
            t2.metadata->>'result' AS result,
            t2.ui_amount AS payout_amount,
            -- 计算理论 payout（如果包含本金）
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN t1.ui_amount * (1.0 / (t1.metadata->>'premium')::numeric)
                ELSE NULL
            END AS theoretical_payout_with_stake,
            -- 计算理论 payout（如果不包含本金，只是利润）
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN t1.ui_amount * (1.0 / (t1.metadata->>'premium')::numeric - 1.0)
                ELSE NULL
            END AS theoretical_profit_only
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND t2.metadata->>'result' = 'Won'
          AND t1.ui_amount > 0
          AND (t1.metadata->>'premium')::numeric > 0
        ORDER BY t2.ts DESC
        LIMIT 10;
        """
        
        result1 = await db_manager.execute_query(query1)
        if result1:
            print(f"找到 {len(result1)} 个成功的仓位:")
            for i, row in enumerate(result1, 1):
                print(f"\n仓位 {i}:")
                print(f"  Position ID: {row['position_id']}")
                print(f"  开仓时间: {row['open_time']}")
                print(f"  结算时间: {row['result_time']}")
                print(f"  资产: {row['asset']}")
                print(f"  方向: {row['direction']}")
                print(f"  倍数: {row['multiplier']}")
                print(f"  Premium: {row['premium']}")
                print(f"  Stake (本金): {row['stake_amount']}")
                print(f"  实际 Payout: {row['payout_amount']}")
                print(f"  理论 Payout (包含本金): {row['theoretical_payout_with_stake']}")
                print(f"  理论 Profit (仅利润): {row['theoretical_profit_only']}")
                print(f"  差异 (实际 - 理论包含本金): {row['payout_amount'] - (row['theoretical_payout_with_stake'] or 0)}")
        print()
        
        # 2. 检查所有仓位类型，确认 stake 是否包含所有仓位
        print("2. 检查所有仓位类型（确认 stake 计算）")
        print("-" * 80)
        query2 = """
        SELECT 
            kind,
            COUNT(*) AS count,
            COALESCE(SUM(ui_amount), 0) AS total_amount,
            COALESCE(AVG(ui_amount), 0) AS avg_amount,
            COALESCE(MIN(ui_amount), 0) AS min_amount,
            COALESCE(MAX(ui_amount), 0) AS max_amount
        FROM txn
        WHERE kind = 'open_position'
        GROUP BY kind;
        """
        
        result2 = await db_manager.execute_query(query2)
        if result2:
            for row in result2:
                print(f"  {row['kind']}:")
                print(f"    数量: {row['count']}")
                print(f"    总金额: {row['total_amount']}")
                print(f"    平均金额: {row['avg_amount']}")
                print(f"    最小金额: {row['min_amount']}")
                print(f"    最大金额: {row['max_amount']}")
        print()
        
        # 3. 检查 payout 的分布
        print("3. 检查 Payout 的分布")
        print("-" * 80)
        query3 = """
        SELECT 
            t2.metadata->>'result' AS result,
            COUNT(*) AS count,
            COALESCE(SUM(t2.ui_amount), 0) AS total_payout,
            COALESCE(AVG(t2.ui_amount), 0) AS avg_payout,
            COALESCE(MIN(t2.ui_amount), 0) AS min_payout,
            COALESCE(MAX(t2.ui_amount), 0) AS max_payout
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
        GROUP BY t2.metadata->>'result';
        """
        
        result3 = await db_manager.execute_query(query3)
        if result3:
            for row in result3:
                print(f"  {row['result']}:")
                print(f"    数量: {row['count']}")
                print(f"    总金额: {row['total_payout']}")
                print(f"    平均金额: {row['avg_payout']}")
                print(f"    最小金额: {row['min_payout']}")
                print(f"    最大金额: {row['max_payout']}")
        print()
        
        # 4. 详细对比：Stake vs Payout（包含本金的情况）
        print("4. 详细对比：Stake vs Payout（验证是否包含本金）")
        print("-" * 80)
        query4 = """
        WITH position_data AS (
            SELECT 
                t1.position_id,
                t1.ui_amount AS stake_amount,
                t1.metadata->>'premium' AS premium,
                t2.metadata->>'result' AS result,
                t2.ui_amount AS payout_amount,
                CASE 
                    WHEN (t1.metadata->>'premium')::numeric > 0 
                    THEN t1.ui_amount * (1.0 / (t1.metadata->>'premium')::numeric)
                    ELSE NULL
                END AS theoretical_payout_with_stake
            FROM txn t1
            JOIN txn t2 ON t1.position_id = t2.position_id
            WHERE t1.kind = 'open_position'
              AND t2.kind = 'position_result'
              AND t2.metadata->>'result' = 'Won'
              AND (t1.metadata->>'premium')::numeric > 0
        )
        SELECT 
            COUNT(*) AS total_wins,
            COALESCE(SUM(stake_amount), 0) AS total_stake,
            COALESCE(SUM(payout_amount), 0) AS total_payout,
            COALESCE(SUM(theoretical_payout_with_stake), 0) AS total_theoretical_payout,
            COALESCE(AVG(payout_amount / stake_amount), 0) AS avg_payout_ratio,
            COALESCE(AVG(payout_amount - stake_amount), 0) AS avg_profit,
            -- 如果 payout 包含本金，那么 payout / stake 应该约等于 1/premium
            -- 如果 payout 不包含本金，那么 payout / stake 应该约等于 1/premium - 1
            COUNT(CASE WHEN ABS(payout_amount - theoretical_payout_with_stake) < 0.01 THEN 1 END) AS matches_theoretical_with_stake,
            COUNT(CASE WHEN ABS(payout_amount - (theoretical_payout_with_stake - stake_amount)) < 0.01 THEN 1 END) AS matches_theoretical_profit_only
        FROM position_data;
        """
        
        result4 = await db_manager.execute_query(query4)
        if result4:
            for row in result4:
                print(f"  总获胜数: {row['total_wins']}")
                print(f"  总 Stake: {row['total_stake']}")
                print(f"  总 Payout: {row['total_payout']}")
                print(f"  总理论 Payout (包含本金): {row['total_theoretical_payout']}")
                print(f"  平均 Payout/Stake 比例: {row['avg_payout_ratio']:.4f}")
                print(f"  平均利润 (Payout - Stake): {row['avg_profit']:.4f}")
                print(f"  匹配理论值 (包含本金): {row['matches_theoretical_with_stake']} / {row['total_wins']}")
                print(f"  匹配理论值 (仅利润): {row['matches_theoretical_profit_only']} / {row['total_wins']}")
        print()
        
        # 5. 检查几个具体案例
        print("5. 检查几个具体案例（前5个）")
        print("-" * 80)
        query5 = """
        SELECT 
            t1.position_id,
            t1.ui_amount AS stake_amount,
            t1.metadata->>'premium' AS premium,
            t2.ui_amount AS payout_amount,
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN t1.ui_amount * (1.0 / (t1.metadata->>'premium')::numeric)
                ELSE NULL
            END AS theoretical_payout_with_stake,
            t2.ui_amount - t1.ui_amount AS actual_profit,
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN t1.ui_amount * (1.0 / (t1.metadata->>'premium')::numeric - 1.0)
                ELSE NULL
            END AS theoretical_profit
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
          AND t2.metadata->>'result' = 'Won'
          AND (t1.metadata->>'premium')::numeric > 0
        ORDER BY t2.ts DESC
        LIMIT 5;
        """
        
        result5 = await db_manager.execute_query(query5)
        if result5:
            for i, row in enumerate(result5, 1):
                print(f"\n案例 {i}:")
                print(f"  Stake: {row['stake_amount']}")
                print(f"  Premium: {row['premium']}")
                print(f"  实际 Payout: {row['payout_amount']}")
                print(f"  理论 Payout (包含本金): {row['theoretical_payout_with_stake']}")
                print(f"  实际利润: {row['actual_profit']}")
                print(f"  理论利润: {row['theoretical_profit']}")
                print(f"  Payout 是否包含本金? {abs(row['payout_amount'] - (row['theoretical_payout_with_stake'] or 0)) < 0.01}")
        print()
        
    except Exception as e:
        print(f'错误: {str(e)}')
        import traceback
        traceback.print_exc()
    finally:
        await db_manager.close()


if __name__ == '__main__':
    asyncio.run(verify_stake_payout())
