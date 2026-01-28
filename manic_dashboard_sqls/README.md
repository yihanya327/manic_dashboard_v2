# Manic Dashboard SQLs

数据库连接和 SQL 函数管理模块

## 文件说明

- **connect_manic_db.py** - 数据库连接脚本，支持 SSH 隧道和直接连接
- **dashboard_sql_functions.sql** - Dashboard 相关的 SQL 函数定义
- **requirements.txt** - Python 依赖包

## 安装依赖

```bash
pip install -r requirements.txt
```

## 数据库连接配置

### 连接方式

支持两种连接方式：

1. **SSH 隧道连接**（默认，推荐）
   - 通过 EC2 跳板机建立 SSH 隧道
   - 更安全，适合生产环境

2. **直接连接**
   - 直接连接到数据库
   - 需要网络可达

### 配置说明

编辑 `connect_manic_db.py` 中的配置：

```python
# 数据库配置
DB_CONFIG = {
    'host': 'your-database-host',
    'port': 5432,
    'user': 'your-username',
    'password': 'your-password',
    'database': 'your-database-name',
}

# SSH 隧道配置
SSH_CONFIG = {
    'ssh_host': 'your-ssh-host',
    'ssh_port': 22,
    'ssh_user': 'your-ssh-user',
    'ssh_key_path': '~/.ssh/id_rsa',  # SSH 密钥文件路径
    'ssh_password': None,  # 如果使用密码认证，设置密码
}

# 是否使用 SSH 隧道
USE_SSH_TUNNEL = True  # 或 False
```

## 使用方法

### 1. 测试数据库连接

```bash
python connect_manic_db.py test
```

### 2. 查询表结构

```bash
python connect_manic_db.py table txn
```

### 3. 列出所有表

```bash
python connect_manic_db.py tables
```

### 4. 在其他脚本中使用

```python
from connect_manic_db import db_manager

async def main():
    await db_manager.connect()
    
    # 执行查询
    results = await db_manager.execute_query("SELECT * FROM txn LIMIT 10;")
    
    # 执行 SQL 函数
    result = await db_manager.execute_function("get_winrate_by_multiplier_today")
    
    await db_manager.close()

asyncio.run(main())
```

## 执行 SQL 函数文件

如果需要执行 `dashboard_sql_functions.sql` 来创建/更新 SQL 函数，可以使用以下方式：

### 方法1: 使用 psql 命令行工具

```bash
# 通过 SSH 隧道
ssh -L 5432:your-db-host:5432 your-ssh-user@your-ssh-host

# 在另一个终端执行
psql -h localhost -p 5432 -U your-username -d your-database -f dashboard_sql_functions.sql
```

### 方法2: 使用 Python 脚本

可以创建一个执行 SQL 文件的脚本，参考 `execute_sql_functions.py` 的实现。

## 注意事项

1. **SSH 密钥**: 确保 SSH 密钥文件路径正确，且有执行权限
2. **网络连接**: 确保可以访问 SSH 跳板机和数据库
3. **数据库权限**: 确保数据库用户有足够的权限执行 SQL 函数
4. **连接池**: 默认连接池大小为 2-10，可根据需要调整

## 故障排查

### SSH 隧道连接失败

- 检查 SSH 密钥文件路径和权限
- 确认 SSH 跳板机地址和端口正确
- 检查网络连接

### 数据库连接失败

- 检查数据库配置信息（host, port, user, password, database）
- 确认数据库服务是否运行
- 检查防火墙规则

### 导入错误

- 确保已安装依赖: `pip install -r requirements.txt`
- 检查 Python 版本（需要 Python 3.7+）
