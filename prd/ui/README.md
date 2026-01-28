# UI 设计文档目录

本目录包含 Dashboard UI 的完整设计文档。

## 文档列表

- **[UI_DESIGN_DOCUMENT.md](./UI_DESIGN_DOCUMENT.md)** - 主设计文档
  - 包含所有4个模块的完整UI设计
  - 模块1: PnL 概览 (pnl-overview)
  - 模块2: 用户增长 (user-growth)
  - 模块3: 定价与胜率 (pricing-winrate)
  - 模块4: 风险控制 (risk-control)

## 快速导航

- [整体布局](#整体布局)
- [模块1: PnL 概览](#模块1-pnl-概览)
- [模块2: 用户增长](#模块2-用户增长)
- [模块3: 定价与胜率](#模块3-定价与胜率)
- [模块4: 风险控制](#模块4-风险控制)
- [API 端点映射](#api-端点映射)
- [图表类型说明](#图表类型说明)

## 数据来源

所有设计基于以下 SQL 文件：
- `manic_dashboard_sqls/metrics_pnl.sql`
- `manic_dashboard_sqls/metrics_pricing_winrate.sql`
- `manic_dashboard_sqls/metrics_user_growth.sql`
- `manic_dashboard_sqls/metrics_risk_control.sql`

测试结果参考：
- `manic_dashboard_sqls/tests/test_results/test_report_*.md`
