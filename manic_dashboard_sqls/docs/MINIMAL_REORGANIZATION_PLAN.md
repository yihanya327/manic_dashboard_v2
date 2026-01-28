# 最小改动重组方案

## 目标
- ✅ 尽量保留现有组件和代码，最小化修改
- ✅ 按照PRD的5个模块重新组织视图
- ✅ PRD的5个模块结构完整，不修改

---

## 一、现有视图到PRD模块的映射关系

### 现有视图 → PRD模块映射

| 现有视图 | 包含的PRD模块内容 | 处理方式 |
|---------|-----------------|---------|
| **Overview** | 模块1（部分）+ 模块3（部分）+ 模块4（部分） | **拆分**：将内容分配到对应模块 |
| **Analytics** | 模块1（部分）+ 模块3（部分） | **拆分**：将内容分配到对应模块 |
| **Risk Monitor** | 模块5（完整） | **保留**：直接作为模块5 |
| **Top Traders** | 模块5（部分） | **保留**：作为模块5的一部分 |
| **Mode Analysis** | 模块1（部分）+ 模块3（部分） | **拆分**：按指标归属分配到模块1和模块3 |
| **Leverage** | 模块3（部分）+ 模块5（部分） | **拆分**：按指标归属分配到模块3和模块5 |

---

## 二、新的视图结构（PRD的5个模块）

### 新的导航结构

```typescript
type NavView = 
  | 'pnl-overview'      // 模块1：核心PnL概览
  | 'user-growth'       // 模块2：用户增长与行为分析
  | 'pricing-winrate'   // 模块3：定价与胜率
  | 'cost-rebate'       // 模块4：成本与分润能力
  | 'risk-control';     // 模块5：Risk Control
```

---

## 三、模块重组方案（最小改动）

### 📊 模块1：核心PnL概览 (`pnl-overview`)

**重要说明**：Overview 视图完全保留不变，新模块复用其组件

**复用Overview视图的组件**（通过import复用，不修改Overview）：
- ✅ Total Volume (`total_received`) → 复用 Overview 中的卡片
  - **计算方式**：`Stake = 用户总下单额 = total_received`
- ✅ Total Payout (`total_payout`) → 复用 Overview 中的卡片
  - **计算方式**：`Total Payout = 平台总赔付 = total_payout`
- ✅ Net Income (`net_income`) → 复用 Overview 中的卡片
  - **计算方式**：`Revenue = 用户总下单额 - 平台总赔付 = total_received - total_payout`
- ✅ Gas Usage 相关 → 可选复用（如果需要在PnL中显示）

**复用Mode Analysis视图的组件**（通过import复用）：
- ✅ `OrderVolumeByModeTable` - Stake by mode
  - **计算方式**：`Stake by mode = 按模式汇总的用户总下单额`
- ✅ `OrderVolumeByModeAssetTable` - Stake by mode + asset
  - **计算方式**：`Stake by mode + asset = 按模式和资产汇总的用户总下单额`
- ✅ `OrderVolumeTrendChart` - Stake 趋势
  - **计算方式**：`Stake 趋势 = 按时间周期（Daily/Weekly/Monthly）汇总的Stake`
- ✅ `PlatformProfitByModeTable` - Gross Profit by mode
  - **计算方式**：`Gross Profit by mode = Revenue by mode - 总可变成本 by mode`
- ✅ `PlatformProfitByModeAssetTable` - Gross Profit by mode + asset
  - **计算方式**：`Gross Profit by mode + asset = Revenue by mode + asset - 总可变成本 by mode + asset`
- ✅ `PlatformProfitTrendChart` - Gross Profit 趋势
  - **计算方式**：`Gross Profit 趋势 = 按时间周期汇总的 Gross Profit`

**复用Analytics视图的组件**（通过import复用）：
- ✅ `DailyStatsChart` - 完整复用，或创建新版本只显示Stake/Revenue相关
  - **计算方式**：`Stake/Revenue 趋势 = 按日期汇总的 Stake 和 Revenue`

