"""
Manic 数据库连接脚本
支持 SSH 隧道和直接连接两种方式
"""
import asyncio
import asyncpg
import os
import subprocess
import time
from typing import Optional


# 数据库配置
DB_CONFIG = {
    'host': 'sonic-cluster-psql.cluster-cxdfzcrpecjt.us-west-2.rds.amazonaws.com',
    'port': 5432,
    'user': 'root',
    'password': 'dbpassword',
    'database': 'predict_market_prd_test',  # 数据库名称（包含 txn 和 position 表）

    #'database': 'predict_market_stg',  # 数据库名称（包含 txn 和 position 表）
}

# SSH 隧道配置
SSH_CONFIG = {
    'ssh_host': 'ec2-34-213-90-36.us-west-2.compute.amazonaws.com',
    'ssh_port': 22,
    'ssh_user': 'ec2-user',
    'ssh_key_path': '~/.ssh/id_rsa',  # 使用 SSH 密钥文件
    'ssh_password': None,  # 如果使用密码认证，设置密码
}

# 是否使用 SSH 隧道（默认 True，数据库需要通过 SSH 隧道访问）
USE_SSH_TUNNEL = True


class ManicDBConnection:
    """Manic 数据库连接管理器"""
    
    def __init__(self, use_ssh_tunnel: bool = USE_SSH_TUNNEL):
        self.use_ssh_tunnel = use_ssh_tunnel
        self.tunnel_process: Optional[subprocess.Popen] = None
        self.pool: Optional[asyncpg.Pool] = None
        self.local_port: Optional[int] = None
    
    async def create_ssh_tunnel(self):
        """创建 SSH 隧道（使用系统 ssh 命令）"""
        if not self.use_ssh_tunnel:
            return None
        
        try:
            import socket
            # 找一个可用的本地端口
            sock = socket.socket()
            sock.bind(('', 0))
            self.local_port = sock.getsockname()[1]
            sock.close()
            
            # 构建 ssh 命令
            ssh_key_path = os.path.expanduser(SSH_CONFIG['ssh_key_path']) if SSH_CONFIG['ssh_key_path'] else None
            ssh_cmd = [
                'ssh',
                '-N',  # 不执行远程命令
                '-L', f'{self.local_port}:{DB_CONFIG["host"]}:{DB_CONFIG["port"]}',  # 本地端口转发
                '-o', 'StrictHostKeyChecking=no',
                '-o', 'UserKnownHostsFile=/dev/null',
                '-o', 'LogLevel=ERROR',
            ]
            
            if ssh_key_path and os.path.exists(ssh_key_path):
                ssh_cmd.extend(['-i', ssh_key_path])
            
            ssh_cmd.append(f'{SSH_CONFIG["ssh_user"]}@{SSH_CONFIG["ssh_host"]}')
            
            # 启动 SSH 隧道进程
            self.tunnel_process = subprocess.Popen(
                ssh_cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE
            )
            
            # 等待隧道建立
            time.sleep(3)
            
            if self.tunnel_process.poll() is not None:
                # 进程已退出，说明连接失败
                stderr = self.tunnel_process.stderr.read().decode() if self.tunnel_process.stderr else ""
                raise Exception(f"SSH 隧道启动失败: {stderr}")
            
            print(f"SSH 隧道已建立，本地端口: {self.local_port}")
            # 额外等待以确保隧道完全就绪
            time.sleep(1)
            return self.tunnel_process
        except Exception as e:
            print(f"创建 SSH 隧道失败: {str(e)}")
            print("提示: 如果使用密钥文件，请在脚本中设置 SSH_CONFIG['ssh_key_path']")
            raise
    
    async def create_pool(self):
        """创建数据库连接池"""
        try:
            # 如果使用 SSH 隧道，连接到本地端口
            if self.use_ssh_tunnel and self.tunnel_process:
                db_host = '127.0.0.1'
                db_port = self.local_port
            else:
                db_host = DB_CONFIG['host']
                db_port = DB_CONFIG['port']
            
            self.pool = await asyncpg.create_pool(
                host=db_host,
                port=db_port,
                user=DB_CONFIG['user'],
                password=DB_CONFIG['password'],
                database=DB_CONFIG['database'],
                min_size=2,
                max_size=10
            )
            print(f"数据库连接池已创建 (host: {db_host}, port: {db_port})")
            return self.pool
        except Exception as e:
            print(f"创建数据库连接池失败: {str(e)}")
            raise
    
    async def connect(self):
        """建立连接（包括 SSH 隧道和数据库连接池）"""
        if self.use_ssh_tunnel:
            await self.create_ssh_tunnel()
        await self.create_pool()
    
    async def close(self):
        """关闭连接"""
        if self.pool:
            await self.pool.close()
            self.pool = None
            print("数据库连接池已关闭")
        
        if self.tunnel_process:
            self.tunnel_process.terminate()
            try:
                self.tunnel_process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.tunnel_process.kill()
            self.tunnel_process = None
            print("SSH 隧道已关闭")
    
    async def execute_query(self, query: str, *args):
        """执行查询"""
        if not self.pool:
            await self.connect()
        
        async with self.pool.acquire() as conn:
            return await conn.fetch(query, *args)
    
    async def execute_function(self, function_name: str, *args):
        """执行 SQL 函数"""
        if not self.pool:
            await self.connect()
        
        # 构建函数调用语句
        if args:
            placeholders = ', '.join([f'${i+1}' for i in range(len(args))])
            query = f"SELECT {function_name}({placeholders})"
        else:
            query = f"SELECT {function_name}()"
        
        async with self.pool.acquire() as conn:
            result = await conn.fetchrow(query, *args)
            return result[0] if result else None


