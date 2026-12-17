"""Independent check of the six input CSVs. Run with Python 3.10+ from any folder."""
import csv
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / 'datasets'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def load(name, count):
    with (ROOT / (name + '.csv')).open(encoding='utf-8-sig', newline='') as file:
        reader = csv.reader(file)
        header = next(reader)
        rows = [tuple(v.strip() for v in r) for r in reader]
    require(len(rows) == count and all(len(r) == len(header) for r in rows), name)
    return rows


def checked_date(text):
    if len(text) != 8 or not text.isdigit():
        return None
    try:
        return date(int(text[:4]), int(text[4:6]), int(text[6:]))
    except ValueError:
        return None


def main():
    customers = load('cust_info', 18494)
    products = load('prd_info', 397)
    sales = load('sales_details', 60398)
    demographics = load('CUST_AZ12', 18484)
    locations = load('LOC_A101', 18484)
    categories = load('PX_CAT_G1V2', 37)
    grouped = defaultdict(list)
    for customer, number, *_, created in customers:
        if customer:
            grouped[customer].append((date.fromisoformat(created), number))
    require(len(grouped) == 18484, 'customer IDs')
    require(all(sum(d == max(v)[0] for d, _ in v) == 1 for v in grouped.values()), 'customer tie')
    keys = {max(v)[1] for v in grouped.values()}
    require(len(keys) == 18484, 'customer number collision')
    require(keys == {r[0].removeprefix('NAS') for r in demographics}, 'demographic join')
    require(keys == {r[0].replace('-', '') for r in locations}, 'location join')

    versions = defaultdict(list)
    for _, key, _, _, _, start, _ in products:
        versions[key[6:]].append((date.fromisoformat(start), key[:5].replace('-', '_')))
    require(len(versions) == 295 and len({r[0] for r in products}) == 397, 'product cardinality')
    require(all(len({d for d, _ in v}) == len(v) for v in versions.values()), 'version collision')
    category_keys = {row[0] for row in categories}
    require(len(category_keys) == 37, 'category keys')
    gaps = Counter(max(v)[1] for v in versions.values() if max(v)[1] not in category_keys)
    require(gaps == {'CO_PE': 7}, 'category coverage')

    totals = Counter()
    orders, sold, customers_with_dates, order_products = set(), set(), set(), set()
    for order, product, customer, ordered, shipped, due, original, qty, price in sales:
        require(product in versions and customer in grouped and order, 'sale join')
        require((order, product) not in order_products, 'order/product pair repeated')
        order_products.add((order, product))
        orders.add(order)
        sold.add(product)
        n = int(qty)
        require(n > 0, 'quantity')
        if price and int(price):
            unit = abs(int(price))
        else:
            unit, remainder = divmod(int(original), n)
            require(not remainder, 'non-integral price')
        require(unit > 0, 'price')
        amount = n * unit
        totals['revenue'] += amount
        totals['units'] += n
        totals['repaired_amounts'] += int(original or 0) != amount
        totals['repaired_prices'] += int(price or 0) != unit
        dt = checked_date(ordered)
        ship, deadline = checked_date(shipped), checked_date(due)
        require(ship and deadline, 'shipping or due date')
        if dt:
            require(dt <= min(ship, deadline), 'date order')
            customers_with_dates.add(customer)
            totals['dated_revenue'] += amount
        else:
            totals['undated'] += 1
            totals['excluded_revenue'] += amount

    require((len(orders), len(sold), len(customers_with_dates)) == (27659, 130, 18482), 'sales coverage')
    expected = dict(revenue=29356250, units=60423, repaired_amounts=23, repaired_prices=12,
                    dated_revenue=29351258, undated=19, excluded_revenue=4992)
    require(dict(totals) == expected, f'Sales metrics changed: {totals}')
    print('PASS | 6 sources | 397 product versions | 295 current products | 60,398 sales rows')
    print(dict(totals))
    print('Review: 19 order lines without dates and 7 products without a category match.')


if __name__ == '__main__':
    main()
