import sqlite3

conn = sqlite3.connect('/data/user/0/ai.antigem/files/home/projects/moy_sklad/moy_sklad.db')
cur = conn.cursor()

# List all tables
cur.execute("SELECT name FROM sqlite_master WHERE type='table'")
tables = [r[0] for r in cur.fetchall()]
print("Tables:", tables)

# Count product_categories
cur.execute("SELECT COUNT(*) FROM product_categories")
print("Product categories count:", cur.fetchone()[0])

# Count products
cur.execute("SELECT COUNT(*) FROM products")
print("Products count:", cur.fetchone()[0])

# Show product_categories structure
cur.execute("SELECT * FROM product_categories LIMIT 20")
cols = [d[0] for d in cur.description]
print("\nProduct categories (first 20):")
for row in cur.fetchall():
    print(row)

# Show products structure
cur.execute("SELECT * FROM products LIMIT 10")
cols = [d[0] for d in cur.description]
print("\nProducts (first 10):")
for row in cur.fetchall():
    print(row)

# Show product_categories with make/model
cur.execute("SELECT id, name, make, model, parent_id, level FROM product_categories LIMIT 30")
print("\nProduct categories with make/model:")
for row in cur.fetchall():
    print(row)

# Get distinct makes
cur.execute("SELECT DISTINCT make FROM product_categories WHERE make IS NOT NULL LIMIT 20")
print("\nDistinct makes:")
for row in cur.fetchall():
    print(row)

# Get distinct models
cur.execute("SELECT DISTINCT model FROM product_categories WHERE model IS NOT NULL LIMIT 20")
print("\nDistinct models:")
for row in cur.fetchall():
    print(row)

conn.close()