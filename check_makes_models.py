#!/usr/bin/env python3
"""
Проверка makes и моделей после синхронизации данных.
"""
import sqlite3
import json

with open('data_parsed.json', 'r', encoding='utf-8') as f:
    data = json.load(f)

conn = sqlite3.connect('moy_sklad.db')
cur = conn.cursor()

# Gets makes from categories
cur.execute('SELECT DISTINCT make FROM product_categories WHERE make IS NOT NULL')
db_makes = set(row[0] for row in cur.fetchall())

# Gets models grouped by make
cur.execute('SELECT id, name, make, model FROM product_categories')
cat_rows = cur.fetchall()

db_models_by_make = {}
for row in cat_rows:
    make, model = row[2], row[3]
    if make and make not in db_models_by_make:
        db_models_by_make[make] = set()
    if model:
        db_models_by_make[make].add(model)

# Website makes and models
website_brands = data.get('brands', [])
website_makes = set(b['name'] for b in website_brands)
website_models_by_make = {}
for b in website_brands:
    for m in b.get('models', []):
        website_models_by_make.setdefault(b['name'], set()).add(m['name'])

print("=" * 60)
print("VERIFICATION: MAKES AND MODELS")
print("=" * 60)

print(f"\nWebsite makes: {sorted(website_makes)}")
print(f"DB makes: {sorted(db_makes)}")
print(f"✅ All makes present: {website_makes == db_makes}")

print(f"\nWebsite models by make:")
for make in sorted(website_makes):
    ws_models = website_models_by_make.get(make, set())
    ds_models = db_models_by_make.get(make, set())
    missing = ws_models - ds_models
    extra = ds_models - ws_models
    status = "✅" if not missing and not extra else "❌"
    print(f"  {make}: {len(ws_models)} website, {len(ds_models)} DB")
    if missing:
        print(f"    Missing: {sorted(missing)}")
    if extra:
        print(f"    Extra: {sorted(extra)}")

# Check products count
cur.execute('SELECT COUNT(*) FROM products')
prod_count = cur.fetchone()[0]
print(f"\nProducts in DB: {prod_count}")
print(f"Website products: 458")
print(f"✅ Product count matches: {prod_count == 458}")

conn.close()
PYEOF