# 测试说明

## 目录结构

```
tests/
├── test_metrics_pnl.py      # PnL 指标测试脚本
├── test_results/            # 测试结果目录
│   ├── test_report_pnl_*.md # Markdown 格式测试报告
│   └── test_report_pnl_*.json # JSON 格式测试数据
└── README.md                # 本文件
```

## 运行测试

### 测试 PnL 指标

```bash
# 从 manic_dashboard_sqls 目录运行
python tests/test_metrics_pnl.py
```

## 测试内容

`test_metrics_pnl.py` 测试 `metrics_pnl.sql` 中的所有查询，包括：

1. **年度指标** (1.1.x)
   - 年度 Stake
   - 年度 Payout
   - 年度 Revenue
   - 年度数据按月汇总

2. **Gross Profit Rate 趋势** (1.2.x)
   - 按日期（最近30天）
   - 按周（最近12周）
   - 按月（最近12个月）

3. **House Edge Rate 趋势** (1.3.x)
   - 按日期（最近30天）
   - 按周（最近12周）
   - 当前值（今日）

## 测试报告

测试完成后，会在 `test_results/` 目录下生成：

- **Markdown 报告** (`test_report_pnl_YYYYMMDD_HHMMSS.md`)：包含详细的测试结果和示例数据
- **JSON 数据** (`test_report_pnl_YYYYMMDD_HHMMSS.json`)：包含结构化的测试数据，便于程序处理

## 注意事项

1. 测试需要数据库连接，确保 `connect_manic_db.py` 配置正确
2. 测试仅读取数据库，不会修改任何数据
3. 所有时间计算基于 UTC 时区
