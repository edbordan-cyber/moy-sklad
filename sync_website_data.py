#!/usr/bin/env python3
"""
Скрипт синхронизации данных сайта podbor-downpipe.pages.dev с локальной БД приложения.
Использует уже извлеченные данные из data_raw.js (data_parsed.json).
"""

import sqlite3
import json
import re
import os
import subprocess

DB_PATH = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/moy_sklad.db"
PARSED_DATA_FILE = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/data_parsed.json"
RAW_DATA_FILE = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/data_raw.js"


def load_parsed_data():
    """Загрузка уже распарсенных данных"""
    if os.path.exists(PARSED_DATA_FILE):
        with open(PARSED_DATA_FILE, 'r', encoding='utf-8') as f:
            data = json.load(f)
        print("✅ Данные загружены из data_parsed.json")
        return data
    
    # Пытаемся извлечь из raw файла
    if os.path.exists(RAW_DATA_FILE):
        print("Попытка извлечь данные из data_raw.js...")
        with open(RAW_DATA_FILE, 'r', encoding='utf-8') as f:
            text = f.read()
        
        dstart = text.find('const DATA=')
        if dstart != -1:
            json_part = text[dstart + len('const DATA='):]
            
            idx = 0
            depth = 0
            in_string = False
            escape = False
            end_idx = -1
            
            while idx < len(json_part):
                c = json_part[idx]
                if escape:
                    escape = False
                    idx += 1
                    continue
                if c == '\\' and not in_string:
                    escape = True
                    idx += 1
                    continue
                if c == '"' and not escape:
                    in_string = not in_string
                    idx += 1
                    continue
                if not in_string:
                    if c == '{':
                        depth += 1
                    elif c == '}':
                        depth -= 1
                        if depth == 0:
                            end_idx = idx + 1
                            break
                idx += 1
            
            if end_idx > 0:
                json_str = json_part[:end_idx]
                json_str = re.sub(r',\s*}', '}', json_str)
                try:
                    data = json.loads(json_str)
                    with open(PARSED_DATA_FILE, 'w', encoding='utf-8') as f:
                        json.dump(data, f, ensure_ascii=False, indent=2)
                    print("✅ Данные извлечены из data_raw.js и сохранены")
                    return data
                except json.JSONDecodeError as e:
                    print(f"❌ Ошибка парсинга: {e}")
    
    print("❌ Данные не найдены")
    return None


def inspect_local_db():
    """Инспектирует локальную SQLite базу"""
    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()

    cur.execute("SELECT name FROM sqlite_master WHERE type='table'")
    tables = [r[0] for r in cur.fetchall()]

    counts = {}
    for table in tables:
        try:
            cur.execute(f"SELECT COUNT(*) FROM {table}")
            counts[table] = cur.fetchone()[0]
        except Exception:
            counts[table] = 0

    # Product categories детали
    cat_details = {'total': 0, 'makes': {}, 'levels': {}}
    try:
        cur.execute("SELECT id, name, make, model, parent_id, level, icon FROM product_categories")
        cat_rows = cur.fetchall()
        cat_details['total'] = len(cat_rows)

        for row in cat_rows:
            make = row[2]  # make column
            if make:
                cat_details['makes'][make] = cat_details['makes'].get(make, 0) + 1
            level = row[5]  # level column
            cat_details['levels'][level] = cat_details['levels'].get(level, 0) + 1
    except Exception as e:
        cat_details['error'] = str(e)

    # Products детали
    prod_details = {'total': 0, 'in_stock': 0, 'low_stock': 0, 'by_category': {}}
    try:
        cur.execute(
            "SELECT id, name, article, sale_price, category_id, stock, min_stock, compat_category_ids FROM products"
        )
        prod_rows = cur.fetchall()
        prod_details['total'] = len(prod_rows)

        in_stock = 0
        low_stock = 0
        cats = {}
        for row in prod_rows:
            cat_id = row[4]  # category_id
            if cat_id:
                cats[cat_id] = cats.get(cat_id, 0) + 1
            if row[5] and row[5] > 0:
                in_stock += 1
            if row[5] and row[6] and row[5] < row[6]:
                low_stock += 1
        prod_details['in_stock'] = in_stock
        prod_details['low_stock'] = low_stock
        prod_details['by_category'] = cats
    except Exception as e:
        prod_details['error'] = str(e)

    conn.close()
    return {
        'tables': tables,
        'counts': counts,
        'categories': cat_details,
        'products': prod_details
    }


def extract_website_brands(data):
    """Извлекает бренды из данных сайта"""
    brands = []
    for brand_entry in data.get('brands', []):
        brand_name = brand_entry.get('name', '')
        models = brand_entry.get('models', [])
        brands.append({
            'name': brand_name,
            'models': models
        })
    return brands


def count_website_products(data):
    """Считает все продукты (пипы) на сайте"""
    count = 0

    def count_recursive(brands):
        nonlocal count
        for brand_entry in brands:
            models = brand_entry.get('models', [])
            for model_entry in models:
                engines = model_entry.get('engines', [])
                for engine_entry in engines:
                    drives = engine_entry.get('drives', {})
                    for drive_key, drives_list in drives.items():
                        for drive in drives_list:
                            if drive and isinstance(drive, dict):
                                count += 1

    count_recursive(data.get('brands', []))

    # Обрабатываем Dodge Challenger cards
    for brand_entry in data.get('brands', []):
        if brand_entry.get('name') == 'Dodge Challenger':
            cards = brand_entry.get('cards', [])
            count += len(cards)

    # Обрабатываем EGR cards
    for brand_entry in data.get('brands', []):
        if brand_entry.get('name') == 'EGR':
            cards = brand_entry.get('cards', [])
            count += len(cards)

    return count