# 全局数据库管理器实例
db_manager = ManicDBConnection(use_ssh_tunnel=USE_SSH_TUNNEL)


async def test_connection():
    """测试数据库连接"""
    try:
        await db_manager.connect()
        
        # 测试查询
        result = await db_manager.execute_query("SELECT version();")
        print(f"数据库版本: {result[0]['version']}")
        
        # 测试查询表是否存在
        tables = await db_manager.execute_query("""
            SELECT table_name 
            FROM information_schema.tables 
            WHERE table_schema = 'public' 
            LIMIT 5;
        """)
        print(f"\n数据库中的表（前5个）:")
        for table in tables:
            print(f"  - {table['table_name']}")
        
        # 测试执行函数（如果存在）
        try:
            max_payout = await db_manager.execute_function("max_theoretical_payout")
            print(f"\n最大理论赔付: {max_payout}")
        except Exception as e:
            print(f"\n注意: 无法执行 max_theoretical_payout 函数: {str(e)}")
            print("提示: 请先执行 manic.sql 创建函数和视图")
        
    except Exception as e:
        print(f"连接测试失败: {str(e)}")
    finally:
        await db_manager.close()


async def find_tables_by_name(pattern: str):
    """查找所有匹配表名的表"""
    try:
        await db_manager.connect()
        
        # 搜索所有包含该模式表名的表
        search_query = """
            SELECT table_schema, table_name
            FROM information_schema.tables
            WHERE table_name ILIKE $1
            ORDER BY table_schema, table_name;
        """
        tables = await db_manager.execute_query(search_query, f'%{pattern}%')
        
        if tables:
            print(f"\n找到 {len(tables)} 个匹配的表:")
            for table in tables:
                print(f"  - {table['table_schema']}.{table['table_name']}")
        else:
            print(f"\n未找到匹配 '{pattern}' 的表")
        
        return tables
    except Exception as e:
        print(f"搜索表失败: {str(e)}")
        return []
    finally:
        await db_manager.close()

async def list_all_tables():
    """列出所有表"""
    try:
        await db_manager.connect()
        
        # 列出所有表（包括 public schema）
        query = """
            SELECT table_schema, table_name
            FROM information_schema.tables
            WHERE table_schema NOT IN ('pg_catalog', 'information_schema')
               OR table_schema = 'public'
            ORDER BY table_schema, table_name;
        """
        tables = await db_manager.execute_query(query)
        
        if tables:
            print(f"\n数据库中的所有表 ({len(tables)} 个):")
            current_schema = None
            for table in tables:
                schema = table['table_schema']
                if schema != current_schema:
                    print(f"\n📁 Schema: {schema}")
                    current_schema = schema
                print(f"  - {table['table_name']}")
        
        return tables
    except Exception as e:
        print(f"列出表失败: {str(e)}")
        return []
    finally:
        await db_manager.close()

