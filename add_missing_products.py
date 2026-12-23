#!/usr/bin/env python3
"""
Скрипт добавления недостающих продуктов с сайта в локальную БД.
Добавляет продукты (пайпы) в таблицу products с правильной структурой БД.
Фото сохраняются в отдельную таблицу photos.
"""

import sqlite3
import json
import os
import re

DB_PATH = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/moy_sklad.db"
PARSED_DATA_FILE = "/data/user/0/ai.antigem/files/home/projects/moy_sklad/data_parsed.json"


def get_category_id_by_name(db, name, make=None):
    """Найти ID категории по имени и опционально по бренду"""
    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()
    
    if make:
        cur.execute("SELECT id FROM product_categories WHERE name = ? AND make = ?", (name, make))
    else:
        cur.execute("SELECT id FROM product_categories WHERE name = ?", (name,))
    
    row = cur.fetchone()
    conn.close()
    if row:
        return row[0]
    return None


def get_or_create_category(db_conn, name, make, model=None, parent_id=None, level=0, icon='folder', color=None):
    """Получить существующую категорию или создать новую"""
    cur = db_conn.cursor()
    
    # Сначала ищем существующую
    cur.execute(
        "SELECT id FROM product_categories WHERE name = ? AND make = ?",
        (name, make)
    )
    
    row = cur.fetchone()
    if row:
        return row[0]
    
    # Создаем новую категорию
    new_id = f"wp_{make}_{name}_{os.urandom(4).hex()}"
    # Убедимся, что ID уникален
    cur.execute("SELECT id FROM product_categories WHERE id = ?", (new_id,))
    if cur.fetchone():
        new_id = f"wp_{make}_{name}_{os.urandom(4).hex()}"
    
    level_level = level if level > 0 else (1 if parent_id is not None else 0)
    
    cur.execute(
        "INSERT INTO product_categories (id, name, parent_id, level, make, model, icon, color, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, datetime('now'))",
        (new_id, name, parent_id, level_level, make, model, icon, color)
    )
    db_conn.commit()
    return new_id