**需要新增的组件**（新建，不影响现有）：
- ❌ `YearlyProgressBar` - 年度Revenue和Stake进度条
  - **计算方式**：
    - `Yearly Revenue = 从年初至今的累计 Revenue`
    - `Yearly Stake = 从年初至今的累计 Stake`
    - `进度百分比 = (实际值 / 年度目标) * 100%`
- ❌ `GrossProfitRateChart` - Gross Profit Rate 趋势图
  - **计算方式**：`Gross Profit Rate = Gross Profit / Revenue`
    - `Gross Profit = Revenue - 总可变成本`
    - `总可变成本 = Affiliate rebate + User rebate + Gas + Turnkey等`
- ❌ `HouseEdgeChart` - House Edge Rate vs benchmark
  - **计算方式**：`House Edge Rate = 平台总收入 / 用户总下注额 = Gross Profit / Stake`
    - **基准线**：8%（需要在图表中显示）
    - **报警阈值**：低于4% = red flag（需要TG alert）

**改动量**：**极小**
- Overview 视图完全不动
- 新模块通过 import 复用 Overview 的组件
- 新增3个组件

---

### 👥 模块2：用户增长与行为分析 (`user-growth`)

**保留的现有组件**：无（模块2完全缺失）

**需要新增的组件**（全部新建，不影响现有）：
- ❌ `DAUTrendChart` - DAU 趋势图（支持Daily/Weekly/Monthly）
  - **计算方式**：`DAU = at least one order per day = 每日完成至少一笔下单的用户数量`
    - 支持时间周期：Daily/Weekly/Monthly
- ❌ `DAUSegmentChart` - DAU 切片分类（高频/中频/低频）
  - **计算方式**：`DAU 切片 = 按用户下单频率分层`
    - 高频：每日下单次数 >= X（待定义）
    - 中频：每日下单次数在 Y-Z 之间（待定义）
    - 低频：每日下单次数 < Y（待定义）
- ❌ `OrdersPerDAUChart` - orders_per_dau 趋势
  - **计算方式**：`orders_per_dau_<period> = 总下单次数 / DAU`
    - 按时间周期（Daily/Weekly/Monthly）计算
- ❌ `StakePerOrderChart` - stake_per_order 趋势
  - **计算方式**：`stake_per_order_<period> = Total Stake / 总下单次数`
    - 按时间周期（Daily/Weekly/Monthly）计算
- ❌ `OrdersCountChart` - orders_count 趋势
  - **计算方式**：`orders_count_<period> = 按时间周期汇总的总下单次数`
    - 支持时间周期：Daily/Weekly/Monthly
- ❌ `DepositChart` - deposit 趋势
  - **计算方式**：`deposit = 用户总存款（不考虑是否下注）`
    - 按时间周期汇总
- ❌ `TurnoverRateChart` - turnover_rate 趋势
  - **计算方式**：`turnover_rate_<period> = Total Stake / Total Deposit`
    - 按时间周期（Daily/Weekly/Monthly）计算

**改动量**：**无**（完全新建，不影响现有代码）

---

### 📈 模块3：定价与胜率 (`pricing-winrate`)

**保留的现有组件**（直接复用，不修改）：
- ✅ `UserWinRateByModeTable` - user_win_rate_by_mode
  - **计算方式**：`user_win_rate_by_mode = 按模式计算的用户胜率`
- ✅ `UserWinrateByModeAssetTable` - user_win_rate_by_mode_asset
  - **计算方式**：`user_win_rate_by_mode_asset = 按模式和资产计算的用户胜率`
- ✅ `UserWinrateTrendChart` - user_win_rate 趋势
  - **计算方式**：`user_win_rate 趋势 = 按时间周期（Hourly/Daily/Weekly/Monthly）计算的用户胜率`
- ✅ `WinrateByMultiplierToday/Historical` - user_win_rate_by_multiples（从Leverage视图迁移）
  - **计算方式**：`user_win_rate_by_multiples = 按倍数分组的用户胜率`
- ✅ `WinPayoutRateByMultiplierToday/Historical` - Payout by multiples（从Leverage视图迁移）
  - **计算方式**：`Payout by multiples = 按倍数分组的 Payout 率`
- ✅ `OddsByMultiplierToday/Historical` - Payout 相关（从Leverage视图迁移）
  - **计算方式**：`Odds = 赔率，用于计算 Payout`

