#!/usr/bin/env python3
"""
Верификационный скрипт сверки данных сайта с локальной БД приложения.
"""

import sqlite3
import json
import os
import re

DB_PATH = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/moy_sklad.db"
PARSED_DATA_FILE = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/data_parsed.json"


def load_parsed_data():
    if os.path.exists(PARSED_DATA_FILE):
        with open(PARSED_DATA_FILE, 'r', encoding='utf-8') as f:
            return json.load(f)
    RAW_FILE = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/data_raw.js"
    if os.path.exists(RAW_FILE):
        with open(RAW_FILE, 'r', encoding='utf-8') as f:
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
                    return json.loads(json_str)
                except:
                    pass
    return None


def inspect_local_db():
    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()
    
    # Product categories: id, name, make, model, parent_id, level, icon
    cur.execute("SELECT id, name, make, model, parent_id, level, icon FROM product_categories")
    categories_rows = cur.fetchall()
    
    # Build data structures
    # cat_makes: dict name -> make value
    # cat_models_by_make: make -> set of models
    cat_makes = {}  # category_name -> make
    cat_models_by_make = {}  # make -> set of model names
    
    for row in categories_rows:
        cat_id, cat_name, make, model, parent_id, level, icon = row
        if make:
            cat_makes[cat_name] = make
            if make not in cat_models_by_make:
                cat_models_by_make[make] = set()
            if model:
                cat_models_by_make[make].add(model)
    
    # Products: id, name, article, category_id
    cur.execute("SELECT id, name, article, category_id FROM products")
    products_rows = cur.fetchall()
    
    # Product by title
    product_by_title = {}
    for row in products_rows:
        prod_id, prod_name, article, cat_id = row
        product_by_title[prod_name] = {
            'id': prod_id,
            'article': article,
            'category_id': cat_id
        }
    
    conn.close()
    return {
        'categories_rows': categories_rows,
        'cat_makes': cat_makes,
        'cat_models_by_make': cat_models_by_make,
        'product_by_title': product_by_title
    }


def verify_against_website(data, db_info):
    """Сравнивает данные сайта с БД и возвращает статистику различий"""
    
    issues = {
        'missing_makes': [],
        'extra_makes': [],
        'missing_models': [],
        'extra_models': [],
        'missing_products': [],
        'extra_products': [],
        'category_issues': []
    }
    
    # 1. Проверяем makes (бренды) из категорий
    website_brands = data.get('brands', [])
    website_makes = set(b['name'] for b in website_brands)
    
    # Makes from categories (by name lookup)
    db_category_makes = set(db_info['cat_makes'].values())
    
    issues['missing_makes'] = website_makes - db_category_makes
    issues['extra_makes'] = db_category_makes - website_makes
    
    # 2. Проверяем модели для каждого make
    website_models_by_make = {}
    for brand in website_brands:
        bname = brand.get('name', '')
        for model_entry in brand.get('models', []):
            mname = model_entry.get('name', '')
            if bname not in website_models_by_make:
                website_models_by_make[bname] = set()
            website_models_by_make[bname].add(mname)
    
    db_models_by_make = db_info['cat_models_by_make']
    
    for make in website_makes:
        ws_models = website_models_by_make.get(make, set())
        ds_models = db_models_by_make.get(make, set())
        
        missing = ws_models - ds_models
        extra = ds_models - ws_models
        
        for m in missing:
            issues['missing_models'].append((make, m))
        for m in extra:
            issues['extra_models'].append((make, m))
    
    # 3. Проверяем продукты (пипы)
    website_products_by_key = {}
    
    def collect_website_products(brands):
        for brand_entry in brands:
            bname = brand_entry.get('name', '')
            
            models = brand_entry.get('models', [])
            for model_entry in models:
                mname = model_entry.get('name', '')
                engines = model_entry.get('engines', [])
                
                for engine_entry in engines:
                    drives = engine_entry.get('drives', {})
                    for drive_key, drives_list in drives.items():
                        for drive in drives_list:
                            if drive and isinstance(drive, dict):
                                title = drive.get('title', '')
                                engine_name = engine_entry.get('name', '')
                                key = f"{bname} - {mname} - {engine_name} - {drive_key}"
                                if title:
                                    website_products_by_key.setdefault(key, 0)
                                    website_products_by_key[key] += 1
            
            # Dodge Challenger cards
            if bname == 'Dodge Challenger':
                for card in brand_entry.get('cards', []):
                    ctitle = card.get('title', '')
                    if ctitle:
                        key = f"DODGE_CHALL - {ctitle}"
                        website_products_by_key.setdefault(key, 0)
                        website_products_by_key[key] += 1
            
            # EGR cards
            if bname == 'EGR':
                for card in brand_entry.get('cards', []):
                    ctitle = card.get('title', '')
                    if ctitle:
                        key = f"EGR_CARDS - {ctitle}"
                        website_products_by_key.setdefault(key, 0)
                        website_products_by_key[key] += 1
    
    collect_website_products(website_brands)
    
    # Продукты из БД по ключу
    db_product_keys = set(website_products_by_key.keys())  # Для сравнения используем те же ключи
    db_product_titles = set(db_info['product_by_title'].keys())
    website_product_titles = set(website_products_by_key.keys())
    
    # Missing products: titles on site but not in DB
    missing_keys = website_product_titles - db_product_titles
    extra_keys = db_product_titles - website_product_titles
    
    for key in missing_keys:
        issues['missing_products'].append((key, website_products_by_key[key]))
    for key in extra_keys:
        issues['extra_products'].append((key, 1))  # Just count
    
    # 4. Проверка категорий на presence of make+model combos
    for make in website_makes:
        ws_models = website_models_by_make.get(make, set())
        if make not in db_info['cat_makes'].values() and make not in [c[2] for c in db_info['categories_rows']]:
            issues['category_issues'].append(f"Make '{make}' completely missing in categories")
        else:
            for model in ws_models:
                # Есть ли категория с таким make и model
                found = False
                for cat in db_info['categories_rows']:
                    cat_name, cat_make, cat_model = cat[1], cat[2], cat[3]
                    if cat_make == make and cat_model == model:
                        found = True
                        break
                if not found:
                    issues['category_issues'].append(f"Category missing: make='{make}', model='{model}'")
    
    return issues


