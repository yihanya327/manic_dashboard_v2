"""
测试 metrics_user_growth.sql 中的所有查询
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
        "id": "2.1.1",
        "name": "DAU 趋势（按日期，最近30天）",
        "query": """
            SELECT 
                DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
                COUNT(DISTINCT owner) AS dau
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
            GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
            ORDER BY date;
        """
    },
    {
        "id": "2.1.2",
        "name": "WAU 趋势（按周，最近12周）",
        "query": """
            SELECT 
                DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
                COUNT(DISTINCT owner) AS wau
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
            GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
            ORDER BY week_start;
        """
    },
    {
        "id": "2.1.3",
        "name": "MAU 趋势（按月，最近12个月）",
        "query": """
            SELECT 
                DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
                COUNT(DISTINCT owner) AS mau
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
            GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
            ORDER BY month_start;
        """
    },
    {
        "id": "2.2.1",
        "name": "DAU 切片分类（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "2.3.1",
        "name": "orders_per_dau 趋势（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "2.3.2",
        "name": "orders_per_wau 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "2.3.3",
        "name": "orders_per_mau 趋势（按月，最近12个月）",
        "query": """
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
        """
    },
    {
        "id": "2.4.1",
        "name": "stake_per_order 趋势（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "2.4.2",
        "name": "stake_per_order 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "2.4.3",
        "name": "stake_per_order 趋势（按月，最近12个月）",
        "query": """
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
        """
    },
    {
        "id": "2.5.1",
        "name": "orders_count 趋势（按日期，最近30天）",
        "query": """
            SELECT 
                DATE_TRUNC('day', TO_TIMESTAMP(ts))::date AS date,
                COUNT(*) AS orders_count
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
            GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(ts))::date
            ORDER BY date;
        """
    },
    {
        "id": "2.5.2",
        "name": "orders_count 趋势（按周，最近12周）",
        "query": """
            SELECT 
                DATE_TRUNC('week', TO_TIMESTAMP(ts))::date AS week_start,
                COUNT(*) AS orders_count
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
            GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(ts))::date
            ORDER BY week_start;
        """
    },
    {
        "id": "2.5.3",
        "name": "orders_count 趋势（按月，最近12个月）",
        "query": """
            SELECT 
                DATE_TRUNC('month', TO_TIMESTAMP(ts))::date AS month_start,
                COUNT(*) AS orders_count
            FROM txn
            WHERE kind = 'open_position'
              AND ts >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
            GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(ts))::date
            ORDER BY month_start;
        """
    },
    {
        "id": "2.6.1",
        "name": "deposit 趋势（按日期，最近30天）",
        "query": """
            SELECT 
                DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date AS date,
                COUNT(*) AS deposit_count,
                COALESCE(SUM(amount::numeric), 0) AS total_deposit
            FROM deposit
            WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC') - INTERVAL '30 days')::bigint
            GROUP BY DATE_TRUNC('day', TO_TIMESTAMP(timestamp))::date
            ORDER BY date;
        """
    },
    {
        "id": "2.6.2",
        "name": "deposit 趋势（按周，最近12周）",
        "query": """
            SELECT 
                DATE_TRUNC('week', TO_TIMESTAMP(timestamp))::date AS week_start,
                COUNT(*) AS deposit_count,
                COALESCE(SUM(amount::numeric), 0) AS total_deposit
            FROM deposit
            WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('week', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 weeks')::bigint
            GROUP BY DATE_TRUNC('week', TO_TIMESTAMP(timestamp))::date
            ORDER BY week_start;
        """
    },
    {
        "id": "2.6.3",
        "name": "deposit 趋势（按月，最近12个月）",
        "query": """
            SELECT 
                DATE_TRUNC('month', TO_TIMESTAMP(timestamp))::date AS month_start,
                COUNT(*) AS deposit_count,
                COALESCE(SUM(amount::numeric), 0) AS total_deposit
            FROM deposit
            WHERE timestamp >= EXTRACT(EPOCH FROM DATE_TRUNC('month', NOW() AT TIME ZONE 'UTC') - INTERVAL '12 months')::bigint
            GROUP BY DATE_TRUNC('month', TO_TIMESTAMP(timestamp))::date
            ORDER BY month_start;
        """
    },
    {
        "id": "2.7.1",
        "name": "turnover_rate 趋势（按日期，最近30天）",
        "query": """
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
        """
    },
    {
        "id": "2.7.2",
        "name": "turnover_rate 趋势（按周，最近12周）",
        "query": """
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
        """
    },
    {
        "id": "2.7.3",
        "name": "turnover_rate 趋势（按月，最近12个月）",
        "query": """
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
    report_file = test_results_dir / f"test_report_user_growth_{timestamp}.md"
    json_file = test_results_dir / f"test_report_user_growth_{timestamp}.json"
    
    results = {
        "test_time": datetime.now().isoformat(),
        "total_queries": len(TEST_QUERIES),
        "passed": 0,
        "failed": 0,
        "queries": []
    }
    
    report_lines = []
    report_lines.append("# 用户增长与行为分析 Metrics SQL 测试报告\n")
    report_lines.append(f"**测试时间**: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
    report_lines.append(f"**测试文件**: `metrics_user_growth.sql`\n")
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