async def query_table_structure(table_name: str):
    """查询表的结构信息"""
    try:
        await db_manager.connect()
        
        # 首先查找表在哪个 schema（不区分大小写）
        schema_query = """
            SELECT table_schema, table_name
            FROM information_schema.tables
            WHERE LOWER(table_name) = LOWER($1)
            ORDER BY table_schema;
        """
        schemas = await db_manager.execute_query(schema_query, table_name)
        
        if not schemas:
            print(f"\n❌ 未找到表 '{table_name}'")
            return None
        
        print(f"\n{'='*60}")
        print(f"表: {table_name}")
        print(f"{'='*60}")
        
        for schema_info in schemas:
            schema = schema_info['table_schema']
            full_table_name = f"{schema}.{table_name}"
            
            print(f"\n📍 Schema: {schema}")
            print(f"完整表名: {full_table_name}")
            
            # 查询列信息
            columns_query = """
                SELECT 
                    column_name,
                    data_type,
                    character_maximum_length,
                    is_nullable,
                    column_default,
                    numeric_precision,
                    numeric_scale
                FROM information_schema.columns
                WHERE table_schema = $1 AND table_name = $2
                ORDER BY ordinal_position;
            """
            columns = await db_manager.execute_query(columns_query, schema, table_name)
            
            if columns:
                print(f"\n列信息 ({len(columns)} 列):")
                print("-" * 60)
                print(f"{'列名':<30} {'类型':<25} {'可空':<8} {'默认值'}")
                print("-" * 60)
                for col in columns:
                    col_name = col['column_name']
                    data_type = col['data_type']
                    
                    # 处理不同数据类型的显示
                    if col['character_maximum_length']:
                        data_type += f"({col['character_maximum_length']})"
                    elif col['numeric_precision']:
                        if col['numeric_scale']:
                            data_type += f"({col['numeric_precision']},{col['numeric_scale']})"
                        else:
                            data_type += f"({col['numeric_precision']})"
                    
                    is_nullable = "是" if col['is_nullable'] == 'YES' else "否"
                    default = str(col['column_default']) if col['column_default'] else "-"
                    if len(default) > 30:
                        default = default[:27] + "..."
                    
                    print(f"{col_name:<30} {data_type:<25} {is_nullable:<8} {default}")
            
            # 查询索引信息
            indexes_query = """
                SELECT 
                    i.indexname,
                    i.indexdef
                FROM pg_indexes i
                WHERE i.schemaname = $1 AND i.tablename = $2
                ORDER BY i.indexname;
            """
            indexes = await db_manager.execute_query(indexes_query, schema, table_name)
            
            if indexes:
                print(f"\n索引信息 ({len(indexes)} 个):")
                print("-" * 60)
                for idx in indexes:
                    print(f"  • {idx['indexname']}")
                    idx_def = idx['indexdef']
                    if len(idx_def) > 80:
                        idx_def = idx_def[:77] + "..."
                    print(f"    {idx_def}")
            
            # 查询行数
            try:
                count_query = f'SELECT COUNT(*) as count FROM "{schema}"."{table_name}";'
                count_result = await db_manager.execute_query(count_query)
                row_count = count_result[0]['count'] if count_result else 0
                print(f"\n📊 行数: {row_count:,}")
            except Exception as e:
                print(f"\n⚠️  无法查询行数: {str(e)}")
            
            # 查询前几条示例数据
            try:
                sample_query = f'SELECT * FROM "{schema}"."{table_name}" LIMIT 3;'
                sample_data = await db_manager.execute_query(sample_query)
                if sample_data:
                    print(f"\n示例数据 (前3条):")
                    print("-" * 60)
                    for i, row in enumerate(sample_data, 1):
                        print(f"\n记录 {i}:")
                        for key, value in row.items():
                            if value is None:
                                print(f"  {key}: NULL")
                            elif isinstance(value, (dict, list)):
                                print(f"  {key}: {str(value)[:100]}...")
                            else:
                                val_str = str(value)
                                if len(val_str) > 100:
                                    val_str = val_str[:97] + "..."
                                print(f"  {key}: {val_str}")
            except Exception as e:
                print(f"\n⚠️  无法查询示例数据: {str(e)}")
        
        return schemas
        
    except Exception as e:
        print(f"查询表结构失败: {str(e)}")
        import traceback
        traceback.print_exc()
        return None
    finally:
        await db_manager.close()