**从Overview视图迁移**（只移动位置，不修改组件）：
- ✅ Platform Win Rate (`win_rate`) → 需要区分 by_count 和 by_stake
  - **计算方式**：
    - `user_win_rate_by_count = winning_orders_count / total_orders`
    - `user_win_rate_by_stake = winning_stake / total_stake`

**从Analytics视图迁移**（只移动位置，不修改组件）：
- ✅ `DailyStatsChart` 中的 `win_rate` → user_win_rate 趋势
  - **计算方式**：`user_win_rate 趋势 = 按日期计算的用户胜率`

**从Mode Analysis视图迁移**（只移动位置，不修改组件）：
- ✅ `UserWinRateByModeTable`
- ✅ `UserWinrateByModeAssetTable`
- ✅ `UserWinrateTrendChart`

**从Leverage视图迁移**（只移动位置，不修改组件）：
- ✅ Winrate相关组件
- ✅ Payout相关组件

**需要新增的组件**（新建，不影响现有）：
- ❌ `UserWinRateByCountChart` - user_win_rate_by_count 独立显示
  - **计算方式**：`user_win_rate_by_count = winning_orders_count / total_orders`
    - 支持时间周期：Hourly/Daily/Weekly/Monthly
    - 呈现形式：文字 + historical chart
- ❌ `UserWinRateByStakeChart` - user_win_rate_by_stake 独立显示
  - **计算方式**：`user_win_rate_by_stake = winning_stake / total_stake`（平台视角）
    - 支持时间周期：Hourly/Daily/Weekly/Monthly
    - 呈现形式：文字 + historical chart
- ❌ `UserWinRateByTimeframeTable` - user_win_rate_by_timeframe
  - **计算方式**：`user_win_rate_by_timeframe = 按到期时长（timeframe）分组的用户胜率`
    - 呈现形式：table（不加图表）
- ❌ `PayoutChart` - Payout（by stake 加权平均）独立显示
  - **计算方式**：`Payout (by stake 加权平均) = Σ(payout_if_win * stake) / Σ(stake)`
    - `payout_if_win = 当用户预测正确时，平台支付的赔率（如 1.85）`
    - 需要定义周期（这个时刻在变）
    - 支持按multiplier切片
- ❌ `IVvsWinRateChart` - iv vs user win rate
  - **计算方式**：`IV (Implied Volatility) vs user_win_rate 的关系图表`
    - 用于分析高波动时段的影响
- ❌ `IVvsGrossProfitChart` - iv vs gross profit
  - **计算方式**：`IV (Implied Volatility) vs Gross Profit 的关系图表`
    - 用于分析高波动时段的影响
- ❌ `AlertSystem` - 预警系统组件
  - **计算方式**：
    - `预警触发条件1：整体win rate或某一组用户的数据偏离基准线`
    - `预警触发条件2：整体payout或某一组用户的数据偏离基准线`
    - `House edge rate 验证：1 - user_win_rate * payout_rate = House_edge_rate`
    - 报警方式：TG alert

**改动量**：**小**
- 移动现有组件到新视图
- 从Leverage视图迁移部分组件
- 新增7个组件

---

### 💰 模块4：成本与分润能力 (`cost-rebate`)

**保留的现有组件**（直接复用，不修改）：
- ✅ Gas Usage 相关组件（从Overview视图迁移）

**从Overview视图迁移**（只移动位置，不修改组件）：
- ✅ Gas Balance
  - **计算方式**：`Gas Balance = 当前Gas余额（SOL）`
- ✅ Gas Total Deposited
  - **计算方式**：`Gas Total Deposited = 累计Gas存款（SOL）`
- ✅ Gas Consumed
  - **计算方式**：`Gas Consumed = 累计Gas消耗（SOL）`
    - 对应PRD中的 `operating cost (gas fee)`
    - 注意：`operating cost = gas fee + turnkey`，但目前只能监控gas fee

**需要新增的组件**（新建，不影响现有）：
- ❌ `AffiliateRebateChart` - Affiliate Rebate 金额和占比
  - **计算方式**：
    - `Affiliate Rebate 金额 = 渠道返佣总金额`
    - `Affiliate Rebate 占比 = Affiliate Rebate 金额 / Total Stake`
    - 呈现形式：金额 + 占Total stake比例
