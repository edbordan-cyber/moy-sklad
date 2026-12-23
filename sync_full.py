#!/usr/bin/env python3
"""
Полная синхронизация данных сайта с локальной БД приложения.
Удаляет все старые данные и перезаполняет БД данными с сайта.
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


def sync_database():
    """Полная синхронизация БД со сайтом"""
    data = load_parsed_data()
    if data is None:
        print("❌ Не удалось загрузить данные с сайта")
        return False

    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()
    
    print("🔄 Начинается полная синхронизация БД со сайтом...\n")
    
    # 1. Удаляем все старые данные (в правильном порядке из-за FK)
    print("1. Очистка старых данных...")
    cur.execute("DELETE FROM product_category_links")
    cur.execute("DELETE FROM photos")
    cur.execute("DELETE FROM components")
    cur.execute("DELETE FROM work_items")
    cur.execute("DELETE FROM product_links")
    cur.execute("DELETE FROM production_consumption")
    cur.execute("DELETE FROM production_records")
    cur.execute("DELETE FROM order_items")
    cur.execute("DELETE FROM materials")
    cur.execute("DELETE FROM material_folder_links")
    cur.execute("DELETE FROM product_category_links")
    cur.execute("DELETE FROM products")
    cur.execute("DELETE FROM product_categories")
    cur.execute("DELETE FROM app_settings")
    conn.commit()
    print("   ✅ Старые данные удалены")
    
    # 2. Добавляем категории (product_categories)
    print("2. Добавление категорий...")
    brands = data.get('brands', [])
    
    category_ids = {}  # (make, model, name) -> category_id
    
    for brand_entry in brands:
        brand_name = brand_entry.get('name', '')
        models = brand_entry.get('models', [])
        
        # Корневая категория для бренда
        brand_cat_id = f"brand_{brand_name.lower().replace(' ', '_').replace('-', '_')}"
        # Проверяем уникальность
        cur.execute("SELECT id FROM product_categories WHERE id = ?", (brand_cat_id,))
        if not cur.fetchone():
            cur.execute(
                "INSERT INTO product_categories (id, name, parent_id, level, make, model, icon, created_at) VALUES (?, ?, ?, 0, ?, NULL, 'car', datetime('now'))",
                (brand_cat_id, brand_name, None, 0, brand_name)
            )
            category_ids[('brand', brand_name, brand_name)] = brand_cat_id
        else:
            category_ids[('brand', brand_name, brand_name)] = brand_cat_id
        
        # Модели как подкатегории
        for model_entry in models:
            model_name = model_entry.get('name', '')
            model_cat_id = f"brand_{brand_name.lower().replace(' ', '_')}_model_{model_name.lower().replace(' ', '_').replace('-', '_')[:20]}"
            
            cur.execute("SELECT id FROM product_categories WHERE id = ?", (model_cat_id,))
            if not cur.fetchone():
                cur.execute(
                    "INSERT INTO product_categories (id, name, parent_id, level, make, model, icon, created_at) VALUES (?, ?, ?, 1, ?, ?, 'directions_car', datetime('now'))",
                    (model_cat_id, brand_name, model_name, None, 1, model_name)
                )
                category_ids[('model', brand_name, model_name)] = model_cat_id
            else:
                category_ids[('model', brand_name, model_name)] = model_cat_id
    
    conn.commit()
    print(f"   ✅ Добавлено категорий: {cur.execute('SELECT COUNT(*) FROM product_categories').fetchone()[0]}")
    
    # 3. Добавляем продукты (пипы)
    print("3. Добавление продуктов (пипов)...")
    
    added = 0
    
    def add_products_from_brand(brand_entry, brand_name):
        nonlocal added
        
        # Обрабатываем обычные бренды с моделями/engines/drives
        models = brand_entry.get('models', [])
        for model_entry in models:
            model_name = model_entry.get('name', '')
            engines = model_entry.get('engines', [])
            
            for engine_entry in engines:
                engine_name = engine_entry.get('name', '')
                drives = engine_entry.get('drives', {})
                
                for drive_key, drives_list in drives.items():
                    for drive in drives_list:
                        if drive and isinstance(drive, dict):
                            title = drive.get('title', '')
                            num = drive.get('num')
                            retail = drive.get('retail', '')
                            wholesale = drive.get('wholesale', '')
                            salary = drive.get('salary', '')
                            client_info = drive.get('clientInfo', '')
                            notes = drive.get('notes', '')
                            nuances = drive.get('nuances', '')
                            photo = drive.get('photo', '')
                            tpl_photos = drive.get('tplPhotos', [])
                            on_tpl_photos = drive.get('onTplPhotos', [])
                            flange_text = drive.get('flangeText', '')
                            flange_photos = drive.get('flangePhotos', [])
                            kit_text = drive.get('kitText', '')
                            kit_photos = drive.get('kitPhotos', [])
                            assembly_text = drive.get('assemblyText', '')
                            assembly_photos = drive.get('assemblyPhotos', [])
                            no_tpl = drive.get('noTpl', False)
                            no_flange_photos = drive.get('noFlangePhotos', False)
                            no_on_tpl = drive.get('noOnTpl', False)
                            
                            # Определяем категорию: используем модель как ссылку
                            cat_id = category_ids.get(('model', brand_name, model_name))
                            if not cat_id:
                                cat_id = category_ids.get(('brand', brand_name, brand_name))
                            
                            # Артикул: используем num если есть, иначе генерируем
                            article = str(num) if num else f"DP_{brand_name}_{title[:30].replace(' ', '_')}"
                            
                            # Цены
                            retail_price = 0
                            wholesale_price = 0
                            try:
                                if retail and retail != '[ЗАПОЛНИТЬ]':
                                    retail_price = float(retail.replace(' ', '').replace(',', '.'))
                            except:
                                pass
                            try:
                                if wholesale and wholesale != '[ЗАПОЛНИТЬ]':
                                    wholesale_price = float(wholesale.replace(' ', '').replace(',', '.'))
                            except:
                                pass
                            
                            # Генерируем ID продукта
                            prod_id = f"prod_{brand_name.lower().replace(' ', '_')}_{model_name.lower().replace(' ', '_')}_{title[:30].replace(' ', '_').replace('-', '_')[:20]}"
                            
                            # Проверяем, не существует ли уже
                            cur.execute("SELECT id FROM products WHERE id = ?", (prod_id,))
                            if cur.fetchone():
                                # Добавим суффикс для уникальности
                                prod_id = f"{prod_id}_{added}"
                            
                            cur.execute(
                                """INSERT INTO products 
                                   (id, name, description, sale_price, created_at, updated_at, category_id, 
                                    article, regular_price, wholesale_price, compat_tags, stock, min_stock, 
                                    compat_category_ids, sortOrder) 
                                   VALUES (?, ?, ?, ?, datetime('now'), datetime('now'), ?, ?, ?, ?, '', 0, 0, '', 0)""",
                                (
                                    prod_id,
                                    title,
                                    '',  # description
                                    salary if salary else 0,  # sale_price используем salary
                                    cat_id,
                                    article,
                                    retail_price,
                                    wholesale_price
                                )
                            )
                            added += 1
        
        # Dodge Challenger cards
        if brand_entry.get('name') == 'Dodge Challenger':
            for card in brand_entry.get('cards', []):
                ctitle = card.get('title', 'Буксировочный крюк')
                num = card.get('num')
                retail = card.get('retail', '')
                wholesale = card.get('wholesale', '')
                salary = card.get('salary', '')
                client_info = card.get('clientInfo', '')
                notes = card.get('notes', '')
                nuances = card.get('nuances', '')
                photo = card.get('photo', '')
                tpl_photos = card.get('tplPhotos', [])
                on_tpl_photos = card.get('onTplPhotos', [])
                flange_text = card.get('flangeText', '')
                flange_photos = card.get('flangePhotos', [])
                kit_text = card.get('kitText', '')
                kit_photos = card.get('kitPhotos', [])
                assembly_text = card.get('assemblyText', '')
                assembly_photos = card.get('assemblyPhotos', [])
                no_tpl = card.get('noTpl', False)
                no_flange_photos = card.get('noFlangePhotos', False)
                no_on_tpl = card.get('noOnTpl', False)
                
                cat_id = category_ids.get(('model', 'Dodge Challenger', 'Буксировочный крюк'))
                if not cat_id:
                    cat_id = category_ids.get(('brand', 'Dodge Challenger', 'Dodge Challenger'))
                
                article = str(num) if num else "DP_DODGE_CHALL"
                
                retail_price = 0
                wholesale_price = 0
                try:
                    if retail and retail != '[ЗАПОЛНИТЬ]':
                        retail_price = float(retail.replace(' ', '').replace(',', '.'))
                except:
                    pass
                try:
                    if wholesale and wholesale != '[ЗАПОЛНИТЬ]':
                        wholesale_price = float(wholesale.replace(' ', '').replace(',', '.'))
                except:
                    pass
                
                prod_id = f"prod_dodge_chall_{ctitle[:30].replace(' ', '_')}"
                
                cur.execute(
                    """INSERT INTO products 
                       (id, name, description, sale_price, created_at, updated_at, category_id, 
                        article, regular_price, wholesale_price, compat_tags, stock, min_stock, 
                        compat_category_ids, sortOrder) 
                       VALUES (?, ?, ?, ?, datetime('now'), datetime('now'), ?, ?, ?, ?, '', 0, 0, '', 0)""",
                    (
                        prod_id,
                        ctitle,
                        '',
                        salary if salary else 0,
                        cat_id,
                        article,
                        retail_price,
                        wholesale_price
                    )
                )
                added += 1
        
        # EGR cards
        if brand_entry.get('name') == 'EGR':
            for card in brand_entry.get('cards', []):
                ctitle = card.get('title', 'Заглушка EGR')
                num = card.get('num')
                retail = card.get('retail', '')
                wholesale = card.get('wholesale', '')
                salary = card.get('salary', '')
                client_info = card.get('clientInfo', '')
                notes = card.get('notes', '')
                nuances = card.get('nuances', '')
                photo = card.get('photo', '')
                tpl_photos = card.get('tplPhotos', [])
                on_tpl_photos = card.get('onTplPhotos', [])
                flange_text = card.get('flangeText', '')
                flange_photos = card.get('flangePhotos', [])
                kit_text = card.get('kitText', '')
                kit_photos = card.get('kitPhotos', [])
                assembly_text = card.get('assemblyText', '')
                assembly_photos = card.get('assemblyPhotos', [])
                no_tpl = card.get('noTpl', False)
                no_flange_photos = card.get('noFlangePhotos', False)
                no_on_tpl = card.get('noOnTpl', False)
                
                cat_id = category_ids.get(('model', 'EGR', ctitle))
                if not cat_id:
                    cat_id = category_ids.get(('brand', 'EGR', 'EGR'))
                
                article = str(num) if num else "EGR_BLOCKER"
                
                retail_price = 0
                wholesale_price = 0
                try:
                    if retail and retail != '[ЗАПОЛНИТЬ]':
                        retail_price = float(retail.replace(' ', '').replace(',', '.'))
                except:
                    pass
                try:
                    if wholesale and wholesale != '[ЗАПОЛНИТЬ]':
                        wholesale_price = float(wholesale.replace(' ', '').replace(',', '.'))
                except:
                    pass
                
                prod_id = f"prod_egr_{ctitle[:30].replace(' ', '_')}"
                
                cur.execute(
                    """INSERT INTO products 
                       (id, name, description, sale_price, created_at, updated_at, category_id, 
                        article, regular_price, wholesale_price, compat_tags, stock, min_stock, 
                        compat_category_ids, sortOrder) 
                       VALUES (?, ?, ?, ?, datetime('now'), datetime('now'), ?, ?, ?, ?, '', 0, 0, '', 0)""",
                    (
                        prod_id,
                        ctitle,
                        '',
                        salary if salary else 0,
                        cat_id,
                        article,
                        retail_price,
                        wholesale_price
                    )
                )
                added += 1
    
    for brand_entry in brands:
        brand_name = brand_entry.get('name', '')
        add_products_from_brand(brand_entry, brand_name)
    
    conn.commit()
    
    print(f"   ✅ Добавлено продуктов: {added}")
    
    # 4. Итоговая проверка
    cur.execute("SELECT COUNT(*) FROM products")
    prod_count = cur.fetchone()[0]
    
    cur.execute("SELECT COUNT(*) FROM product_categories")
    cat_count = cur.fetchone()[0]
    
    conn.close()
    
    print(f"\n📊 Итоги синхронизации:")
    print(f"   Продуктов в БД: {prod_count}")
    print(f"   Категорий в БД: {cat_count}")
    print(f"   Цель: 458 шт. (со сайта)")
    
    if prod_count >= 458:
        print("   ✅ Цель достигнута! Синхронизация завершена.")
        return True
    else:
        print(f"   ⚠️ Недостаточно: {458 - prod_count} шт. не добавлено")
        return False


def main():
    success = sync_database()
    if success:
        print("\n🎉 Синхронизация успешно завершена!")
    else:
        print("\n⚠️ Синхронизация завершена с частичными потерями.")
    return success


if __name__ == '__main__':
    main()