async def query_risk_indicators(sol_price: float = 0, btc_price: float = 0, eth_price: float = 0):
    """查询所有风险指标"""
    try:
        await db_manager.connect()
        
        result = await db_manager.execute_function(
            "get_all_risk_indicators",
            sol_price,
            btc_price,
            eth_price
        )
        
        if result:
            print("\n=== 风险指标 ===")
            print(f"平台总资金: {result['platform_total_funds']}")
            print(f"最大理论赔付: {result['max_theoretical_payout']}")
            print(f"实时预期赔付: {result['real_time_expected_payout']}")
            print(f"覆盖率: {result['coverage_ratio']}")
            print(f"紧急警报数量: {result['emergency_alert_count']}")
            print(f"多空比例: {result['long_short_ratio']}")
            print(f"价格集中度: {result['price_concentration']}")
            print(f"实时预期利润: {result['real_time_expected_profit']}")
            print(f"高风险持仓百分比: {result['high_risk_position_percentage']}%")
        
        return result
        
    except Exception as e:
        print(f"查询风险指标失败: {str(e)}")
        return None
    finally:
        await db_manager.close()


if __name__ == '__main__':
    import sys
    
    if len(sys.argv) > 1 and sys.argv[1] == 'test':
        # 测试连接
        asyncio.run(test_connection())
    elif len(sys.argv) > 1 and sys.argv[1] == 'risk':
        # 查询风险指标（可以传入价格参数）
        sol_price = float(sys.argv[2]) if len(sys.argv) > 2 else 0
        btc_price = float(sys.argv[3]) if len(sys.argv) > 3 else 0
        eth_price = float(sys.argv[4]) if len(sys.argv) > 4 else 0
        asyncio.run(query_risk_indicators(sol_price, btc_price, eth_price))
    elif len(sys.argv) > 1 and sys.argv[1] == 'table':
        # 查询表结构
        table_name = sys.argv[2] if len(sys.argv) > 2 else None
        if table_name:
            asyncio.run(query_table_structure(table_name))
        else:
            print("请指定表名: python connect_manic_db.py table <table_name>")
    elif len(sys.argv) > 1 and sys.argv[1] == 'tables':
        # 查询 txn 和 position 表
        print("正在搜索 txn 和 position 相关的表...")
        print("\n首先列出所有表:")
        asyncio.run(list_all_tables())
        
        print("\n" + "="*80)
        print("搜索 'txn' 相关的表:")
        print("="*80)
        asyncio.run(find_tables_by_name('txn'))
        
        print("\n" + "="*80)
        print("搜索 'position' 相关的表:")
        print("="*80)
        asyncio.run(find_tables_by_name('position'))
        
        print("\n" + "="*80)
        print("详细查询 txn 表:")
        print("="*80)
        asyncio.run(query_table_structure('txn'))
        
        print("\n" + "="*80)
        print("详细查询 position 表:")
        print("="*80)
        asyncio.run(query_table_structure('position'))
    else:
        print("使用方法:")
        print("  python connect_manic_db.py test          # 测试数据库连接")
        print("  python connect_manic_db.py risk         # 查询风险指标（使用默认价格0）")
        print("  python connect_manic_db.py risk <sol> <btc> <eth>  # 查询风险指标（指定价格）")
        print("  python connect_manic_db.py table <name>  # 查询指定表的结构")
        print("  python connect_manic_db.py tables       # 查询 txn 和 position 表")
        print("\n注意:")
        print("  1. 如果使用 SSH 密钥文件，请在脚本中设置 SSH_CONFIG['ssh_key_path']")
        print("  2. 如果使用 SSH 密码，请在脚本中设置 SSH_CONFIG['ssh_password']")
        print("  3. 如果可以直接访问数据库（无需 SSH），设置 USE_SSH_TUNNEL = False")
