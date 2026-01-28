"""
查看具体的开单和结算数据，验证逻辑
"""
import asyncio
from connect_manic_db import db_manager


async def verify_specific_positions():
    """查看具体的开单和结算数据"""
    try:
        await db_manager.connect()
        import asyncio
        await asyncio.sleep(2)
        
        print("=" * 100)
        print("查看具体的开单和结算数据对比")
        print("=" * 100)
        print()
        
        # 查询几个具体的仓位：包括 Won、Lose、Draw
        query = """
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
            t1.metadata->>'spot_price' AS spot_price,
            t1.metadata->>'boundary_price' AS boundary_price,
            -- 结算信息
            t2.ts AS result_ts,
            TO_TIMESTAMP(t2.ts) AS result_time,
            t2.metadata->>'result' AS result,
            t2.ui_amount AS result_amount,
            -- 计算理论值
            CASE 
                WHEN (t1.metadata->>'premium')::numeric > 0 
                THEN t1.ui_amount * (1.0 / (t1.metadata->>'premium')::numeric - 1.0)
                ELSE NULL
            END AS theoretical_profit,
            -- 平台盈亏
            CASE 
                WHEN t2.metadata->>'result' = 'Won' THEN -t2.ui_amount
                WHEN t2.metadata->>'result' = 'Lose' THEN ABS(t2.ui_amount)
                ELSE 0
            END AS platform_profit_loss
        FROM txn t1
        JOIN txn t2 ON t1.position_id = t2.position_id
        WHERE t1.kind = 'open_position'
          AND t2.kind = 'position_result'
        ORDER BY t2.ts DESC
        LIMIT 20;
        """
        
        result = await db_manager.execute_query(query)
        if result:
            print(f"找到 {len(result)} 个仓位（按结算时间倒序）:")
            print()
            
            # 按结果类型分组显示
            won_positions = [r for r in result if r['result'] == 'Won']
            lose_positions = [r for r in result if r['result'] == 'Lose']
            draw_positions = [r for r in result if r['result'] == 'Draw']
            
            # 显示 Won 的仓位（前5个）
            if won_positions:
                print("=" * 100)
                print(f"获胜仓位 (Won) - 显示前 {min(5, len(won_positions))} 个")
                print("=" * 100)
                for i, row in enumerate(won_positions[:5], 1):
                    print(f"\n【仓位 {i}】")
                    print(f"  Position ID: {row['position_id']}")
                    print(f"  用户: {row['owner']}")
                    print(f"  资产: {row['asset']}")
                    print(f"  方向: {row['direction']}")
                    print(f"  倍数: {row['multiplier']}")
                    print(f"  Premium: {row['premium']}")
                    print(f"  开仓时间: {row['open_time']}")
                    print(f"  结算时间: {row['result_time']}")
                    print(f"  开仓金额 (Stake/本金): {row['stake_amount']}")
                    print(f"  结算金额 (result_amount): {row['result_amount']} (纯赔付，不含本金)")
                    print(f"  理论利润: {row['theoretical_profit']:.6f}")
                    print(f"  实际利润 (result_amount): {row['result_amount']:.6f}")
                    print(f"  差异: {abs(row['result_amount'] - (row['theoretical_profit'] or 0)):.6f}")
                    print(f"  平台盈亏: {row['platform_profit_loss']:.6f} (负数=平台亏损)")
                    print(f"  用户实际收到: {row['result_amount']} (纯赔付) + {row['stake_amount']} (本金返还) = {row['result_amount'] + row['stake_amount']:.6f}")
            
            # 显示 Lose 的仓位（前5个）
            if lose_positions:
                print("\n" + "=" * 100)
                print(f"失败仓位 (Lose) - 显示前 {min(5, len(lose_positions))} 个")
                print("=" * 100)
                for i, row in enumerate(lose_positions[:5], 1):
                    print(f"\n【仓位 {i}】")
                    print(f"  Position ID: {row['position_id']}")
                    print(f"  用户: {row['owner']}")
                    print(f"  资产: {row['asset']}")
                    print(f"  方向: {row['direction']}")
                    print(f"  倍数: {row['multiplier']}")
                    print(f"  Premium: {row['premium']}")
                    print(f"  开仓时间: {row['open_time']}")
                    print(f"  结算时间: {row['result_time']}")
                    print(f"  开仓金额 (Stake/本金): {row['stake_amount']}")
                    print(f"  结算金额 (result_amount): {row['result_amount']} (负数，损失的本金)")
                    print(f"  平台盈亏: {row['platform_profit_loss']:.6f} (正数=平台盈利)")
                    print(f"  用户损失: {abs(row['result_amount'])} (等于本金)")
                    print(f"  验证: ABS(result_amount) = stake_amount? {abs(abs(row['result_amount']) - row['stake_amount']) < 0.01}")
            
            # 显示 Draw 的仓位
            if draw_positions:
                print("\n" + "=" * 100)
                print(f"平局仓位 (Draw) - 显示 {len(draw_positions)} 个")
                print("=" * 100)
                for i, row in enumerate(draw_positions, 1):
                    print(f"\n【仓位 {i}】")
                    print(f"  Position ID: {row['position_id']}")
                    print(f"  用户: {row['owner']}")
                    print(f"  资产: {row['asset']}")
                    print(f"  方向: {row['direction']}")
                    print(f"  倍数: {row['multiplier']}")
                    print(f"  Premium: {row['premium']}")
                    print(f"  开仓时间: {row['open_time']}")
                    print(f"  结算时间: {row['result_time']}")
                    print(f"  开仓金额 (Stake/本金): {row['stake_amount']}")
                    print(f"  结算金额 (result_amount): {row['result_amount']} (返还的本金)")
                    print(f"  平台盈亏: {row['platform_profit_loss']:.6f} (0=平台不盈不亏)")
                    print(f"  验证: result_amount = stake_amount? {abs(row['result_amount'] - row['stake_amount']) < 0.01}")
        
        print("\n" + "=" * 100)
        print("总结验证")
        print("=" * 100)
        
        # 验证总结
        query_summary = """
        WITH position_data AS (
            SELECT 
                t1.ui_amount AS stake_amount,
                t2.ui_amount AS result_amount,
                t2.metadata->>'result' AS result
            FROM txn t1
            JOIN txn t2 ON t1.position_id = t2.position_id
            WHERE t1.kind = 'open_position'
              AND t2.kind = 'position_result'
        )
        SELECT 
            result,
            COUNT(*) AS count,
            COALESCE(SUM(stake_amount), 0) AS total_stake,
            COALESCE(SUM(result_amount), 0) AS total_result_amount,
            COALESCE(SUM(CASE WHEN result = 'Lose' THEN ABS(result_amount) ELSE 0 END), 0) AS total_loss_abs,
            -- 验证 Lose: ABS(result_amount) 应该等于 stake_amount
            COUNT(CASE WHEN result = 'Lose' AND ABS(result_amount - stake_amount) < 0.01 THEN 1 END) AS lose_matches_stake,
            -- 验证 Draw: result_amount 应该等于 stake_amount
            COUNT(CASE WHEN result = 'Draw' AND ABS(result_amount - stake_amount) < 0.01 THEN 1 END) AS draw_matches_stake
        FROM position_data
        GROUP BY result;
        """
        
        result_summary = await db_manager.execute_query(query_summary)
        if result_summary:
            print("\n按结果类型汇总:")
            for row in result_summary:
                print(f"\n{row['result']}:")
                print(f"  数量: {row['count']}")
                print(f"  总 Stake: {row['total_stake']:.2f}")
                print(f"  总 result_amount: {row['total_result_amount']:.2f}")
                if row['result'] == 'Lose':
                    print(f"  总损失(绝对值): {row['total_loss_abs']:.2f}")
                    print(f"  验证: ABS(result_amount) = stake_amount 的匹配数: {row['lose_matches_stake']} / {row['count']}")
                if row['result'] == 'Draw':
                    print(f"  验证: result_amount = stake_amount 的匹配数: {row['draw_matches_stake']} / {row['count']}")
        
        print()
        
    except Exception as e:
        print(f'错误: {str(e)}')
        import traceback
        traceback.print_exc()
    finally:
        await db_manager.close()


if __name__ == '__main__':
    asyncio.run(verify_specific_positions())
