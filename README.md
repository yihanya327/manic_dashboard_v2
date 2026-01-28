# Manic Dashboard V2

Dashboard V2 项目文档和代码集合。

## 目录结构

```
manic_dashboard_v2/
├── manic_dashboard_sqls/          # SQL 查询和测试
│   ├── metrics_pnl.sql                    # PnL 指标查询
│   ├── metrics_pricing_winrate.sql        # 定价与胜率指标查询
│   ├── metrics_user_growth.sql            # 用户增长指标查询
│   ├── metrics_risk_control.sql           # 风险控制指标查询
│   ├── connect_manic_db.py                # 数据库连接脚本
│   ├── dashboard_sql_functions.sql         # SQL 函数定义
│   ├── tests/                             # 测试脚本和结果
│   │   ├── test_metrics_pnl.py
│   │   ├── test_metrics_pricing_winrate.py
│   │   ├── test_metrics_user_growth.py
│   │   ├── test_metrics_risk_control.py
│   │   └── test_results/                  # 测试结果 JSON 和 Markdown
│   ├── docs/                              # 文档
│   │   ├── NEW_METRICS_SQL_QUERIES.md
│   │   ├── NEW_METRICS_SUMMARY.md
│   │   └── ...
│   └── README.md                          # SQL 模块说明
│
└── prd/                                  # 产品设计文档
    └── ui/                               # UI 设计文档
        ├── UI_DESIGN_DOCUMENT.md         # 主设计文档（完整 UI 设计）
        ├── SUMMARY.md                    # 快速总结
        └── README.md                     # 目录说明
```

## 模块说明

### 1. PnL 概览 (pnl-overview)
- **SQL 文件**: `manic_dashboard_sqls/metrics_pnl.sql`
- **UI 设计**: `prd/ui/UI_DESIGN_DOCUMENT.md` - 模块1
- **状态**: ✅ SQL 已实现
- **年度目标配置**:
  - Total Stake: $62,897,715
  - Revenue: $5,031,817
  - House Edge Rate: 8%

### 2. 用户增长 (user-growth)
- **SQL 文件**: `manic_dashboard_sqls/metrics_user_growth.sql`
- **UI 设计**: `prd/ui/UI_DESIGN_DOCUMENT.md` - 模块2
- **状态**: ⏳ 待实现

### 3. 定价与胜率 (pricing-winrate)
- **SQL 文件**: `manic_dashboard_sqls/metrics_pricing_winrate.sql`
- **UI 设计**: `prd/ui/UI_DESIGN_DOCUMENT.md` - 模块3
- **状态**: ⏳ 待实现

### 4. 风险控制 (risk-control)
- **SQL 文件**: `manic_dashboard_sqls/metrics_risk_control.sql`
- **UI 设计**: `prd/ui/UI_DESIGN_DOCUMENT.md` - 模块4
- **状态**: ⏳ 待实现

## 快速导航

### 文档
- **UI 设计文档**: [prd/ui/UI_DESIGN_DOCUMENT.md](./prd/ui/UI_DESIGN_DOCUMENT.md) - 完整的 UI 设计规范
- **快速总结**: [prd/ui/SUMMARY.md](./prd/ui/SUMMARY.md) - 模块和功能概览
- **SQL 模块说明**: [manic_dashboard_sqls/README.md](./manic_dashboard_sqls/README.md) - 数据库连接和 SQL 使用说明

### SQL 查询文件
- `manic_dashboard_sqls/metrics_pnl.sql` - PnL 指标查询
- `manic_dashboard_sqls/metrics_pricing_winrate.sql` - 定价与胜率指标
- `manic_dashboard_sqls/metrics_user_growth.sql` - 用户增长指标
- `manic_dashboard_sqls/metrics_risk_control.sql` - 风险控制指标

### 测试
- **测试脚本**: `manic_dashboard_sqls/tests/test_*.py`
- **测试结果**: `manic_dashboard_sqls/tests/test_results/test_report_*.md`

## 项目统计

- **功能组件**: 23 个
- **API 端点**: 26 个
- **图表类型**: 8 种
- **模块**: 4 个

## 使用说明

### 运行 SQL 测试

```bash
cd manic_dashboard_sqls
python tests/test_metrics_pnl.py
python tests/test_metrics_user_growth.py
python tests/test_metrics_pricing_winrate.py
python tests/test_metrics_risk_control.py
```

### 查看测试结果

测试结果保存在 `manic_dashboard_sqls/tests/test_results/` 目录，包含：
- JSON 格式的原始数据
- Markdown 格式的测试报告

### 数据库连接

参考 [manic_dashboard_sqls/README.md](./manic_dashboard_sqls/README.md) 了解数据库连接配置和使用方法。