- ❌ `UserRebateChart` - User Rebate/Cashback 金额和占比
  - **计算方式**：
    - `User Rebate/Cashback 金额 = 用户运营成本总金额`
    - `User Rebate/Cashback 占比 = User Rebate 金额 / Total Stake`
    - 呈现形式：金额 + 占Total Stake比例
- ❌ `MarketingRebateCostChart` - marketing_rebate_cost 趋势
  - **计算方式**：`marketing_rebate_cost = Per-order rebate ratio`
    - `包括返现给获客渠道的，和返现给用户的`
    - 按时间周期（Daily/Weekly/Monthly）汇总

**改动量**：**小**
- 移动Gas相关组件到新视图
- 新增3个组件

---

### 🛡️ 模块5：Risk Control (`risk-control`)

**保留的现有组件**（完全保留，不修改）：
- ✅ `RiskMonitor` 视图的所有内容（直接作为模块5）
- ✅ `PendingPositionsTable`
- ✅ `PendingByModeTable`
- ✅ `PositionSummaryTable`
- ✅ `Leaderboard`（从Top Traders视图迁移）

**从Risk Monitor视图保留**（完全保留，不修改）：
- ✅ Total Funds
  - **计算方式**：`Total Funds = 平台总资金`
- ✅ Max Theoretical Payout
  - **计算方式**：`Max Theoretical Payout = 最大理论赔付`
- ✅ Coverage Ratio
  - **计算方式**：`Coverage Ratio = 覆盖率 = Liquidity / Payout ratio`
- ✅ Expected Payout
  - **计算方式**：`Expected Payout = 实时预期赔付`
- ✅ Active Alerts
  - **计算方式**：`Active Alerts = 紧急系统警告数量`
- ✅ Expected Profit
  - **计算方式**：`Expected Profit = 实时预期利润`
- ✅ High Risk Pos.
  - **计算方式**：`High Risk Pos. = 高风险仓位占比`
- ✅ Long/Short Ratio → UP/DOWN stake share
  - **计算方式**：`UP/DOWN stake share = 多空订单占比`
    - `UP stake占比 = UP方向订单总金额 / 总订单金额`
    - `DOWN stake占比 = DOWN方向订单总金额 / 总订单金额`
- ✅ Price Concentration
  - **计算方式**：`Price Concentration = 价格集中度 = Strike price clustering`

**从Leverage视图迁移**（只移动位置，不修改组件）：
- ✅ `PriceDifferenceByMultiplier` - price diff pyth vs offchain
  - **计算方式**：`price diff = pyth价格 - offchain价格`
    - 按multiplier分组统计
- ✅ `PriceDifferenceSummary` - price diff 汇总
  - **计算方式**：`price diff 汇总统计（平均值、中位数、标准差等）`
- ✅ `PriceSigma2Trend` - iv vs price
  - **计算方式**：`IV (Implied Volatility) vs 价格趋势`
    - `new_sigma2 = 新的波动率参数`

**需要新增的组件**（新建，不影响现有）：
- ❌ `PriceAnomalyDetector` - price anomaly 检测
  - **计算方式**：`price anomaly = 价格异常检测`
    - 检测价格偏离正常范围的情况
- ❌ `PayoutAdjustmentTrace` - payout 调整痕迹（lambda/vega）
  - **计算方式**：
    - `lambda call/put = 单边暴露下的call/put的lambda值`
    - `vega call/put = 单边暴露下的call/put的vega值`
    - `payout调整痕迹 = 根据lambda/vega调整payout的历史记录`
- ❌ `HighVolatilityMonitor` - 高波动时间段监控
  - **计算方式**：
    - `高波动时间段 = 事件窗口（event window）`
    - `监控指标：wr（win rate）、r（house edge rate）、payout 的跃迁`
    - `iv vs user win rate = 高波动时段的IV与用户胜率关系`
    - `iv vs gross profit = 高波动时段的IV与Gross Profit关系`
