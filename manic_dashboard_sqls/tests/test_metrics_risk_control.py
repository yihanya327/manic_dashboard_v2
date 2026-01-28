"""
测试 metrics_risk_control.sql 中的所有查询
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
        "id": "5.3.2",
        "name": "IV vs User Win Rate（最近30天）",
        "query": """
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
        """
    },
    {
        "id": "5.3.3",
        "name": "IV vs Gross Profit（最近30天）",
        "query": """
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
        """
    },
    {
        "id": "5.4.1",
        "name": "Daily PnL with Drawdown（最近90天）",
        "query": """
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
        """
    },
    {
        "id": "5.4.2",
        "name": "Top Loss Days（最近90天，Top 10）",
        "query": """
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
        """
    },
    {
        "id": "5.4.3",
        "name": "P95/P99 Daily Loss（最近90天）",
        "query": """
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
        """
    },
    {
        "id": "5.4.4",
        "name": "Maximum Drawdown（最近90天）",
        "query": """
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
    report_file = test_results_dir / f"test_report_risk_control_{timestamp}.md"
    json_file = test_results_dir / f"test_report_risk_control_{timestamp}.json"
    
    results = {
        "test_time": datetime.now().isoformat(),
        "total_queries": len(TEST_QUERIES),
        "passed": 0,
        "failed": 0,
        "queries": []
    }
    
    report_lines = []
    report_lines.append("# 风险控制 Metrics SQL 测试报告\n")
    report_lines.append(f"**测试时间**: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
    report_lines.append(f"**测试文件**: `metrics_risk_control.sql`\n")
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