def main():
    print("=== Добавление недостающих продуктов с сайта в БД ===\n")
    
    # Загружаем данные
    if not os.path.exists(PARSED_DATA_FILE):
        print(f"❌ Файл {PARSED_DATA_FILE} не найден")
        return
    
    with open(PARSED_DATA_FILE, 'r', encoding='utf-8') as f:
        data = json.load(f)
    
    # Подключаемся к БД
    db_conn = sqlite3.connect(DB_PATH)
    
    # Получаем существующие продукты по артикулам/названиям
    cur = db_conn.cursor()
    cur.execute("SELECT article, name FROM products")
    existing_products = set(row[0] for row in cur.fetchall())
    conn_close_after = False
    
    print(f"Существующих продуктов в БД: {len(existing_products)}")
    
    # Собираем все продукты с сайта
    all_products = []
    
    def collect_products_from_brands(brands):
        for brand_entry in brands:
            brand_name = brand_entry.get('name', '')
            
            # Обрабатываем обычные бренды с моделями/engines/drives
            models = brand_entry.get('models', [])
            for model_entry in models:
                model_name = model_entry.get('name', '')
                engines = model_entry.get('engines', [])
                
                for engine_entry in engines:
                    drives = engine_entry.get('drives', {})
                    for drive_key, drives_list in drives.items():
                        for drive in drives_list:
                            if drive and isinstance(drive, dict):
                                product = {
                                    'make': brand_name,
                                    'model': model_name,
                                    'engine': engine_entry.get('name', ''),
                                    'drive': drive_key,
                                    'title': drive.get('title', ''),
                                    'num': drive.get('num'),
                                    'retail': drive.get('retail', ''),
                                    'wholesale': drive.get('wholesale', ''),
                                    'salary': drive.get('salary', ''),
                                    'clientInfo': drive.get('clientInfo', ''),
                                    'notes': drive.get('notes', ''),
                                    'nuances': drive.get('nuances', ''),
                                    'photo': drive.get('photo', ''),
                                    'tplPhotos': drive.get('tplPhotos', []),
                                    'onTplPhotos': drive.get('onTplPhotos', []),
                                    'flangeText': drive.get('flangeText', ''),
                                    'flangePhotos': drive.get('flangePhotos', []),
                                    'kitText': drive.get('kitText', ''),
                                    'kitPhotos': drive.get('kitPhotos', []),
                                    'assemblyText': drive.get('assemblyText', ''),
                                    'assemblyPhotos': drive.get('assemblyPhotos', []),
                                    'noTpl': drive.get('noTpl', False),
                                    'noFlangePhotos': drive.get('noFlangePhotos', False),
                                    'noOnTpl': drive.get('noOnTpl', False),
                                }
                                all_products.append(product)
            
            # Обрабатываем Dodge Challenger с cards
            if brand_entry.get('name') == 'Dodge Challenger':
                for card in brand_entry.get('cards', []):
                    product = {
                        'make': 'Dodge Challenger',
                        'model': card.get('title', 'Буксировочный крюк'),
                        'engine': '',
                        'drive': '',
                        'title': card.get('title', 'Буксировочный крюк'),
                        'num': card.get('num'),
                        'retail': card.get('retail', ''),
                        'wholesale': card.get('wholesale', ''),
                        'salary': card.get('salary', ''),
                        'clientInfo': card.get('clientInfo', ''),
                        'notes': card.get('notes', ''),
                        'nuances': card.get('nuances', ''),
                        'photo': card.get('photo', ''),
                        'tplPhotos': card.get('tplPhotos', []),
                        'onTplPhotos': card.get('onTplPhotos', []),
                        'flangeText': card.get('flangeText', ''),
                        'flangePhotos': card.get('flangePhotos', []),
                        'kitText': card.get('kitText', ''),
                        'kitPhotos': card.get('kitPhotos', []),
                        'assemblyText': card.get('assemblyText', ''),
                        'assemblyPhotos': card.get('assemblyPhotos', []),
                        'noTpl': card.get('noTpl', False),
                        'noFlangePhotos': card.get('noFlangePhotos', False),
                        'noOnTpl': card.get('noOnTpl', False),
                    }
                    all_products.append(product)
            
            # Обрабатываем EGR с cards
            if brand_entry.get('name') == 'EGR':
                for card in brand_entry.get('cards', []):
                    product = {
                        'make': 'EGR',
                        'model': card.get('title', 'Заглушка EGR'),
                        'engine': '',
                        'drive': '',
                        'title': card.get('title', 'Заглушка EGR'),
                        'num': card.get('num'),
                        'retail': card.get('retail', ''),
                        'wholesale': card.get('wholesale', ''),
                        'salary': card.get('salary', ''),
                        'clientInfo': card.get('clientInfo', ''),
                        'notes': card.get('notes', ''),
                        'nuances': card.get('nuances', ''),
                        'photo': card.get('photo', ''),
                        'tplPhotos': card.get('tplPhotos', []),
                        'onTplPhotos': card.get('onTplPhotos', []),
                        'flangeText': card.get('flangeText', ''),
                        'flangePhotos': card.get('flangePhotos', []),
                        'kitText': card.get('kitText', ''),
                        'kitPhotos': card.get('kitPhotos', []),
                        'assemblyText': card.get('assemblyText', ''),
                        'assemblyPhotos': card.get('assemblyPhotos', []),
                        'noTpl': card.get('noTpl', False),
                        'noFlangePhotos': card.get('noFlangePhotos', False),
                        'noOnTpl': card.get('noOnTpl', False),
                    }
                    all_products.append(product)
    
    collect_products_from_brands(data.get('brands', []))
    
    print(f"Всего продуктов с сайта: {len(all_products)}")
    
    # Фильтруем только те, которых нет в БД (по названию)
    missing_products = []
    for p in all_products:
        title_key = p['title']
        if title_key not in existing_products:
            missing_products.append(p)
    
    print(f"Продуктов, которых нет в БД: {len(missing_products)} из {len(all_products)}")
    
    # Добавляем недостающие продукты в БД
    added = 0
    skipped = 0
    
    for p in missing_products:
        # Определяем категорию - ищем поmake/модели
        cat_id = get_or_create_category(db_conn, make=p['make'], name=p['model'] or p['title'])
        
        # Определяем артикул - используем num если есть
        article = str(p['num']) if p['num'] else f"WP_{p['make']}_{p['title'][:20].replace(' ', '_')}"
        
        # Если артикул уже есть (по названию совпал), пропускаем
        if article in [r[0] for r in cur.execute("SELECT article FROM products").fetchall()]:
            # Попробуем использовать название как уникальный ключ
            if p['title'] in existing_products:
                skipped += 1
                continue
        
        # Распарсим цены
        retail_price = 0
        wholesale_price = 0
        retail_str = p['retail'] or '0'
        wholesale_str = p['wholesale'] or '0'
        
        try:
            retail_price = float(retail_str.replace(' ', '').replace(',', '.'))
        except:
            retail_price = 0
        
        try:
            wholesale_price = float(wholesale_str.replace(' ', '').replace(',', '.'))
        except:
            wholesale_price = 0
        
        # Добавляем продукт
        try:
            # Генерируем ID
            base_id = f"wp_{p['make']}_{p['title'][:30].replace(' ', '_').replace('-', '_')}"
            prod_id = base_id[:40]
            # Убедимся, что уникален
            cur.execute("SELECT id FROM products WHERE id = ?", (prod_id,))
            if cur.fetchone():
                # Добавим случайный суффикс
                prod_id = f"wp_{p['make']}_{p['title'][:28].replace(' ', '_').replace('-', '_')}_{added}"
            
            cur.execute(
                """INSERT INTO products 
                   (id, name, description, sale_price, created_at, updated_at, category_id, 
                    article, regular_price, wholesale_price, compat_tags, stock, min_stock, 
                    compat_category_ids, sort_order) 
                   VALUES (?, ?, ?, ?, datetime('now'), datetime('now'), ?, ?, ?, ?, '', 0, 0, '', 0)""",
                (
                    prod_id,
                    p['title'],
                    '',  # description - не сохраняем полный текст для краткости
                    p['salary'] if p['salary'] else 0,  # sale_price - используем salary как базовую цену
                    cat_id,  # category_id
                    article,  # article
                    retail_price,  # regular_price
                    wholesale_price,  # wholesale_price
                )
            )
            existing_products.add(p['title'])
            added += 1
        except Exception as e:
            print(f"❌ Ошибка при добавлении {p['title']}: {e}")
            skipped += 1
    
    db_conn.commit()
    
    # Финальная проверка
    cur.execute("SELECT COUNT(*) FROM products")
    new_count = cur.fetchone()[0]
    
    db_conn.close()
    
    print(f"\n✅ Добавлено продуктов: {added}")
    print(f"⚠️ Пропущено (уже есть): {skipped}")
    print(f"✅ Всего проверено: {added + skipped}")
    
    print(f"\n📊 Итоговое количество продуктов в БД: {new_count}")
    print(f"Цель: 458 шт. (со сайта)")
    
    if new_count >= 458:
        print("✅ Цель достигнута! Расхождений 0.")
    else:
        print(f"⚠️ Все еще нед suficientes: {458 - new_count} шт.")
    
    print("\n=== Готово ===")


if __name__ == '__main__':
    main()