#!/usr/bin/env python3
import sqlite3
import json
import time

with open('data_parsed.json', 'r', encoding='utf-8') as f:
    data = json.load(f)

conn = sqlite3.connect('moy_sklad.db')
cur = conn.cursor()

brands = data.get('brands', [])
now = int(time.time() * 1000)

added = 0

for brand_entry in brands:
    brand_name = brand_entry.get('name', '')
    brand_key = brand_name.lower().replace(' ', '_').replace('-', '_')
    brand_cat_id = f'brand_{brand_key}'
    
    models = brand_entry.get('models', [])
    for model_entry in models:
        model_name = model_entry.get('name', '')
        model_key = f'{brand_name}_{model_name}'
        model_cat_id = f'{brand_cat_id}_model_{model_key}'
        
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
                        
                        article = str(num) if num else f'DP_{brand_name}_{title[:20]}'
                        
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
                        
                        prod_id = f'prod_{brand_key}_{model_key}_{title[:25].replace(" ", "_")}'
                        
                        cur.execute(
                            'INSERT OR IGNORE INTO products (id, name, description, sale_price, created_at, updated_at, category_id, article, regular_price, wholesale_price) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                            (prod_id, title, '', salary if salary else 0, now, now, model_cat_id, article, retail_price, wholesale_price)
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
            
            article = str(num) if num else 'DP_DODGE_CHALL'
            retail_price = 0
            wholesale_price = 0
            try:
                if retail and retail != '[ЗАПОЛНИТЬ]': retail_price = float(retail.replace(' ', '').replace(',', '.'))
            except:
                pass
            try:
                if wholesale and wholesale != '[ЗАПОЛНИТЬ]': wholesale_price = float(wholesale.replace(' ', '').replace(',', '.'))
            except:
                pass
            prod_id = f'prod_dodge_{ctitle[:25].replace(" ", "_")}'
            cur.execute(
                'INSERT OR IGNORE INTO products (id, name, description, sale_price, created_at, updated_at, category_id, article, regular_price, wholesale_price) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                (prod_id, ctitle, '', salary if salary else 0, now, now, brand_cat_id, article, retail_price, wholesale_price)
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
            
            article = str(num) if num else 'EGR_BLOCKER'
            retail_price = 0
            wholesale_price = 0
            try:
                if retail and retail != '[ЗАПОЛНИТЬ]': retail_price = float(retail.replace(' ', '').replace(',', '.'))
            except:
                pass
            try:
                if wholesale and wholesale != '[ЗАПОЛНИТЬ]': wholesale_price = float(wholesale.replace(' ', '').replace(',', '.'))
            except:
                pass
            prod_id = f'prod_egr_{ctitle[:25].replace(" ", "_")}'
            cur.execute(
                'INSERT OR IGNORE INTO products (id, name, description, sale_price, created_at, updated_at, category_id, article, regular_price, wholesale_price) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                (prod_id, ctitle, '', salary if salary else 0, now, now, brand_cat_id, article, retail_price, wholesale_price)
            )
            added += 1

conn.commit()

prod_count = cur.execute('SELECT COUNT(*) FROM products').fetchone()[0]
cat_count = cur.execute('SELECT COUNT(*) FROM product_categories').fetchone()[0]

print(f'Products added this run: {added}')
print(f'Total products: {prod_count}')
print(f'Total categories: {cat_count}')

# Website product count
website_product_count = 0
def count_products(brands):
    global website_product_count
    for be in brands:
        for me in be.get('models', []):
            for ee in me.get('engines', []):
                for dk, dl in ee.get('drives', {}).items():
                    for d in dl:
                        if d and isinstance(d, dict):
                            website_product_count += 1
        if be.get('name') == 'Dodge Challenger':
            website_product_count += len(be.get('cards', []))
        if be.get('name') == 'EGR':
            website_product_count += len(be.get('cards', []))

count_products(data.get('brands', []))

print(f'\\nWebsite products: {website_product_count}')
print(f'DB products: {prod_count}')
print(f'Difference: {website_product_count - prod_count}')

# Check makes
db_makes = set(row[0] for row in cur.execute('SELECT DISTINCT make FROM product_categories WHERE make IS NOT NULL').fetchall())
website_makes = set(b['name'] for b in brands)
print(f'\\nWebsite makes: {sorted(website_makes)}')
print(f'DB makes: {sorted(db_makes)}')
print(f'Missing makes: {sorted(website_makes - db_makes)}')
print(f'Extra makes: {sorted(db_makes - website_makes)}')

conn.close()