def count_products_by_make_model(data):
    """Считает продукты сгруппированные по марке/модель"""
    products_by_make_model = {}

    for brand_entry in data.get('brands', []):
        brand_name = brand_entry.get('name', '')
        models = brand_entry.get('models', [])
        for model_entry in models:
            model_name = model_entry.get('name', '')
            key = f"{brand_name} - {model_name}"
            if key not in products_by_make_model:
                products_by_make_model[key] = 0

            engines = model_entry.get('engines', [])
            for engine_entry in engines:
                drives = engine_entry.get('drives', {})
                for drive_key, drives_list in drives.items():
                    for drive in drives_list:
                        if drive and isinstance(drive, dict):
                            products_by_make_model[key] += 1

    # Dodge Challenger cards
    for brand_entry in data.get('brands', []):
        if brand_entry.get('name') == 'Dodge Challenger':
            for card in brand_entry.get('cards', []):
                title = card.get('title', 'Unknown')
                products_by_make_model['Dodge Challenger - ' + title] = \
                    products_by_make_model.get('Dodge Challenger - ' + title, 0) + 1

    # EGR cards
    for brand_entry in data.get('brands', []):
        if brand_entry.get('name') == 'EGR':
            for card in brand_entry.get('cards', []):
                title = card.get('title', 'Unknown')
                products_by_make_model['EGR - ' + title] = \
                    products_by_make_model.get('EGR - ' + title, 0) + 1

    return products_by_make_model


def main():
    print("=== Синхронизация данных сайта с приложением ===\n")

    # 1. Загружаем данные с сайта
    print("1. Загрузка данных с сайта...")
    data = load_parsed_data()
    if data is None:
        print("❌ Не удалось загрузить данные. Выход.")
        return

    # 2. Инспектируем локальную БД
    print("\n2. Инспекция локальной базы данных...")
    db_info = inspect_local_db()
    print(f"   Таблиц: {len(db_info['tables'])}")
    print(f"   product_categories: {db_info['categories']['total']}")
    print(f"   products: {db_info['products']['total']}")
    print(f"   Makes в БД: {sorted(db_info['categories']['makes'].keys())}")
    print(f"   in_stock: {db_info['products']['in_stock']}")
    print(f"   low_stock: {db_info['products']['low_stock']}")

    # 3. Анализ makes
    print("\n3. Анализ брендов (makes)...")
    website_brands = extract_website_brands(data)
    website_makes = set(b['name'] for b in website_brands)
    local_makes = set(db_info['categories']['makes'].keys()) if db_info['categories']['makes'] else set()

    print(f"   Makes на сайте: {sorted(website_makes)}")
    print(f"   Makes в локальной БД: {sorted(local_makes)}")

    missing_in_db = website_makes - local_makes
    extra_in_db = local_makes - website_makes

    if missing_in_db:
        print(f"   ❌ Makes на сайте, которых нет в БД: {sorted(missing_in_db)}")
    else:
        print("   ✅ Все makes с сайта есть в БД")

    if extra_in_db:
        print(f"   ⚠️ Makes в БД, которых нет на сайте: {sorted(extra_in_db)}")
    else:
        print("   ✅ В БД нет лишних makes")

    # 4. Подсчет продуктов
    print("\n4. Подсчет продуктов (пипов)...")
    website_product_count = count_website_products(data)
    local_product_count = db_info['products']['total']

    print(f"   Продуктов на сайте: {website_product_count}")
    print(f"   Продуктов в БД: {local_product_count}")
    print(f"   Разница: {website_product_count - local_product_count} (сайт - БД)")

    # 5. Детальный разбор по маркам
    print("\n5. Детальный разбор по маркам и моделям...")
    products_by_make_model = count_products_by_make_model(data)

    print("   Продукты по маркам/моделям (всего позиций вчера):")
    sorted_items = sorted(products_by_make_model.items(), key=lambda x: x[1], reverse=True)
    for k, v in sorted_items:
        print(f"     {k}: {v} шт.")

    # 6. Итоговый отчет
    report = {
        'website_makes': sorted(website_makes),
        'local_makes': sorted(local_makes),
        'missing_in_db': sorted(missing_in_db),
        'extra_in_db': sorted(extra_in_db),
        'website_product_count': website_product_count,
        'local_product_count': local_product_count,
        'product_difference': website_product_count - local_product_count,
        'brands_detail': [
            {'name': b['name'], 'model_count': len(b['models'])}
            for b in website_brands
        ]
    }

    report_path = '/data/user/0/ai.antigem/files/home/projects/moy_sklad/sync_report.json'
    with open(report_path, 'w', encoding='utf-8') as f:
        json.dump(report, f, ensure_ascii=False, indent=2)

    print(f"\n✅ Отчет сохранен: {report_path}\n")
    print("=== Готово ===")


if __name__ == '__main__':
    main()