- ❌ `TailLossAnalysis` - 尾部损益分析
  - **计算方式**：
    - `Top loss hours/days = 亏损最大的小时/天数`
    - `p95/p99 日亏损 = 95%/99%分位数的日亏损`
    - `最大回撤 = 以平台视角计算的最大回撤`
    - 呈现形式：图表 + table

**改动量**：**小**
- Risk Monitor视图完全保留
- 从Leverage视图迁移部分组件
- 从Top Traders视图迁移Leaderboard
- 新增4个组件

---

## 四、具体实施步骤（最小改动）

### Step 1: 创建新的导航结构
- 修改 `NavView` 类型定义（添加5个新模块，保留原有视图）
- 更新导航菜单（5个新模块 + 原有视图）
- **不改动任何现有组件和视图**

### Step 2: 创建模块1视图 (`pnl-overview`)
- **复用** Overview 视图的组件（通过 import）
- **复用** Mode Analysis 视图的组件（通过 import）
- **复用** Analytics 视图的组件（通过 import）
- 新增3个组件（YearlyProgressBar, GrossProfitRateChart, HouseEdgeChart）
- **Overview/Analytics/Mode Analysis 视图完全不动**

### Step 3: 创建模块2视图 (`user-growth`)
- 完全新建，不影响现有代码
- 新增7个组件

### Step 4: 创建模块3视图 (`pricing-winrate`)
- 从Overview、Analytics、Mode Analysis视图复制相关组件引用
- 从Leverage视图复制相关组件引用
- 新增7个组件
- **现有组件代码完全不动**

### Step 5: 创建模块4视图 (`cost-rebate`)
- 从Overview视图复制Gas相关组件引用
- 新增3个组件
- **现有组件代码完全不动**

### Step 6: 创建模块5视图 (`risk-control`)
- 直接使用Risk Monitor视图的内容
- 从Leverage视图复制相关组件引用
- 从Top Traders视图复制Leaderboard
- 新增4个组件
- **现有组件代码完全不动**

### Step 7: 保留原有视图
- **Overview 视图完全保留**，不做任何修改
- **Analytics 视图完全保留**，不做任何修改
- **Mode Analysis 视图完全保留**，不做任何修改
- **Risk Monitor 视图完全保留**，作为模块5的基础
- **Top Traders 视图完全保留**，Leaderboard 可同时在模块5显示
- **Leverage 视图完全保留**，相关组件可同时在模块3和模块5显示

---

## 五、改动量统计

| 操作类型 | 数量 | 说明 |
|---------|------|------|
| **完全保留的视图** | 6个 | Overview, Analytics, Risk Monitor, Top Traders, Mode Analysis, Leverage 完全不动 |
| **完全保留的组件** | ~20个 | 现有组件代码完全不动 |
| **复用的组件** | ~15个 | 在新模块中通过 import 复用，原视图不变 |
| **新建的组件** | ~24个 | 完全新建，不影响现有代码 |
| **修改的组件** | 0个 | **不修改任何现有组件和视图的代码** |

---

## 六、优势

1. ✅ **最小改动**：现有视图和组件代码完全不动
2. ✅ **零风险**：原有功能完全保留，新模块通过复用实现
3. ✅ **可回滚**：原有视图完全保留，随时可以切换回去
4. ✅ **渐进式**：可以逐个模块实施，不影响其他模块和原有视图
5. ✅ **PRD完整**：5个模块结构完整，符合PRD要求
6. ✅ **双重访问**：用户可以通过原有视图或新模块访问相同功能

---

## 七、注意事项

1. **组件复用**：同一个组件可以在多个视图显示（通过props控制）
2. **数据API**：确保新组件使用相同的API接口
3. **样式统一**：新组件使用现有的UI组件库
4. **测试**：移动组件后需要测试功能是否正常

---

## 八、实施优先级

1. **P0**：模块1（核心PnL）- 最重要，改动小
2. **P0**：模块5（Risk Control）- 已有完整内容，只需整合
3. **P1**：模块3（定价与胜率）- 有基础，需要整合
4. **P1**：模块4（成本与分润）- 改动小
5. **P2**：模块2（用户增长）- 完全新建，不影响现有

---

## 九、代码示例

### 新的Dashboard结构