def print_report(issues):
    """Выводит красивый отчет о различиях"""
    print("=" * 70)
    print("ВЕРИФИКАЦИЯ ДАННЫХ: САЙТ <-> ПРИЛОЖЕНИЕ")
    print("=" * 70)
    print()
    
    all_zero = True
    
    # Makes
    print("1. MARKES (Бренды):")
    if issues['missing_makes']:
        print(f"   ❌ Не в БД: {sorted(issues['missing_makes'])}")
        all_zero = False
    else:
        print("   ✅ Все makes с сайта есть в БД (по категориям)")
    if issues['extra_makes']:
        print(f"   ⚠️ Лишние в БД: {sorted(issues['extra_makes'])}")
        all_zero = False
    print()
    
    # Models
    print("2. МОДЕЛИ:")
    if issues['missing_models']:
        print(f"   ❌ Недополученные модели ({len(issues['missing_models'])}):")
        for make, model in issues['missing_models'][:20]:
            print(f"      - {make} - {model}")
        all_zero = False
    else:
        print("   ✅ Все модели с сайта есть в БД")
    if issues['extra_models']:
        print(f"   ⚠️ Лишние модели в БД ({len(issues['extra_models'])}):")
        for make, model in issues['extra_models'][:20]:
            print(f"      - {make} - {model}")
        all_zero = False
    print()
    
    # Products
    print("3. ПРОДУКТЫ (Пайпы/Изделия):")
    if issues['missing_products']:
        print(f"   ❌ Недополученные продукты ({len(issues['missing_products'])}):")
        for key, count in issues['missing_products'][:15]:
            print(f"      - {key}")
        all_zero = False
    else:
        print("   ✅ Все продукты с сайта есть в БД")
    if issues['extra_products']:
        print(f"   ⚠️ Лишние продукты в БД ({len(issues['extra_products'])}):")
        for key, count in issues['extra_products'][:15]:
            print(f"      - {key}")
        all_zero = False
    print()
    
    # Categories
    print("4. КАТЕГОРИИ:")
    if issues['category_issues']:
        print(f"   ❌ Проблемы с категориями ({len(issues['category_issues'])}):")
        for issue in issues['category_issues'][:15]:
            print(f"      - {issue}")
        all_zero = False
    else:
        print("   ✅ Категории в порядке")
    print()
    
    # Итог
    print("=" * 70)
    if all_zero:
        print("🎉 РЕЗУЛЬТАТ: Расхождений 0! Все данные синхронизированы.")
        print("   Можно переходить к сборке APK.")
    else:
        diff_count = sum(1 for v in [issues['missing_makes'], issues['extra_makes'], 
                                        issues['missing_models'], issues['extra_models'],
                                        issues['missing_products'], issues['extra_products'],
                                        issues['category_issues']] if v)
        print(f"⚠️ Есть {diff_count} категорий с проблемами")
        print("   Исправьте ошибки перед сборкой.")
    print("=" * 70)


def main():
    print("=== Верификация данных: сайт vs база приложения ===\n")
    
    data = load_parsed_data()
    if data is None:
        print("❌ Не удалось загрузить данные с сайта")
        return
    
    db_info = inspect_local_db()
    
    issues = verify_against_website(data, db_info)
    
    print_report(issues)
    
    # Возвращаем True если нет проблем (all_zero)
    return not all([issues['missing_makes'], issues['extra_makes'], 
                    issues['missing_models'], issues['extra_models'],
                    issues['missing_products'], issues['extra_products'],
                    issues['category_issues']])


if __name__ == '__main__':
    main()