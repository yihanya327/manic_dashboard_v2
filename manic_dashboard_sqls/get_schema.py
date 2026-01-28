"""
获取数据库完整 Schema 信息
"""
import asyncio
import json
from connect_manic_db import db_manager


async def get_full_schema():
    """获取完整的数据库 schema"""
    try:
        await db_manager.connect()
        
        # 获取所有表
        tables_query = """
            SELECT table_schema, table_name
            FROM information_schema.tables
            WHERE table_schema NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
            ORDER BY table_schema, table_name;
        """
        tables = await db_manager.execute_query(tables_query)
        
        # 获取数据库名称
        db_name_query = "SELECT current_database();"
        db_name_result = await db_manager.execute_query(db_name_query)
        db_name = db_name_result[0]['current_database'] if db_name_result else 'unknown'
        
        schema_info = {
            'database': db_name,
            'tables': []
        }
        
        print(f"\n{'='*80}")
        print(f"数据库 Schema 信息")
        print(f"{'='*80}\n")
        print(f"数据库: {schema_info['database']}")
        print(f"表数量: {len(tables)}\n")
        
        for table_info in tables:
            schema = table_info['table_schema']
            table_name = table_info['table_name']
            full_table_name = f"{schema}.{table_name}"
            
            print(f"\n{'='*80}")
            print(f"表: {full_table_name}")
            print(f"{'='*80}")
            
            # 获取列信息
            columns_query = """
                SELECT 
                    column_name,
                    data_type,
                    character_maximum_length,
                    is_nullable,
                    column_default,
                    numeric_precision,
                    numeric_scale,
                    ordinal_position
                FROM information_schema.columns
                WHERE table_schema = $1 AND table_name = $2
                ORDER BY ordinal_position;
            """
            columns = await db_manager.execute_query(columns_query, schema, table_name)
            
            table_data = {
                'schema': schema,
                'table_name': table_name,
                'full_name': full_table_name,
                'columns': [],
                'indexes': [],
                'row_count': 0
            }
            
            if columns:
                print(f"\n列信息 ({len(columns)} 列):")
                print("-" * 80)
                print(f"{'序号':<6} {'列名':<35} {'类型':<30} {'可空':<8} {'默认值'}")
                print("-" * 80)
                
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
                    
                    is_nullable = "YES" if col['is_nullable'] == 'YES' else "NO"
                    default = str(col['column_default']) if col['column_default'] else None
                    
                    print(f"{col['ordinal_position']:<6} {col_name:<35} {data_type:<30} {is_nullable:<8} {default or '-'}")
                    
                    table_data['columns'].append({
                        'name': col_name,
                        'type': data_type,
                        'nullable': col['is_nullable'] == 'YES',
                        'default': default,
                        'position': col['ordinal_position']
                    })
            
            # 获取索引信息
            indexes_query = """
                SELECT 
                    i.indexname,
                    i.indexdef,
                    a.attname as column_name
                FROM pg_indexes i
                LEFT JOIN pg_index idx ON idx.indexrelid = (
                    SELECT oid FROM pg_class WHERE relname = i.indexname
                )
                LEFT JOIN pg_attribute a ON a.attrelid = idx.indrelid AND a.attnum = ANY(idx.indkey)
                WHERE i.schemaname = $1 AND i.tablename = $2
                ORDER BY i.indexname;
            """
            indexes = await db_manager.execute_query(indexes_query, schema, table_name)
            
            if indexes:
                print(f"\n索引信息 ({len(indexes)} 个):")
                print("-" * 80)
                seen_indexes = set()
                for idx in indexes:
                    idx_name = idx['indexname']
                    if idx_name not in seen_indexes:
                        seen_indexes.add(idx_name)
                        idx_def = idx['indexdef']
                        print(f"  • {idx_name}")
                        if len(idx_def) > 100:
                            idx_def = idx_def[:97] + "..."
                        print(f"    {idx_def}")
                        
                        table_data['indexes'].append({
                            'name': idx_name,
                            'definition': idx['indexdef']
                        })
            
            # 获取行数
            try:
                count_query = f'SELECT COUNT(*) as count FROM "{schema}"."{table_name}";'
                count_result = await db_manager.execute_query(count_query)
                row_count = count_result[0]['count'] if count_result else 0
                table_data['row_count'] = row_count
                print(f"\n📊 行数: {row_count:,}")
            except Exception as e:
                print(f"\n⚠️  无法查询行数: {str(e)}")
            
            # 获取主键信息
            primary_key_query = """
                SELECT
                    a.attname as column_name
                FROM pg_index i
                JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey)
                WHERE i.indrelid = (
                    SELECT oid FROM pg_class WHERE relname = $2
                    AND relnamespace = (SELECT oid FROM pg_namespace WHERE nspname = $1)
                )
                AND i.indisprimary = true;
            """
            try:
                pk_columns = await db_manager.execute_query(primary_key_query, schema, table_name)
                if pk_columns:
                    pk_names = [col['column_name'] for col in pk_columns]
                    table_data['primary_key'] = pk_names
                    print(f"\n🔑 主键: {', '.join(pk_names)}")
            except Exception as e:
                pass
            
            # 获取外键信息
            foreign_key_query = """
                SELECT
                    tc.constraint_name,
                    kcu.column_name,
                    ccu.table_schema AS foreign_table_schema,
                    ccu.table_name AS foreign_table_name,
                    ccu.column_name AS foreign_column_name
                FROM information_schema.table_constraints AS tc
                JOIN information_schema.key_column_usage AS kcu
                    ON tc.constraint_name = kcu.constraint_name
                    AND tc.table_schema = kcu.table_schema
                JOIN information_schema.constraint_column_usage AS ccu
                    ON ccu.constraint_name = tc.constraint_name
                    AND ccu.table_schema = tc.table_schema
                WHERE tc.constraint_type = 'FOREIGN KEY'
                    AND tc.table_schema = $1
                    AND tc.table_name = $2;
            """
            try:
                fk_constraints = await db_manager.execute_query(foreign_key_query, schema, table_name)
                if fk_constraints:
                    print(f"\n🔗 外键约束:")
                    table_data['foreign_keys'] = []
                    for fk in fk_constraints:
                        fk_info = {
                            'constraint_name': fk['constraint_name'],
                            'column': fk['column_name'],
                            'references': f"{fk['foreign_table_schema']}.{fk['foreign_table_name']}({fk['foreign_column_name']})"
                        }
                        table_data['foreign_keys'].append(fk_info)
                        print(f"  • {fk['column_name']} -> {fk_info['references']}")
            except Exception as e:
                pass
            
            schema_info['tables'].append(table_data)
        
        # 获取所有函数
        functions_query = """
            SELECT 
                routine_schema,
                routine_name,
                routine_type,
                data_type as return_type
            FROM information_schema.routines
            WHERE routine_schema NOT IN ('pg_catalog', 'information_schema')
            ORDER BY routine_schema, routine_name;
        """
        functions = await db_manager.execute_query(functions_query)
        
        if functions:
            print(f"\n\n{'='*80}")
            print(f"数据库函数 ({len(functions)} 个)")
            print(f"{'='*80}\n")
            schema_info['functions'] = []
            
            for func in functions:
                func_info = {
                    'schema': func['routine_schema'],
                    'name': func['routine_name'],
                    'type': func['routine_type'],
                    'return_type': func['return_type']
                }
                schema_info['functions'].append(func_info)
                print(f"  • {func['routine_schema']}.{func['routine_name']}() -> {func['return_type']} ({func['routine_type']})")
        
        # 获取所有视图
        views_query = """
            SELECT 
                table_schema,
                table_name as view_name
            FROM information_schema.views
            WHERE table_schema NOT IN ('pg_catalog', 'information_schema')
            ORDER BY table_schema, table_name;
        """
        views = await db_manager.execute_query(views_query)
        
        if views:
            print(f"\n\n{'='*80}")
            print(f"数据库视图 ({len(views)} 个)")
            print(f"{'='*80}\n")
            schema_info['views'] = []
            
            for view in views:
                view_info = {
                    'schema': view['table_schema'],
                    'name': view['view_name']
                }
                schema_info['views'].append(view_info)
                print(f"  • {view['table_schema']}.{view['view_name']}")
        
        # 保存到 JSON 文件
        import datetime
        timestamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        output_file = f"schema_{timestamp}.json"
        
        with open(output_file, 'w', encoding='utf-8') as f:
            json.dump(schema_info, f, indent=2, ensure_ascii=False, default=str)
        
        print(f"\n\n{'='*80}")
        print(f"Schema 信息已保存到: {output_file}")
        print(f"{'='*80}\n")
        
        return schema_info
        
    except Exception as e:
        print(f"获取 Schema 失败: {str(e)}")
        import traceback
        traceback.print_exc()
        return None
    finally:
        await db_manager.close()


if __name__ == '__main__':
    asyncio.run(get_full_schema())