```typescript
// 新的导航结构：保留原有视图 + 新增PRD模块
type NavView = 
  // 原有视图（完全保留）
  | 'overview'          // 原有Overview视图，完全不动
  | 'analytics'         // 原有Analytics视图，完全不动
  | 'risk'              // 原有Risk Monitor视图，完全不动
  | 'users'             // 原有Top Traders视图，完全不动
  | 'mode'              // 原有Mode Analysis视图，完全不动
  | 'leverage'          // 原有Leverage视图，完全不动
  // 新增PRD模块
  | 'pnl-overview'      // 模块1：核心PnL概览
  | 'user-growth'       // 模块2：用户增长
  | 'pricing-winrate'   // 模块3：定价与胜率
  | 'cost-rebate'       // 模块4：成本与分润
  | 'risk-control';     // 模块5：Risk Control

const renderContent = () => {
  switch (activeView) {
    // 原有视图保持不变
    case 'overview':
      return <OverviewView />; // 完全不动
    
    case 'analytics':
      return <AnalyticsView />; // 完全不动
    
    // ... 其他原有视图
    
    // 新增PRD模块
    case 'pnl-overview':
      return (
        <div>
          {/* 复用Overview的组件 */}
          <FinancialStatsSection /> {/* 从Overview复用 */}
          
          {/* 复用Mode Analysis的组件 */}
          <OrderVolumeByModeTable />
          <PlatformProfitByModeTable />
          
          {/* 新增组件 */}
          <YearlyProgressBar />
          <GrossProfitRateChart />
          <HouseEdgeChart />
        </div>
      );
    
    // ... 其他新模块
  }
};
```

---

## 十、计算方式汇总表

### 核心指标计算公式

| 指标 | 计算公式 | 说明 |
|------|---------|------|
| **Stake** | `Stake = 用户总下单额 = total_received` | 基础指标 |
| **Revenue** | `Revenue = 用户总下单额 - 平台总赔付 = total_received - total_payout` | 核心PnL指标 |
| **Gross Profit** | `Gross Profit = Revenue - 总可变成本`<br>`总可变成本 = Affiliate rebate + User rebate + Gas + Turnkey等` | 核心PnL指标 |
| **Gross Profit Rate** | `Gross Profit Rate = Gross Profit / Revenue` | 核心PnL指标 |
| **House Edge Rate** | `House Edge Rate = Gross Profit / Stake` | 基准线：8%，报警阈值：4% |
| **user_win_rate_by_count** | `user_win_rate_by_count = winning_orders_count / total_orders` | 定价与胜率指标 |
| **user_win_rate_by_stake** | `user_win_rate_by_stake = winning_stake / total_stake` | 定价与胜率指标 |
| **Payout (加权平均)** | `Payout = Σ(payout_if_win * stake) / Σ(stake)` | 定价与胜率指标 |
| **DAU** | `DAU = at least one order per day` | 用户增长指标 |
| **orders_per_dau** | `orders_per_dau = 总下单次数 / DAU` | 用户增长指标 |
| **stake_per_order** | `stake_per_order = Total Stake / 总下单次数` | 用户增长指标 |
| **turnover_rate** | `turnover_rate = Total Stake / Total Deposit` | 用户增长指标 |
| **operating cost** | `operating cost = gas fee + turnkey` | 成本与分润指标（目前只能监控gas fee） |
| **marketing_rebate_cost** | `marketing_rebate_cost = Per-order rebate ratio` | 成本与分润指标 |

### House Edge Rate 验证公式

```
House Edge Rate = 1 - user_win_rate * payout_rate
```

用于验证 House Edge Rate 的计算是否正确。

---

## 十一、总结

这个方案的核心思想：
- ✅ **现有视图完全不动** - Overview、Analytics等所有原有视图完全保留
- ✅ **组件复用** - 新模块通过 import 复用原有组件，不修改原视图
- ✅ **新建缺失组件** - 不影响现有代码
- ✅ **PRD模块完整** - 5个模块结构清晰，符合PRD要求
- ✅ **改动量最小** - 主要是复用和新建，不修改任何现有代码
- ✅ **双重访问** - 用户可以通过原有视图或新PRD模块访问功能
- ✅ **计算方式明确** - 每个指标都有清晰的计算公式和说明