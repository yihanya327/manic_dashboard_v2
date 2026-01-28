# Payout 计算方式详解

## 查询 3.4.1: Payout (by stake 加权平均) 趋势

### 字段说明

#### 1. `date` - 日期
- **说明**: 按日期分组，统计每天的 Payout 数据
- **计算**: `DATE_TRUNC('day', TO_TIMESTAMP(ts))::date`

#### 2. `total_winning_positions` - 获胜仓位总数
- **说明**: 当天所有获胜的仓位数量
- **计算**: `COUNT(*)` - 统计所有获胜的仓位（`result = 'Won'`）
- **示例**: 如果当天有 36 个仓位获胜，则 `total_winning_positions = 36`

#### 3. `total_stake` - 总下注额
- **说明**: 当天所有获胜仓位的总下注金额
- **计算**: `SUM(stake_amount)` - 对所有获胜仓位的 `ui_amount`（下注金额）求和
- **公式**: `total_stake = Σ(stake_amount)` 其中 `result = 'Won'`
- **示例**: 
  - 仓位1: stake = 10, 获胜
  - 仓位2: stake = 20, 获胜
  - 仓位3: stake = 30, 获胜
  - `total_stake = 10 + 20 + 30 = 60`

#### 4. `weighted_payout_sum` - 加权赔付总和
- **说明**: 所有获胜仓位的加权赔付金额总和
- **计算**: `SUM(payout_rate * stake_amount)`
- **详细步骤**:
  1. 对每个获胜仓位，计算 `payout_rate = 1 / premium`
  2. 计算每个仓位的加权赔付：`payout_rate * stake_amount`
  3. 对所有获胜仓位的加权赔付求和
- **公式**: `weighted_payout_sum = Σ(payout_rate_i * stake_amount_i)`
- **示例**:
  - 仓位1: premium = 0.5, stake = 10
    - `payout_rate = 1 / 0.5 = 2.0`
    - `weighted_payout = 2.0 * 10 = 20`
  - 仓位2: premium = 0.6, stake = 20
    - `payout_rate = 1 / 0.6 = 1.667`
    - `weighted_payout = 1.667 * 20 = 33.34`
  - `weighted_payout_sum = 20 + 33.34 = 53.34`

#### 5. `weighted_avg_payout` - 加权平均赔付率
- **说明**: 按 stake 加权的平均赔付率（这是核心指标）
- **计算**: `weighted_payout_sum / total_stake`
- **公式**: 
  ```
  weighted_avg_payout = Σ(payout_rate_i * stake_amount_i) / Σ(stake_amount_i)
                      = weighted_payout_sum / total_stake
  ```
- **含义**: 
  - 表示平台平均需要支付给用户的赔率
  - 例如：`weighted_avg_payout = 1.6280` 表示平均每 1 单位 stake，平台需要支付 1.6280 单位
- **示例**:
  - `weighted_payout_sum = 586.088315`
  - `total_stake = 360.000000`
  - `weighted_avg_payout = 586.088315 / 360.000000 = 1.6280`

---

## 核心概念解释

### Premium（保费）和 Payout Rate（赔付率）的关系

- **Premium**: 用户下注时需要支付的"保费"或"手续费"
  - 例如：`premium = 0.5` 表示用户下注 1 单位，需要支付 0.5 单位作为保费
  - 实际下注金额 = stake + premium * stake = stake * (1 + premium)

- **Payout Rate**: 用户获胜时，平台支付的赔率
  - `payout_rate = 1 / premium`
  - 例如：`premium = 0.5` → `payout_rate = 1 / 0.5 = 2.0`
  - 表示用户下注 1 单位，如果获胜，平台支付 2 单位（包括本金）

### 为什么使用加权平均？

**简单平均** vs **加权平均**:

- **简单平均**: `AVG(payout_rate)` - 不考虑下注金额，所有仓位的赔率直接平均
  - 问题：如果大部分小额订单赔率高，大额订单赔率低，简单平均会偏高

- **加权平均**: `Σ(payout_rate * stake) / Σ(stake)` - 按 stake 加权
  - 更准确：大额订单的赔率对整体影响更大
  - 反映平台实际需要支付的平均赔率

### 实际计算示例

假设某天有 3 个获胜仓位：

| 仓位 | stake | premium | payout_rate | weighted_payout |
|------|-------|---------|-------------|-----------------|
| A    | 100   | 0.5     | 2.0         | 200             |
| B    | 200   | 0.6     | 1.667       | 333.4           |
| C    | 60    | 0.4     | 2.5         | 150             |

**计算过程**:

1. `total_winning_positions = 3`
2. `total_stake = 100 + 200 + 60 = 360`
3. `weighted_payout_sum = 200 + 333.4 + 150 = 683.4`
4. `weighted_avg_payout = 683.4 / 360 = 1.8983`

**含义**: 
- 平台平均需要为每 1 单位 stake 支付 1.8983 单位
- 如果总 stake = 360，平台需要支付约 683.4 单位

---

## 业务意义

### 为什么这个指标重要？

1. **成本控制**: `weighted_avg_payout` 越高，平台支付给用户的越多，利润空间越小
2. **定价策略**: 可以通过调整 premium 来控制 payout_rate
3. **风险评估**: 如果 weighted_avg_payout 持续上升，说明平台赔付压力增大

### 与 House Edge 的关系

```
House Edge Rate = 1 - (user_win_rate * weighted_avg_payout)
```

- 如果 `user_win_rate = 0.5`（50%），`weighted_avg_payout = 1.8`
- 则 `House Edge Rate = 1 - (0.5 * 1.8) = 1 - 0.9 = 0.1 = 10%`
- 表示平台有 10% 的利润空间

---

## SQL 查询逻辑

```sql
-- 步骤1: 获取所有开仓记录（只包含获胜的）
WITH opened_positions AS (
    SELECT 
        position_id,
        ui_amount AS stake_amount,
        premium,
        payout_rate = 1.0 / premium  -- 计算赔付率
    FROM txn
    WHERE kind = 'open_position'
      AND premium > 0
),
resulted_positions AS (
    SELECT position_id
    FROM txn
    WHERE kind = 'position_result'
      AND result = 'Won'  -- 只统计获胜的
)
-- 步骤2: 关联开仓和结算，只保留获胜的仓位
SELECT 
    COUNT(*) AS total_winning_positions,           -- 获胜仓位数量
    SUM(stake_amount) AS total_stake,              -- 总下注额
    SUM(payout_rate * stake_amount) AS weighted_payout_sum,  -- 加权赔付总和
    SUM(payout_rate * stake_amount) / SUM(stake_amount) AS weighted_avg_payout  -- 加权平均赔付率
FROM opened_positions op
INNER JOIN resulted_positions rp ON op.position_id = rp.position_id
```

---

## 注意事项

1. **只统计获胜仓位**: 查询使用 `INNER JOIN`，只包含 `result = 'Won'` 的仓位
2. **Premium 必须大于 0**: 过滤条件 `(metadata->>'premium')::numeric > 0`
3. **按日期分组**: 每天的数据独立计算
4. **精度**: `weighted_avg_payout` 保留 4 位小数
